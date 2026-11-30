; =============================================================================
; cust.asm -- customers, the electrician: state machines, movement, drawing
;
; Customers:
;   ENTER --> QUEUE --> TO_TILL --> SERVE --> TO_MACHINE --> PLAY --+--> LEAVE
;   (door)    (wait at    (step up to   (buy       (walk to the      |
;              the line)   the till)     tokens)    play spot)       |
;                                          ^-------- WAIT <----------+
;                                          |  (nothing free: retry, give up)
;                                          +--- TO_KANTINA --> EAT <-+
;                                               (thirsty / hungry)
;
; Every on-screen visitor stands for CROWD real ones: one sprite buying 10
; tokens books 10 * CROWD tokens. That keeps the screen readable while the
; month's takings stay in a believable range.
;
; The electrician (entity ELEC, when hired) waits at his bench, walks to any
; machine that is broken or badly worn - basement included - and fixes it.
; =============================================================================

MAX_CUST        equ 8
ELEC            equ MAX_CUST        ; entity index of the electrician
N_ENT           equ MAX_CUST+1
CROWD           equ 25

; struct offsets (IX)
CU_STATE        equ 0
CU_CX           equ 1               ; cell last stood in the middle of (world row)
CU_CY           equ 2
CU_TX           equ 3               ; cell being walked to (= CX/CY when standing)
CU_TY           equ 4
CU_PX           equ 5               ; sprite position on its floor: byte column, top line
CU_PY           equ 6
CU_GX           equ 7               ; goal cell
CU_GY           equ 8
CU_TIMER        equ 9
CU_TOKENS       equ 10              ; budget (x10 GRD) until served, then tokens
CU_TYPE         equ 11              ; 0-2 customer looks (2 = kid), 3 = electrician
CU_ANIM         equ 12
CU_FIELD        equ 13              ; 2 bytes: this walker's distance field
CU_MACHINE      equ 15              ; cell index + 1 of the machine held, 0 = none
CU_RETRY        equ 16
CU_IDX          equ 17
CU_THIRST       equ 18
CU_HUNGER       equ 19
CU_WANT         equ 20              ; WANT_FRAPPE / WANT_BOUGATSA on the way to the kantina
CU_SIZE         equ 21

; states (customers)
CS_FREE         equ 0
CS_ENTER        equ 1
CS_QUEUE        equ 2
CS_TO_TILL      equ 3
CS_SERVE        equ 4
CS_TO_MACHINE   equ 5
CS_PLAY         equ 6
CS_WAIT         equ 7
CS_LEAVE        equ 8
CS_TO_KANTINA   equ 9
CS_EAT          equ 10
; states (electrician)
ES_IDLE         equ 11
ES_TO_JOB       equ 12
ES_FIX          equ 13
ES_HOME         equ 14

TYPE_KID        equ 2
TYPE_ELEC       equ 3

WANT_FRAPPE     equ 1
WANT_BOUGATSA   equ 2
NEED_LIMIT      equ 100

QUEUE_X         equ 2               ; where the line forms
QUEUE_Y         equ 8
TILL_X          equ 1               ; in front of the cashier
TILL_Y          equ 8
DOOR_X          equ 4               ; door cells are (4,9) and (5,9)
DOOR_Y          equ 9

SERVE_FRAMES    equ 40
PLAY_FRAMES     equ 80              ; + 0..127 per token
WAIT_FRAMES     equ 120
EAT_FRAMES      equ 40
FIX_FRAMES      equ 120
MAX_RETRY       equ 3

GAMBLE_BET      equ 100             ; drachmas per play on a froutaki / poker
FRAPPE_PRICE    equ 50
BOUGATSA_PRICE  equ 80
HEAT_PLAY       equ 1               ; per gambling play
HEAT_KID        equ 20              ; a kid found his way downstairs
PARTS_COST      equ 5000            ; per electrician repair
ELEC_JOB_COND   equ 25              ; he services machines below this

