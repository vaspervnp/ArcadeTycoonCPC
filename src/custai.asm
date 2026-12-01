; =============================================================================
; custai.asm -- customers and the electrician: state machines, movement
; (high RAM: runs with RAM_MAIN paged in; drawing is in draw.asm)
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
; Every on-screen visitor stands for a crowd of real ones: one sprite buying
; 10 tokens books 10 * crowd tokens. The crowd grows with the shop's appeal
; (crowd = 5 + 10 * appeal, see sim_spawn): the screen only ever holds eight
; customers, but a floor full of new games is a busier shop than two worn-out
; cabinets. Snacks and bets are per person at the counter or the machine and
; use the fixed CROWD. That keeps the screen readable while the month's
; takings stay in a believable range.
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
CU_KAGOURA      equ 21              ; 1: kicks the machines when he loses
CU_SIZE         equ 22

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

WANT_FRAPPE     equ 1               ; drinks: 1 and 4, food: 2 and 3, and
WANT_BOUGATSA   equ 2               ; 5 - want is the other one of the kind
WANT_TOAST      equ 3
WANT_JUICE      equ 4
FRAPPE_TOKENS   equ 4               ; a frappe: stamina for four more tokens
MORNING_HUNGER  equ 60              ; morning arrivals: the bougatsa rush
NEED_LIMIT      equ 100

QUEUE_X         equ 2               ; where the line forms
QUEUE_Y         equ 8
TILL_X          equ 1               ; in front of the cashier
TILL_Y          equ 8
DOOR_X          equ 4               ; door cells are (4,9) and (5,9)
DOOR_Y          equ 9

SERVE_FRAMES    equ 40
SERVE_FAST      equ 15              ; with a second cashier at the till
QUEUE_PATIENCE  equ 3               ; this many in the line: they go home
KICK_WEAR       equ 5               ; % a kagouras's kick costs
PLAY_FRAMES     equ 80              ; + 0..127 per token
WAIT_FRAMES     equ 120
EAT_FRAMES      equ 40
FIX_FRAMES      equ 120
MAX_RETRY       equ 3

; money: 1982 drachmas (scaled by inflation when booked)
GAMBLE_BET      equ 100             ; per play on a froutaki / poker
FRAPPE_PRICE    equ 50
BOUGATSA_PRICE  equ 80
LOW_STOCK       equ 3               ; portions left: time to order more
TOAST_PRICE     equ 100             ; ham and cheese
JUICE_PRICE     equ 40              ; Amita Motion
MAX_TOKENS      equ 60              ; per visit
HEAT_PLAY       equ 1               ; per gambling play
HEAT_KID        equ 20              ; a kid found his way downstairs
PARTS_COST      equ 5000            ; per electrician repair
ELEC_JOB_COND   equ 25              ; he services machines below this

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
        cp TYPE_KID                     ; a kid, in thick smoke: turns round
        jr nz,.in
        ld a,(smoke)
        cp SMOKE_KIDS
        jr c,.in
        ld a,(msg_id)
        cp STR_MSG_SMOKY
        ld a,STR_MSG_SMOKY
        call nz,set_msg
        scf
        ret
.in:    ld (ix+CU_KAGOURA),0            ; one grown-up in eight: a kagouras
        cp TYPE_KID
        jr z,.nk
        call rand
        and 7
        jr nz,.nk
        ld a,(guard_hired)              ; the guard sends him packing
        or a
        jr z,.kag
        ld a,(msg_id)
        cp STR_MSG_BOUNCED
        ld a,STR_MSG_BOUNCED
        call nz,set_msg
        scf
        ret
.kag:   ld (ix+CU_KAGOURA),1
.nk:    ld b,21
        call rand_below
        add a,10                        ; budget 100..300 GRD
        ld (ix+CU_TOKENS),a
        call rand
        and 63
        ld (ix+CU_THIRST),a
        call rand
        and 63
        ld b,a
        ld a,(day_timer)                ; the morning: in for a bougatsa
        cp DAY_FRAMES/2
        ld a,b
        jr c,.pm
        add a,MORNING_HUNGER
