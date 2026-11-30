; =============================================================================
; cust.asm -- customer state machine, movement and drawing
;
;   ENTER --> QUEUE --> TO_TILL --> SERVE --> TO_MACHINE --> PLAY --+--> LEAVE
;   (door)    (wait at    (step up to   (buy       (walk to the      |
;              the line)   the till)     tokens)    play spot)       |
;                                          ^-------- WAIT <----------+
;                                       (nothing free: wait, retry, give up)
;
; Every on-screen visitor stands for CROWD real ones: one sprite buying 10
; tokens books 10 * CROWD tokens. That keeps the screen readable while the
; month's takings stay in a believable range.
; =============================================================================

MAX_CUST        equ 8
CROWD           equ 25

; struct offsets (IX)
CU_STATE        equ 0
CU_CX           equ 1               ; cell the customer last stood in the middle of
CU_CY           equ 2
CU_TX           equ 3               ; cell being walked to (= CX/CY when standing)
CU_TY           equ 4
CU_PX           equ 5               ; sprite position: byte column, top line
CU_PY           equ 6
CU_GX           equ 7               ; goal cell
CU_GY           equ 8
CU_TIMER        equ 9
CU_TOKENS       equ 10              ; budget (x10 GRD) until served, then tokens
CU_TYPE         equ 11              ; 0-2: look
CU_ANIM         equ 12
CU_FIELD        equ 13              ; 2 bytes: this customer's distance field
CU_MACHINE      equ 15              ; cell index + 1 of the machine held, 0 = none
CU_RETRY        equ 16
CU_IDX          equ 17
CU_SIZE         equ 18

; states
CS_FREE         equ 0
CS_ENTER        equ 1
CS_QUEUE        equ 2
CS_TO_TILL      equ 3
CS_SERVE        equ 4
CS_TO_MACHINE   equ 5
CS_PLAY         equ 6
CS_WAIT         equ 7
CS_LEAVE        equ 8

QUEUE_X         equ 2               ; where the line forms
QUEUE_Y         equ 8
TILL_X          equ 1               ; in front of the cashier
TILL_Y          equ 8
DOOR_X          equ 4               ; door cells are (4,9) and (5,9)
DOOR_Y          equ 9

SERVE_FRAMES    equ 40
PLAY_FRAMES     equ 80              ; + 0..127 per token
WAIT_FRAMES     equ 120
MAX_RETRY       equ 3

; machine popularity in 1982 (out of 8), cabinet sheet order
machine_pop:
        db 6                            ; Uzay Marauders
        db 8                            ; Puck-Makis
        db 7                            ; Gaidaros Kong
        db 5                            ; Galaxias '82

cust_ptrs:
        repeat MAX_CUST,ci
        dw cust_tab+(ci-1)*CU_SIZE
        rend

; -----------------------------------------------------------------------------
; cust_ptr -- A = customer index -> IX. Clobbers DE, HL.
; -----------------------------------------------------------------------------
cust_ptr:
        ld l,a
        ld h,0
        add hl,hl
        ld de,cust_ptrs
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        push hl
        pop ix
        ret

; -----------------------------------------------------------------------------
; cust_reset -- everyone out, fields assigned, queue empty
; -----------------------------------------------------------------------------
cust_reset:
        ld ix,cust_tab
        ld hl,cust_fields
        ld b,0
.l:     ld (ix+CU_STATE),CS_FREE
        ld (ix+CU_FIELD),l
        ld (ix+CU_FIELD+1),h
        ld (ix+CU_IDX),b
        ld (ix+CU_MACHINE),0
        ld de,ROOM_W*ROOM_H
        add hl,de
        ld de,CU_SIZE
        add ix,de
        inc b
        ld a,b
        cp MAX_CUST
        jr nz,.l
        xor a
        ld (queue_len),a
        ld (till_busy),a
        ld hl,busy_map
        ld de,busy_map+1
        ld bc,ROOM_W*ROOM_H-1
        ld (hl),0
        ldir
        ret