; pose by state: 0 standing, 1 walking, 2 back view (at a machine)
state_pose:
        db 0, 1, 0, 1, 0, 1, 2, 0, 1, 1, 0      ; CS_FREE .. CS_EAT
        db 0, 1, 2, 1                           ; ES_IDLE .. ES_HOME

cust_ptrs:
        repeat N_ENT,ci
        dw cust_tab+(ci-1)*CU_SIZE
        rend

; -----------------------------------------------------------------------------
; cust_ptr -- A = entity index -> IX. Clobbers DE, HL.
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
; cust_reset -- everyone out, fields assigned, queue empty, machines free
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
        ld de,WORLD
        add hl,de
        ld de,CU_SIZE
        add ix,de
        inc b
        ld a,b
        cp N_ENT
        jr nz,.l
        xor a
        ld (queue_len),a
        ld (till_busy),a
        ld hl,busy_map
        ld de,busy_map+1
        ld bc,WORLD-1
        ld (hl),0
        ldir
        ret

; -----------------------------------------------------------------------------
; cust_active -- A = number of customers (not staff) in the shop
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

; ent_place -- IX: stand on cell D,E (world) at its centre
ent_place:
        ld (ix+CU_CX),d
        ld (ix+CU_TX),d
        ld (ix+CU_CY),e
        ld (ix+CU_TY),e
        ld a,d
        add a,a
        add a,a
        add a,a
        add a,2
        ld (ix+CU_PX),a
        ld a,e
        cp ROOM_H
        jr c,.r
        sub ROOM_H
.r:     add a,a
        add a,a
        add a,a
        add a,a
        ld (ix+CU_PY),a
        xor a
        ld (ix+CU_ANIM),a
        ld (ix+CU_MACHINE),a
        ld (ix+CU_RETRY),a
        ld (ix+CU_WANT),a
        ret

; pick_door -- A = door column to use (the lookout stands in the right-hand one)
pick_door:
        ld a,(obj_map+LOOKOUT_POST)
        cp OBJ_LOOKOUT
        ld a,DOOR_X
        ret z
        call rand
        and 1
        add a,DOOR_X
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
.got:   call pick_door
        ld d,a
        ld e,DOOR_Y
        call ent_place
        ld b,3
        call rand_below
        ld (ix+CU_TYPE),a
        ld b,21
        call rand_below
        add a,10                        ; budget 100..300 GRD
        ld (ix+CU_TOKENS),a
        call rand
        and 63
        ld (ix+CU_THIRST),a
        call rand
        and 63
        ld (ix+CU_HUNGER),a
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
; Carry set if the goal cannot be reached from where the walker stands.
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

; field_at -- A = cell -> A = this walker's distance there. Clobbers DE, HL.
field_at:
        ld e,a
        ld d,0
        ld l,(ix+CU_FIELD)
        ld h,(ix+CU_FIELD+1)
        add hl,de
        ld a,(hl)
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
        ld a,c                          ; on the stairs: maybe change floors
        cp STAIRS_G
        jr z,.down_stairs
        cp STAIRS_B
        jr nz,.flat
        push hl
        ld a,STAIRS_G
        call field_at
        pop hl
        cp b
        jr nz,.flat
        ld a,-ROOM_H
        jr .jump
.down_stairs:
        push hl
        ld a,STAIRS_B
        call field_at
        pop hl
        cp b
        jr nz,.flat
        ld a,ROOM_H
.jump:  add a,(ix+CU_CY)                ; same spot, other floor: no walking
        ld (ix+CU_CY),a
        ld (ix+CU_TY),a
        or a
        ret

.flat:  push hl
        ld de,-ROOM_W                   ; up
        add hl,de
        ld a,(hl)
        pop hl
        cp b
        jr nz,.down
        dec (ix+CU_TY)
        ret
.down:  ld a,c
        cp WORLD-ROOM_W                 ; bottom row: nothing below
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
        cp ROOM_H
        jr c,.f
        sub ROOM_H