.pm:    ld (ix+CU_HUNGER),a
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
        ld a,(queue_len)                ; too long a line: home
        cp QUEUE_PATIENCE
        jr c,.join
        ld a,(msg_id)
        cp STR_MSG_QUEUE
        ld a,STR_MSG_QUEUE
        call nz,set_msg
        jp cust_leave
.join:  ld a,(queue_len)                ; join the end of the line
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
        ld a,(cashier2)                 ; two at the till: quicker
        or a
        ld a,SERVE_FRAMES
        jr z,.sv
        ld a,SERVE_FAST
.sv:    ld (ix+CU_TIMER),a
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

; book24 -- E:HL drachmas: cash and the month counter at BC both go up
book24:
        ld (book_tmp),hl
        ld a,e
        ld (book_tmp+2),a
        xor a
        ld (book_tmp+3),a
        push bc
        ld hl,money
        ld de,book_tmp
        call add32
        pop hl
        ld de,book_tmp
        jp add32

; book_infl -- HL = 1982 amount / 10: today's value into cash and (BC)
book_infl:
        push bc
        call infl_mul
        pop bc
        jr book24

; -----------------------------------------------------------------------------
; cust_served -- tokens bought: book the takings, then go and play
; -----------------------------------------------------------------------------
cust_served:
        xor a
        ld (till_busy),a
        ld l,(ix+CU_TOKENS)             ; budget: 1982 drachmas / 10 ...
        ld h,0
        call infl_mul                   ; ... HL = today's drachmas
        ld a,(ev_tourists)              ; 1997: tourists spend half as much again
        or a
        jr z,.nt
        ld d,h
        ld e,l
        srl d
        rr e
        add hl,de
.nt:    ld e,0
        ld a,(token_price)
        ld c,a
        call div24_8                    ; HL = tokens it buys
        ld a,h
        or a
        jr nz,.cap
        ld a,l
        cp MAX_TOKENS+1
        jr c,.some
.cap:   ld a,MAX_TOKENS
.some:  or a
        jr nz,.st
        inc a
.st:    ld (ix+CU_TOKENS),a

        ld l,a                          ; takings = tokens * price * crowd
        ld h,0
        ld a,(token_price)
        call mul16x8
        ld a,(crowd_now)
        call mul16x8
        ld bc,m_takings
        call book24

        ld l,(ix+CU_TOKENS)             ; tokens sold
        ld h,0
        ld a,(crowd_now)
        call mul16x8
        ex de,hl
        ld hl,m_tokens
        call add32_16
        ld a,(crowd_now)                    ; visitors
        ld e,a
        ld d,0
        ld hl,m_visitors
        call add32_16
        ld a,3                          ; HUD numbers changed
        ld (hud_dirty),a
        ld a,SFX_COIN                   ; tokens into the hand
        call sfx_play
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
        call item_pop_now               ; old games get picked less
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
        call smoke_play                 ; smokers: smoke, and burns
        ld a,(ix+CU_KAGOURA)            ; a kagouras who lost: a kick
        or a
        jr z,.nokick
        call rand
        and 3
        jr nz,.nokick
        ld a,(ix+CU_MACHINE)
        dec a
        ld e,a
        ld d,0
        ld hl,cond_map
        add hl,de
        ld a,(hl)
        sub KICK_WEAR
        jr nc,.k
        xor a
.k:     ld (hl),a
        or a
        jp z,.broke                     ; kicked to pieces
        ld a,SFX_KICK
        call sfx_play
        ld a,(msg_id)
        cp STR_MSG_KICK
        ld a,STR_MSG_KICK
        call nz,set_msg