; -----------------------------------------------------------------------------
; cust_active -- A = number of customers not FREE
; -----------------------------------------------------------------------------
cust_active:
        ld ix,cust_tab
        ld de,CU_SIZE
        ld bc,MAX_CUST*256              ; B = count down, C = active
.l:     ld a,(ix+CU_STATE)
        or a
        jr z,.n
        inc c
.n:     add ix,de
        djnz .l
        ld a,c
        ret

; -----------------------------------------------------------------------------
; cust_spawn -- a new visitor at the door. Carry set if nobody could come in.
; -----------------------------------------------------------------------------
cust_spawn:
        ld ix,cust_tab
        ld de,CU_SIZE
        ld b,MAX_CUST
.find:  ld a,(ix+CU_STATE)
        or a
        jr z,.got
        add ix,de
        djnz .find
        scf
        ret
.got:   call rand
        and 1
        add a,DOOR_X
        ld (ix+CU_CX),a
        ld (ix+CU_TX),a
        add a,a
        add a,a
        add a,a
        add a,2
        ld (ix+CU_PX),a
        ld a,DOOR_Y
        ld (ix+CU_CY),a
        ld (ix+CU_TY),a
        ld (ix+CU_PY),DOOR_Y*TILE_H
        ld b,3
        call rand_below
        ld (ix+CU_TYPE),a
        ld b,21
        call rand_below
        add a,10                        ; budget 100..300 GRD
        ld (ix+CU_TOKENS),a
        xor a
        ld (ix+CU_ANIM),a
        ld (ix+CU_MACHINE),a
        ld (ix+CU_RETRY),a
        ld (ix+CU_STATE),CS_ENTER
        ld d,QUEUE_X
        ld e,QUEUE_Y
        call cust_set_goal
        ret nc
        ld (ix+CU_STATE),CS_FREE        ; the line is walled off
        scf
        ret

; -----------------------------------------------------------------------------
; cust_set_goal -- IX, D,E = goal cell. Builds the distance field.
; Carry set if the goal cannot be reached from where the customer stands.
; -----------------------------------------------------------------------------
cust_set_goal:
        ld (ix+CU_GX),d
        ld (ix+CU_GY),e
        call map_index
        ld a,l
        ld l,(ix+CU_FIELD)
        ld h,(ix+CU_FIELD+1)
        call bfs
        call cust_field_here
        ld a,(hl)
        cp UNREACHABLE
        scf
        ret z
        or a
        ret

; cust_field_here -- HL = &field[current cell], C = current cell index
cust_field_here:
        ld d,(ix+CU_CX)
        ld e,(ix+CU_CY)
        call map_index
        ld c,l
        ld e,l
        ld d,0
        ld l,(ix+CU_FIELD)
        ld h,(ix+CU_FIELD+1)
        add hl,de
        ret

; -----------------------------------------------------------------------------
; cust_next_step -- standing on a cell centre: pick the neighbour one step
; closer to the goal. Carry set if there is none (should not happen).
; -----------------------------------------------------------------------------
cust_next_step:
        call cust_field_here
        ld a,(hl)
        dec a
        ld b,a                          ; wanted distance
        push hl
        ld de,-ROOM_W                   ; up
        add hl,de
        ld a,(hl)
        pop hl
        cp b
        jr nz,.down
        dec (ix+CU_TY)
        ret
.down:  ld a,c
        cp ROOM_W*(ROOM_H-1)            ; bottom row: nothing below
        jr nc,.left
        push hl
        ld de,ROOM_W
        add hl,de
        ld a,(hl)
        pop hl
        cp b
        jr nz,.left
        inc (ix+CU_TY)
        ret
.left:  dec hl
        ld a,(hl)
        inc hl
        cp b
        jr nz,.right
        dec (ix+CU_TX)
        ret
.right: inc hl
        ld a,(hl)
        cp b
        jr nz,.none
        inc (ix+CU_TX)
        ret
.none:  scf
        ret