.f:     add a,a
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
; ent_walk -- one walking tick. A = 0 still walking, 1 arrived at the goal,
; 2 stuck.
; -----------------------------------------------------------------------------
ent_walk:
        ld a,(sim_ticks)                ; half speed
        rra
        ld a,0
        ret c
        call cust_move
        ld a,0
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
        jr nz,.step
        ld (ix+CU_ANIM),0
        ld a,1
        ret
.step:  call cust_next_step
        ld a,0
        ret nc
        ld a,2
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
        cp CS_EAT
        jr z,.timer
        call ent_walk
        or a
        ret z
        dec a
        jp nz,cust_vanish
        jp cust_arrive

.timer: dec (ix+CU_TIMER)
        ret nz
        ld a,(ix+CU_STATE)
        cp CS_SERVE
        jp z,cust_served
        cp CS_PLAY
        jp z,cust_played
        cp CS_EAT
        jp z,cust_ate
        jp cust_choose                  ; CS_WAIT: try again

; -----------------------------------------------------------------------------
cust_arrive:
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
        jr nz,.kant
        ld (ix+CU_STATE),CS_PLAY
        ld a,(ix+CU_TYPE)               ; a kid at a gambling machine: trouble
        cp TYPE_KID
        jp nz,play_timer
        call held_kind
        cp IK_GAMBLE
        jp nz,play_timer
        ld a,HEAT_KID
        call add_heat
        ld a,STR_MSG_KID
        call set_msg
        jp play_timer
.kant:  cp CS_TO_KANTINA
        jp nz,cust_vanish               ; CS_LEAVE: out of the door
        ld (ix+CU_STATE),CS_EAT
        ld (ix+CU_TIMER),EAT_FRAMES
        ret

; held_kind -- A = kind of the item this walker holds (IK_*), #FF if none
held_kind:
        ld a,(ix+CU_MACHINE)
        or a
        ld a,#FF
        ret z
        ld a,(ix+CU_MACHINE)
        dec a
        ld e,a
        ld d,0
        ld hl,obj_map
        add hl,de
        ld a,(hl)
        dec a
        ld hl,item_kind
        jp item_byte

; add_heat -- heat += A, saturating at 255
add_heat:
        ld hl,heat
        add a,(hl)
        jr nc,.s
        ld a,255
.s:     ld (hl),a
        ret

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

; book -- DE = drachmas: cash and HL = the month counter both go up
book:
        push de
        push hl
        ld hl,money
        call add32_16
        pop hl
        pop de
        jp add32_16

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
        ex de,hl
        ld hl,m_takings
        call book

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
; cust_choose -- pick a free working machine, weighted by popularity.
; Gambling machines only for adults - unless there is no guard and a kid
; feels lucky - and only while the basement is open.
; -----------------------------------------------------------------------------
cust_choose:
        call cust_release
        xor a                           ; may this one go downstairs?
        ld (cand_gamble),a
        ld a,(basement)
        or a
        jr z,.nog
        ld a,(bsmt_closed)
        or a
        jr nz,.nog
        ld a,(ix+CU_TYPE)
        cp TYPE_KID
        jr nz,.g
        ld a,(guard_hired)
        or a
        jr nz,.nog
        call rand
        and 3
        jr nz,.nog
.g:     ld a,1
        ld (cand_gamble),a
.nog:
        ld hl,obj_map                   ; candidates: machine, working, free,
        ld b,0                          ; with a walkable cell in front
        ld c,0                          ; C = cell index
.scan:  ld a,(hl)
        call obj_item
        jr c,.skip
        push hl
        ld hl,item_kind
        call item_byte
        cp IK_KANTINA
        jr z,.no
        cp IK_GAMBLE
        jr nz,.kind_ok
        ld a,(cand_gamble)
        or a
        jr z,.no
.kind_ok:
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
        ld e,b
        ld hl,cand
        add hl,de
        ld (hl),c
        inc b