.nokick:
        call rand                       ; now and then a bleep from the floor
        and 3
        call z,arcade_bleep
        call held_kind                  ; gambling: the house takes the bet
        cp IK_GAMBLE
        jr nz,.arcade
        ld hl,GAMBLE_BET*CROWD/10
        ld bc,m_gambling
        call book_infl
        ld a,HEAT_PLAY
        call add_heat
        jr .wear
.arcade:
        ld a,(ev_basket)                ; EuroBasket fever: basketball players
        or a                            ; come back for more tokens
        jr z,.wear
        ld a,(ix+CU_MACHINE)
        dec a
        ld e,a
        ld d,0
        ld hl,obj_map
        add hl,de
        ld a,(hl)
        dec a
        ld hl,item_flags
        call item_byte
        and IF_BASKET
        jr z,.wear
        ld a,(token_price)              ; 2 more tokens * crowd
        add a,a
        ld l,a
        ld h,0
        jr nc,.b
        inc h
.b:     ld a,(crowd_now)
        call mul16x8
        ld bc,m_takings
        call book24
.wear:  ld a,(ix+CU_MACHINE)            ; wear: 1 play in 4 costs 1%,
        dec a                           ; 1 in 2 on a pinball
        ld e,a
        ld d,0
        ld hl,obj_map
        add hl,de
        ld a,(hl)
        dec a
        ld hl,item_flags
        call item_byte
        and IF_MECH
        xor IF_MECH                     ; pinball: 0, else 2
        or 1                            ; -> mask 1 or 3
        ld b,a
        call rand
        and b
        jr nz,.needs
        ld a,(ix+CU_MACHINE)
        dec a
        ld e,a
        ld d,0
        ld hl,cond_map
        add hl,de
        dec (hl)
        jr nz,.needs
.broke: push de                         ; broke down: sign on, column redrawn
        call rand                       ; the joystick, the coin slot or the
        and 3                           ; monitor
        cp 3
        jr nz,.bm
        xor a
.bm:    add a,STR_MSG_BROKE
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
        ld a,(ix+CU_THIRST)             ; thirsty: a frappe, or a juice
        cp NEED_LIMIT                   ; for the kids
        jr c,.food
        ld a,(ix+CU_TYPE)
        cp TYPE_KID
        ld a,WANT_JUICE
        jp z,go_kantina
        ld a,WANT_FRAPPE
        jp go_kantina
.food:  ld a,(ix+CU_HUNGER)             ; hungry: bougatsa in the morning,
        cp NEED_LIMIT                   ; a toast later in the day
        jr c,.fed
        ld a,(day_timer)
        cp DAY_FRAMES/2
        ld a,WANT_BOUGATSA
        jp nc,go_kantina
        ld a,WANT_TOAST
        jp go_kantina
.fed:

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
        ld hl,obj_map                   ; first kantina with a free front
        ld bc,0                         ; (B: a kantina at all, C: the cell)
.scan:  ld a,(hl)
        cp ITEM_KANTINA+1
        jr nz,.n
        ld b,1
        push hl
        ld e,c
        ld d,0
        ld hl,walk_map+ROOM_W
        add hl,de
        ld a,(hl)
        pop hl
        or a
        jr nz,.free
.n:     inc hl
        inc c
        ld a,c
        cp WORLD-ROOM_W
        jr nz,.scan
        ld a,b
        or a
        ld a,STR_MSG_NOSNACK            ; no kantina: nothing to order either
        jr z,.m
        ld c,#FF                        ; a kantina, but no free front
.free:  push bc
        ld a,(ix+CU_WANT)
        call stock_ptr
        ld a,(hl)
        or a
        jr nz,.stock
        ld a,5                          ; none of that: the other of the kind
        sub (ix+CU_WANT)
        ld (ix+CU_WANT),a
        call stock_ptr
        ld a,(hl)
        or a
        jr z,.none
.stock: pop bc
        ld a,c
        cp #FF
        jr nz,.found
        ld a,STR_MSG_KBUSY
        jr .m