; -----------------------------------------------------------------------------
; cust_move -- one step (1 byte / 2 lines) towards the centre of TX,TY.
; Z set once it is there.
; -----------------------------------------------------------------------------
cust_move:
        ld a,(ix+CU_TX)
        add a,a
        add a,a
        add a,a
        add a,2
        ld b,a                          ; target byte column
        ld a,(ix+CU_TY)
        add a,a
        add a,a
        add a,a
        add a,a
        ld c,a                          ; target top line
        ld a,(ix+CU_PX)
        cp b
        jr z,.y
        jr c,.r
        dec (ix+CU_PX)
        jr .moved
.r:     inc (ix+CU_PX)
        jr .moved
.y:     ld a,(ix+CU_PY)
        cp c
        ret z
        jr c,.d
        dec (ix+CU_PY)
        dec (ix+CU_PY)
        jr .moved
.d:     inc (ix+CU_PY)
        inc (ix+CU_PY)
.moved: inc (ix+CU_ANIM)
        or 1                            ; NZ
        ret

; -----------------------------------------------------------------------------
; cust_update -- one simulation tick for the customer at IX
; -----------------------------------------------------------------------------
cust_update:
        ld a,(ix+CU_STATE)
        or a
        ret z
        cp CS_QUEUE
        ret z                           ; queue_update moves the line along
        cp CS_SERVE
        jr z,.timer
        cp CS_PLAY
        jr z,.timer
        cp CS_WAIT
        jr z,.timer

        ld a,(sim_ticks)                ; walking: half speed
        and 1
        ret nz
        call cust_move
        ret nz
        ld a,(ix+CU_TX)
        ld (ix+CU_CX),a
        ld a,(ix+CU_TY)
        ld (ix+CU_CY),a
        ld a,(ix+CU_CX)
        cp (ix+CU_GX)
        jr nz,.step
        ld a,(ix+CU_CY)
        cp (ix+CU_GY)
        jr z,cust_arrive
.step:  call cust_next_step
        ret nc
        jp cust_vanish

.timer: dec (ix+CU_TIMER)
        ret nz
        ld a,(ix+CU_STATE)
        cp CS_SERVE
        jp z,cust_served
        cp CS_PLAY
        jp z,cust_played
        jp cust_choose                  ; CS_WAIT: try again

; -----------------------------------------------------------------------------
cust_arrive:
        ld (ix+CU_ANIM),0
        ld a,(ix+CU_STATE)
        cp CS_ENTER
        jr nz,.till
        ld a,(queue_len)                ; join the end of the line
        ld e,a
        ld d,0
        ld hl,queue
        add hl,de
        ld a,(ix+CU_IDX)
        ld (hl),a
        ld hl,queue_len
        inc (hl)
        ld (ix+CU_STATE),CS_QUEUE
        ret
.till:  cp CS_TO_TILL
        jr nz,.mach
        ld (ix+CU_STATE),CS_SERVE
        ld (ix+CU_TIMER),SERVE_FRAMES
        ret
.mach:  cp CS_TO_MACHINE
        jr nz,.gone
        ld (ix+CU_STATE),CS_PLAY
        jp play_timer
.gone:  jp cust_vanish                  ; CS_LEAVE: out of the door

; -----------------------------------------------------------------------------
; queue_update -- send the head of the line to the till when it is free
; -----------------------------------------------------------------------------
queue_update:
        ld a,(till_busy)
        or a
        ret nz
        ld a,(queue_len)
        or a
        ret z
        ld a,(queue)
        push af
        ld hl,queue+1                   ; pop the head
        ld de,queue
        ld bc,MAX_CUST-1
        ldir
        ld hl,queue_len
        dec (hl)
        pop af
        call cust_ptr
        ld a,1
        ld (till_busy),a
        ld (ix+CU_STATE),CS_TO_TILL
        ld d,TILL_X
        ld e,TILL_Y
        call cust_set_goal
        ret nc
        xor a
        ld (till_busy),a
        jp cust_leave