.no:    pop hl
.skip:  inc hl
        inc c
        ld a,c
        cp WORLD-ROOM_W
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
        ld hl,item_pop
        call item_byte
        ld b,a
        call rand
        and 7
        cp b
        pop bc
        jr c,.chosen
        dec c
        jr nz,.try
.chosen:
        ld a,(cand_pick)
        call hold_machine
        ld a,(cand_pick)
        add a,ROOM_W                    ; stand in front of it
        call idx_to_cell
        ld (ix+CU_STATE),CS_TO_MACHINE
        ld (ix+CU_RETRY),0
        call cust_set_goal
        ret nc
        jp cust_leave

; hold_machine -- A = cell: reserve it for this walker
hold_machine:
        ld e,a
        inc a
        ld (ix+CU_MACHINE),a
        ld d,0
        ld hl,busy_map
        add hl,de
        ld a,(ix+CU_IDX)
        inc a
        ld (hl),a
        ret

; -----------------------------------------------------------------------------
; cust_played -- one token's worth of play is over
; -----------------------------------------------------------------------------
cust_played:
        dec (ix+CU_TOKENS)
        call held_kind                  ; gambling: the house takes the bet
        cp IK_GAMBLE
        jr nz,.wear
        ld de,GAMBLE_BET*CROWD
        ld hl,m_gambling
        call book
        ld a,HEAT_PLAY
        call add_heat
.wear:  call rand                       ; wear: 1 play in 4 costs 1%
        and 3
        jr nz,.needs
        ld a,(ix+CU_MACHINE)
        dec a
        ld e,a
        ld d,0
        ld hl,cond_map
        add hl,de
        dec (hl)
        jr nz,.needs
        push de                         ; broke down: sign on, column redrawn
        ld a,STR_MSG_BROKE
        call set_msg
        pop de
        ld a,e
        call redraw_cell
        jr .again

.needs: call rand                       ; playing makes you thirsty and hungry
        and 15
        add a,6
        add a,(ix+CU_THIRST)
        jr nc,.t
        ld a,255
.t:     ld (ix+CU_THIRST),a
        call rand
        and 7
        add a,3
        add a,(ix+CU_HUNGER)
        jr nc,.h
        ld a,255
.h:     ld (ix+CU_HUNGER),a
        ld a,(ix+CU_THIRST)
        cp NEED_LIMIT
        ld a,WANT_FRAPPE
        jp nc,go_kantina
        ld a,(ix+CU_HUNGER)
        cp NEED_LIMIT
        ld a,WANT_BOUGATSA
        jp nc,go_kantina

        ld a,(ix+CU_TOKENS)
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

; redraw_cell -- A = cell: if it is on the floor being looked at, re-render
; its column
redraw_cell:
        call idx_to_cell
        ld a,(view)
        or a
        ld a,e
        jr z,.g
        cp ROOM_H
        ret c
        jr .r
.g:     cp ROOM_H
        ret nc
.r:     ld a,d
        jp render_column

; -----------------------------------------------------------------------------
; go_kantina -- A = what this customer wants: walk to a kantina that has it,
; or go home grumbling
; -----------------------------------------------------------------------------
go_kantina:
        ld (ix+CU_WANT),a
        call cust_release
        ld a,(ix+CU_WANT)
        call stock_ptr
        ld a,(hl)
        or a
        jr z,.none
        ld hl,obj_map                   ; first kantina with a free front
        ld c,0
.scan:  ld a,(hl)
        cp ITEM_KANTINA+1
        jr nz,.n
        push hl
        ld e,c
        ld d,0
        ld hl,walk_map+ROOM_W
        add hl,de
        ld a,(hl)
        pop hl
        or a
        jr nz,.found
.n:     inc hl
        inc c
        ld a,c
        cp WORLD-ROOM_W
        jr nz,.scan
.none:  ld a,(ix+CU_WANT)
        cp WANT_FRAPPE
        ld a,STR_MSG_THIRSTY
        jr z,.m
        ld a,STR_MSG_HUNGRY
.m:     call set_msg
        jp cust_leave