.none:  pop bc
        ld a,(ix+CU_WANT)
        dec a                           ; drinks (1, 4) -> 0, 3
        and 1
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

; stock_ptr -- A = WANT_* -> HL = its stock counter (frappe, bougatsa,
; toast, juice are consecutive)
stock_ptr:
        ld hl,frappe_stock-1
        add a,l
        ld l,a
        ret nc
        inc h
        ret

; what a portion sells for, 1982 drachmas x CROWD / 10 (book_infl)
snack_price:
        dw FRAPPE_PRICE*CROWD/10, BOUGATSA_PRICE*CROWD/10
        dw TOAST_PRICE*CROWD/10, JUICE_PRICE*CROWD/10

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
        ld a,(hl)
        call stock_warn                 ; running low / out: say so
        ld a,(ix+CU_WANT)
        dec a
        add a,a
        ld e,a
        ld d,0
        ld hl,snack_price
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld bc,m_kantina
        call book_infl
        ld a,3
        ld (hud_dirty),a
        ld a,(ix+CU_WANT)
        dec a
        and 1                           ; 0 = a drink, 1 = food
        jr nz,.food
        ld (ix+CU_THIRST),0
        ld a,(ix+CU_WANT)
        cp WANT_FRAPPE
        call z,frappe_stamina
        jr .back
.food:  ld (ix+CU_HUNGER),0
.back:  ld (ix+CU_WANT),0
        ld a,(ix+CU_TOKENS)
        or a
        jp nz,cust_choose
.gone:  jp cust_leave

; stock_warn -- A = portions left of what IX just had. At LOW_STOCK and at
; none, the message line says so with the key that orders more, and the item
; is remembered for the next prep (stock_remind)
stock_warn:
        or a
        ld b,STR_MSG_OUT_F-1
        jr z,.say
        cp LOW_STOCK
        ret nz
        ld b,STR_MSG_LOW_F-1
.say:   ld e,(ix+CU_WANT)
        ld d,0
        ld hl,low_flags-1
        add hl,de
        ld (hl),1
        ld a,e
        add a,b
        jp set_msg

; stock_remind -- -> A = a message for the prep after a month in which
; something ran low and is still low (NO_MSG if none); forgets them all
stock_remind:
        ld a,NO_MSG
        ld (sr_msg),a
        ld c,WANT_JUICE                 ; last to first: the first one wins
.it:    ld e,c
        ld d,0
        ld hl,low_flags-1
        add hl,de
        ld a,(hl)
        ld (hl),0
        or a
        jr z,.n
        ld a,c
        call stock_ptr
        ld a,(hl)
        ld b,STR_MSG_OUT_F-1
        or a
        jr z,.got
        cp LOW_STOCK+1
        jr nc,.n
        ld b,STR_MSG_LOW_F-1
.got:   ld a,c
        add a,b
        ld (sr_msg),a
.n:     dec c
        jr nz,.it
        ld a,(sr_msg)
        ret

; frappe_stamina -- a frappe: the stamina for FRAPPE_TOKENS more, bought on
; the spot (tokens * price * crowd)
frappe_stamina:
        ld a,(ix+CU_TOKENS)
        add a,FRAPPE_TOKENS
        ld (ix+CU_TOKENS),a
        ld a,(token_price)
        ld l,a
        ld h,0
        ld a,FRAPPE_TOKENS
        call mul16x8
        ld a,(crowd_now)
        call mul16x8
        ld bc,m_takings
        call book24
        ld a,(crowd_now)
        ld l,a
        ld h,0
        ld a,FRAPPE_TOKENS
        call mul16x8
        ex de,hl
        ld hl,m_tokens
        jp add32_16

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
        jp z,.idle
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
        ld hl,PARTS_COST/10             ; parts, at today's prices
        call infl_mul
        ld iy,book_tmp
        call store24
        ld hl,m_repairs
        ld de,book_tmp
        call add32
        ld hl,money
        ld de,book_tmp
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