; -----------------------------------------------------------------------------
; cust_served -- tokens bought: book the takings, then go and play
; -----------------------------------------------------------------------------
cust_served:
        xor a
        ld (till_busy),a
        ld l,(ix+CU_TOKENS)             ; budget / 10
        ld h,0
        ld a,10
        call mul16x8                    ; HL = budget in drachmas
        ld a,(token_price)
        ld c,a
        call div16x8
        or a
        jr nz,.some
        inc a
.some:  ld (ix+CU_TOKENS),a

        ld l,a                          ; takings = tokens * price * CROWD
        ld h,0
        ld a,(token_price)
        call mul16x8
        ld a,CROWD
        call mul16x8
        push hl
        ex de,hl
        ld hl,money
        call add32_16
        pop de
        ld hl,m_takings
        call add32_16

        ld l,(ix+CU_TOKENS)             ; tokens sold
        ld h,0
        ld a,CROWD
        call mul16x8
        ex de,hl
        ld hl,m_tokens
        call add32_16
        ld de,CROWD                     ; visitors
        ld hl,m_visitors
        call add32_16
        ld a,3                          ; HUD numbers changed
        ld (hud_dirty),a
        ; fall through

; -----------------------------------------------------------------------------
; cust_choose -- pick a free working machine, weighted by popularity
; -----------------------------------------------------------------------------
cust_choose:
        call cust_release
        ld hl,obj_map                   ; candidates: cabinet, working, free,
        ld b,0                          ; with a walkable cell in front
        ld c,0                          ; C = cell index
.scan:  ld a,(hl)
        or a
        jr z,.skip
        cp OBJ_CABINET_MAX+1
        jr nc,.skip
        push hl
        ld e,c
        ld d,0
        ld hl,cond_map
        add hl,de
        ld a,(hl)
        or a
        jr z,.no
        ld hl,busy_map
        add hl,de
        ld a,(hl)
        or a
        jr nz,.no
        ld hl,walk_map+ROOM_W
        add hl,de
        ld a,(hl)
        or a
        jr z,.no
        ld a,b
        ld e,a
        ld hl,cand
        add hl,de
        ld (hl),c
        inc b
.no:    pop hl
.skip:  inc hl
        inc c
        ld a,c
        cp ROOM_W*(ROOM_H-1)
        jr nz,.scan

        ld a,b
        or a
        jr nz,.pick
        inc (ix+CU_RETRY)               ; nothing free right now
        ld a,(ix+CU_RETRY)
        cp MAX_RETRY
        jp nc,cust_leave
        ld (ix+CU_STATE),CS_WAIT
        ld (ix+CU_TIMER),WAIT_FRAMES
        ret

.pick:  ld (cand_n),a
        ld c,8                          ; up to 8 tries at the popularity roll
.try:   push bc
        ld a,(cand_n)
        ld b,a
        call rand_below
        ld e,a
        ld d,0
        ld hl,cand
        add hl,de
        ld a,(hl)
        ld (cand_pick),a
        ld e,a
        ld hl,obj_map
        add hl,de
        ld a,(hl)
        dec a
        ld e,a
        ld hl,machine_pop
        add hl,de
        ld b,(hl)
        call rand
        and 7
        cp b
        pop bc
        jr c,.chosen
        dec c
        jr nz,.try
.chosen:
        ld a,(cand_pick)
        ld e,a
        ld d,0
        ld hl,busy_map
        add hl,de
        ld a,(ix+CU_IDX)
        inc a
        ld (hl),a
        ld a,(cand_pick)
        inc a
        ld (ix+CU_MACHINE),a
        ld (ix+CU_RETRY),0
        ld a,(cand_pick)
        add a,ROOM_W                    ; stand in front of it
        call idx_to_cell
        ld (ix+CU_STATE),CS_TO_MACHINE
        call cust_set_goal
        ret nc
        jp cust_leave