.found: ld a,c
        add a,ROOM_W
        call idx_to_cell
        ld (ix+CU_STATE),CS_TO_KANTINA
        call cust_set_goal
        ret nc
        jp cust_leave

; stock_ptr -- A = WANT_* -> HL = its stock counter
stock_ptr:
        ld hl,frappe_stock
        cp WANT_FRAPPE
        ret z
        ld hl,bougatsa_stock
        ret

; -----------------------------------------------------------------------------
; cust_ate -- a frappe or a bougatsa: money in, need gone, back to playing
; -----------------------------------------------------------------------------
cust_ate:
        ld a,(ix+CU_WANT)
        call stock_ptr
        ld a,(hl)
        or a
        jr z,.gone                      ; somebody got the last one
        dec (hl)
        ld a,(ix+CU_WANT)
        cp WANT_FRAPPE
        ld de,FRAPPE_PRICE*CROWD
        jr z,.paid
        ld de,BOUGATSA_PRICE*CROWD
.paid:  ld hl,m_kantina
        call book
        ld a,3
        ld (hud_dirty),a
        ld a,(ix+CU_WANT)
        cp WANT_FRAPPE
        jr nz,.food
        ld (ix+CU_THIRST),0
        jr .back
.food:  ld (ix+CU_HUNGER),0
.back:  ld (ix+CU_WANT),0
        ld a,(ix+CU_TOKENS)
        or a
        jp nz,cust_choose
.gone:  jp cust_leave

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
        call pick_door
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
; cust_basement_leave -- the basement shuts: everyone down there, or on the
; way, goes home
; -----------------------------------------------------------------------------
cust_all_leave:
        xor a
        ld (queue_len),a
        ld (till_busy),a
        ld c,0
        jr leave_where
cust_basement_leave:
        ld c,1
leave_where:
        ld ix,cust_tab
        ld b,MAX_CUST
.l:     push bc
        ld a,(ix+CU_STATE)
        or a
        jr z,.n
        cp CS_LEAVE
        jr z,.n
        ld a,c
        or a
        jr z,.go
        ld a,(ix+CU_CY)                 ; basement only: down there or headed there
        cp ROOM_H
        jr nc,.go
        ld a,(ix+CU_GY)
        cp ROOM_H
        jr c,.n
.go:    call cust_leave
.n:     ld de,CU_SIZE
        add ix,de
        pop bc
        djnz .l
        ret

; =============================================================================
; the electrician
; =============================================================================

; elec_start -- shop opens: at his bench if hired
elec_start:
        ld a,ELEC
        call cust_ptr
        ld (ix+CU_STATE),CS_FREE
        ld a,(elec_hired)
        or a
        ret z
        ld d,ELEC_HOME_X
        ld e,ELEC_HOME_Y
        call ent_place
        ld (ix+CU_TYPE),TYPE_ELEC
        ld (ix+CU_STATE),ES_IDLE
        ret

; elec_update -- one tick
elec_update:
        ld a,ELEC
        call cust_ptr
        ld a,(ix+CU_STATE)
        cp ES_IDLE
        jr z,.idle
        cp ES_FIX
        jr z,.fix
        cp ES_TO_JOB
        jr z,.walk
        cp ES_HOME
        ret nz
.walk:  call ent_walk
        or a
        ret z
        dec a
        jr nz,.home                     ; stuck: give up the job
        ld a,(ix+CU_STATE)
        cp ES_HOME
        jr z,.idle_now
        ld (ix+CU_STATE),ES_FIX
        ld (ix+CU_TIMER),FIX_FRAMES
        ret
.idle_now:
        ld (ix+CU_STATE),ES_IDLE
        ret

.fix:   dec (ix+CU_TIMER)
        ret nz
        ld a,(ix+CU_MACHINE)            ; as good as new
        dec a
        ld e,a
        ld d,0
        ld hl,cond_map
        add hl,de
        ld a,(hl)
        ld (hl),COND_NEW
        or a
        push de
        ld a,e
        call z,redraw_cell              ; the out-of-order sign comes off
        ld de,PARTS_COST
        ld hl,m_repairs
        call add32_16
        ld hl,money
        ld de,parts_cost_32
        call sub32
        jr nc,.paid
        ld hl,0                         ; could not pay the parts: they come
        ld (money),hl                   ; out of what is left
        ld (money+2),hl
.paid:  pop de
        ld a,STR_MSG_FIXED
        call set_msg
.home:  call cust_release
        ld d,ELEC_HOME_X
        ld e,ELEC_HOME_Y
        ld (ix+CU_STATE),ES_HOME
        call cust_set_goal
        ret nc
        ld (ix+CU_STATE),ES_IDLE        ; cannot get back: work from here
        ret

.idle:  ld a,(sim_ticks)                ; look for work every 16 ticks
        and 15
        ret nz
        ld hl,obj_map
        ld c,0
.scan:  ld a,(hl)
        call obj_item
        jr c,.next
        push hl
        ld hl,item_kind
        call item_byte
        pop hl
        cp IK_KANTINA
        jr z,.next
        push hl
        ld e,c
        ld d,0
        ld hl,cond_map
        add hl,de
        ld a,(hl)
        cp ELEC_JOB_COND
        jr nc,.no
        ld hl,busy_map
        add hl,de
        ld a,(hl)
        or a
        jr nz,.no
        ld hl,walk_map+ROOM_W
        add hl,de
        ld a,(hl)
        or a
        jr nz,.job
.no:    pop hl
.next:  inc hl
        inc c
        ld a,c
        cp WORLD-ROOM_W
        jr nz,.scan
        ret
.job:   pop hl
        ld a,c
        push af
        call hold_machine
        pop af
        add a,ROOM_W
        call idx_to_cell
        ld (ix+CU_STATE),ES_TO_JOB
        call cust_set_goal
        ret nc
        call cust_release
        ld (ix+CU_STATE),ES_IDLE
        ret

parts_cost_32:
        dw PARTS_COST, 0

; =============================================================================
; drawing (RAM_SPRITES paged in, back buffer target)
; =============================================================================

; -----------------------------------------------------------------------------
; draw_customers -- every walker on the floor in view, back to front, with
; cabinet occlusion
; -----------------------------------------------------------------------------
draw_customers:
        ld hl,sort_buf                  ; (top line, index) pairs
        ld ix,cust_tab
        ld bc,N_ENT*256
.c:     ld a,(ix+CU_STATE)
        or a
        jr z,.n
        ld a,(ix+CU_CY)                 ; on the floor we are looking at?
        cp ROOM_H
        ld a,0
        jr c,.fl
        inc a
.fl:    push hl
        ld hl,view
        cp (hl)
        pop hl
        jr nz,.n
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
; cust_draw -- the walker at IX
; -----------------------------------------------------------------------------
cust_draw:
        ld a,(ix+CU_STATE)
        ld hl,state_pose
        call item_byte                  ; (any byte table will do)
        ld b,a
        cp 1
        jr nz,.frame
        ld b,0                          ; walking: alternate the two frames
        ld a,(ix+CU_ANIM)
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
        ; draw it again over the walker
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
; occlude -- D,E = cell on the floor in view: if it holds an item, draw it
; (and its out-of-order sign) directly into the back buffer
; -----------------------------------------------------------------------------
occlude:
        push de
        call view_row
        call map_index
        pop de
        push hl
        ld bc,obj_map
        add hl,bc
        ld a,(hl)
        pop hl
        call obj_item
        ret c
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

; sign_offset -- D,E = cell where an item sprite starts (row on its floor)
; -> HL = offset of its out-of-order sign (over the screen)
sign_offset:
        ld a,d
        add a,a
        add a,a
        add a,a
        add a,2
        ld c,a
        ld a,e
        cp ROOM_H
        jr c,.r
        sub ROOM_H
.r:     add a,a
        add a,a
        add a,a
        add a,a
        add a,8
        jp scr_offset