; -----------------------------------------------------------------------------
; cust_played -- one token's worth of play is over
; -----------------------------------------------------------------------------
cust_played:
        dec (ix+CU_TOKENS)
        call rand                       ; wear: 1 play in 4 costs 1%
        and 3
        jr nz,.ok
        ld a,(ix+CU_MACHINE)
        dec a
        ld e,a
        ld d,0
        ld hl,cond_map
        add hl,de
        dec (hl)
        jr nz,.ok
        push de                         ; broke down: sign on, column redrawn
        ld a,STR_MSG_BROKE
        call set_msg
        pop de
        ld a,e
        call idx_to_cell
        ld a,d
        call render_column
        jr .again
.ok:    ld a,(ix+CU_TOKENS)
        or a
        jp z,cust_leave
        call rand
        and 3                           ; 3 in 4: another go on the same one
        jr nz,play_timer
.again: ld a,(ix+CU_TOKENS)
        or a
        jp z,cust_leave
        jp cust_choose

; play_timer -- (re)start a play
play_timer:
        call rand
        and 127
        add a,PLAY_FRAMES
        ld (ix+CU_TIMER),a
        ret

; -----------------------------------------------------------------------------
; cust_release -- let go of the machine held, if any
; -----------------------------------------------------------------------------
cust_release:
        ld a,(ix+CU_MACHINE)
        or a
        ret z
        dec a
        ld e,a
        ld d,0
        ld hl,busy_map
        add hl,de
        ld (hl),0
        ld (ix+CU_MACHINE),0
        ret

; -----------------------------------------------------------------------------
; cust_leave -- head for the door
; -----------------------------------------------------------------------------
cust_leave:
        call cust_release
        ld (ix+CU_STATE),CS_LEAVE
        call rand
        and 1
        add a,DOOR_X
        ld d,a
        ld e,DOOR_Y
        call cust_set_goal
        ret nc
        ; fall through: boxed in -- just disappear

; cust_vanish -- remove from the shop
cust_vanish:
        call cust_release
        ld (ix+CU_STATE),CS_FREE
        ret

; -----------------------------------------------------------------------------
; cust_all_leave -- closing time: everybody out, the line dissolves
; -----------------------------------------------------------------------------
cust_all_leave:
        xor a
        ld (queue_len),a
        ld (till_busy),a
        ld ix,cust_tab
        ld b,MAX_CUST
.l:     push bc
        ld a,(ix+CU_STATE)
        or a
        jr z,.n
        cp CS_LEAVE
        jr z,.n
        call cust_leave
.n:     ld de,CU_SIZE
        add ix,de
        pop bc
        djnz .l
        ret

; =============================================================================
; drawing (RAM_SPRITES paged in, back buffer target)
; =============================================================================

; -----------------------------------------------------------------------------
; draw_customers -- every visitor, back to front, with cabinet occlusion
; -----------------------------------------------------------------------------
draw_customers:
        ld hl,sort_buf                  ; (top line, index) pairs
        ld ix,cust_tab
        ld bc,MAX_CUST*256
.c:     ld a,(ix+CU_STATE)
        or a
        jr z,.n
        ld a,(ix+CU_PY)
        ld (hl),a
        inc hl
        ld a,(ix+CU_IDX)
        ld (hl),a
        inc hl
        inc c
.n:     ld de,CU_SIZE
        add ix,de
        djnz .c
        ld a,c
        or a
        ret z
        ld (sort_n),a
        call sort_pairs
        ld hl,sort_buf+1
        ld a,(sort_n)
        ld b,a
.d:     push bc
        push hl
        ld a,(hl)
        call cust_ptr
        call cust_draw
        pop hl
        inc hl
        inc hl
        pop bc
        djnz .d
        ret

; sort_pairs -- bubble sort sort_buf by the first byte of each pair
sort_pairs:
        ld a,(sort_n)
        cp 2
        ret c
.pass:  ld a,(sort_n)
        dec a
        ld b,a
        ld hl,sort_buf
        ld c,0
.cmp:   ld a,(hl)
        inc hl
        inc hl
        cp (hl)
        jr c,.next
        jr z,.next
        ld d,(hl)                       ; swap the two pairs
        ld (hl),a
        dec hl
        dec hl
        ld (hl),d
        inc hl
        ld a,(hl)
        inc hl
        inc hl
        ld e,(hl)
        ld (hl),a
        dec hl
        dec hl
        ld (hl),e
        inc hl
        ld c,1
.next:  djnz .cmp
        ld a,c
        or a
        jr nz,.pass
        ret

; -----------------------------------------------------------------------------
; cust_draw -- the customer at IX
; -----------------------------------------------------------------------------
cust_draw:
        ld b,2                          ; frame: 2 = back view while playing
        ld a,(ix+CU_STATE)
        cp CS_PLAY
        jr z,.frame
        ld b,0
        cp CS_ENTER                     ; walking states animate
        jr z,.walk
        cp CS_TO_TILL
        jr z,.walk
        cp CS_TO_MACHINE
        jr z,.walk
        cp CS_LEAVE
        jr nz,.frame
.walk:  ld a,(ix+CU_ANIM)
        and 4
        jr z,.frame
        inc b
.frame: ld a,(ix+CU_TYPE)
        ld c,a
        add a,a
        add a,c
        add a,b
        inc a                           ; sprite 0 is the cashier
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl                       ; * 128
        ld de,GFX_PERSON
        add hl,de
        push hl
        ld a,(ix+CU_PY)
        ld c,(ix+CU_PX)
        call scr_offset
        ld c,GFX_PERSON_W
        call erase_add
        ld a,(back_hi)
        or h
        ld h,a
        pop de
        ld b,GFX_PERSON_H
        ld c,GFX_PERSON_W
        call blit_masked

        ; a cabinet whose footprint is just below the feet stands in front:
        ; draw it again over the customer
        ld a,(ix+CU_PY)
        add a,GFX_PERSON_H+TILE_H-1
        rrca
        rrca
        rrca
        rrca
        and #0F                         ; row of that footprint
        cp ROOM_H
        ret nc
        ld e,a
        ld a,(ix+CU_PX)
        rrca
        rrca
        rrca
        and #1F
        ld d,a
        push de
        call occlude
        pop de
        ld a,(ix+CU_PX)
        add a,GFX_PERSON_W-1
        rrca
        rrca
        rrca
        and #1F
        cp d
        ret z
        ld d,a
        ; fall through

; -----------------------------------------------------------------------------
; occlude -- D,E = cell: if it holds a cabinet, draw it (and its sign)
; directly into the back buffer
; -----------------------------------------------------------------------------
occlude:
        call map_index
        push hl
        ld bc,obj_map
        add hl,bc
        ld a,(hl)
        pop hl
        or a
        ret z
        cp OBJ_CABINET_MAX+1
        ret nc
        dec a
        ld (occ_type),a
        ld bc,cond_map
        add hl,bc
        ld a,(hl)
        ld (occ_cond),a
        dec e                           ; sprite starts one cell up
        push de
        call cell_offset
        ld a,(back_hi)
        or h
        ld h,a
        ld a,(occ_type)
        add a,a                         ; * 512
        ld d,a
        ld e,0
        push hl
        ld hl,GFX_CABINET
        add hl,de
        ex de,hl
        pop hl
        ld b,GFX_CABINET_H
        ld c,GFX_CABINET_W
        call blit_masked
        pop de
        ld a,(occ_cond)
        or a
        ret nz
        call sign_offset
        ld a,(back_hi)
        or h
        ld h,a
        ld de,GFX_SIGN
        ld b,GFX_SIGN_H
        ld c,GFX_SIGN_W
        jp blit_masked

; sign_offset -- D,E = cell where a cabinet sprite starts -> HL = offset of
; its out-of-order sign (over the screen)
sign_offset:
        ld a,d
        add a,a
        add a,a
        add a,a
        add a,2
        ld c,a
        ld a,e
        add a,a
        add a,a
        add a,a
        add a,a
        add a,8
        jp scr_offset
