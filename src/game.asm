; =============================================================================
; game.asm -- start, main loop, prep phase (shop closed), HUD (high RAM)
; =============================================================================

START_CASH      equ 750000              ; drachmas, January 1982
START_YEAR      equ 1982
START_PRICE     equ 20                  ; drachmas per token (marka)
PRICE_MIN       equ 10
PRICE_MAX       equ 250                 ; steps of 5 / 10 / 25 above 50 / 100
COND_NEW        equ 100

DIG_COST        equ 350000              ; the secret basement
ROOM_COST       equ 300000              ; a wall down, 1982 money (x inflation)
STOCK_ORDER     equ 10                  ; units per F / B press (x CROWD portions)
STOCK_MAX       equ 99
FRAPPE_COST     equ 20                  ; wholesale, per portion (1982)
BOUGATSA_COST   equ 30
TOAST_COST      equ 40
JUICE_COST      equ 15
STOCK_COST_F    equ STOCK_ORDER*CROWD*FRAPPE_COST/10    ; per order, /10 for infl_mul
STOCK_COST_B    equ STOCK_ORDER*CROWD*BOUGATSA_COST/10
STOCK_COST_T    equ STOCK_ORDER*CROWD*TOAST_COST/10
STOCK_COST_J    equ STOCK_ORDER*CROWD*JUICE_COST/10
HELP_PAGES      equ 6
HELP_TICKS      equ 150                 ; main-loop passes per help page

CUR_MIN_X       equ 1
CUR_MAX_X       equ ROOM_W-2
CUR_MIN_Y       equ 2
CUR_MAX_Y       equ ROOM_H-2

NO_MSG          equ #FF
ERASE_MAX       equ N_ENT+2             ; rectangles to erase per buffer

; -----------------------------------------------------------------------------
game_main:
        ld a,r                          ; seed the RNG from the refresh register
        ld l,a
        ld a,(frame_count)
        ld h,a
        set 0,l                         ; never zero
        ld (rng_seed),hl
        ld a,SONG_TITLE
        call music_play
        ld b,NO_MSG
.title: call title_page
        or a
        jr z,.new
        call load_game
        ld b,STR_T_NOSAVE
        jr nc,.title
        call after_load
        jr .go
.new:   call new_game
        call ensure_eras
        call starter_page               ; three of the four 1982 cabinets
        jr .shop
.go:    call ensure_eras
.shop:  call enter_shop
        ld a,SONG_SHOP                  ; the radio in the shop
        call music_play

.loop:  ld hl,loop_count
        inc (hl)
        call input_update
        ld a,(act5_edge)                ; RETURN / ENTER: the menu of what can
        and ACT5_MENU                   ; be done now; its choice presses
        jr z,.nomenu                    ; that key for this pass
        call menu_screen
        push af
        call enter_shop
        pop af
        call c,menu_press
.nomenu:
        ld a,(act_edge)                 ; L works in every phase
        and ACT_LANG
        jr z,.nolang
        ld a,(language)
        xor 1
        ld (language),a
        call hud_changed
.nolang:
        ld a,(act4_edge)                ; f1: the help page, in every phase
        and ACT4_HELP
        jr z,.nohelp
        call help_screen
        call enter_shop
        jp .loop
.nohelp:
        ld a,(act3_edge)                ; V: the other floor, in every phase
        and ACT3_VIEW
        call nz,toggle_view
        ld a,(act4_edge)                ; M: radio on / off
        and ACT4_MUSIC
        call nz,music_toggle
        ld a,(act4_edge)                ; W: save (prep only)
        and ACT4_SAVE
        jr z,.nosave
        ld a,(phase)
        or a
        call z,save_game
.nosave:
        ld a,(phase)
        cp PH_OPEN
        jr z,.open
        call prep_input
        call help_tick
        call draw_frame
        jr .flip

.open:  ld a,(act_edge)                 ; SPACE: fast forward on/off
        and ACT_PLACE
        jr z,.nofast
        ld a,(alarm)                    ; (not while the police are coming)
        or a
        jr nz,.nofast
        ld a,(fast)
        xor 1
        ld (fast),a
        call hud_changed
.nofast:
        ld a,(act3_edge)
        and ACT3_HIDE
        call nz,raid_hide
        ld a,(act3_edge)                ; B: a fakelaki for the police, or
        and ACT3_B                      ; else more bougatsa
        jr z,.nob
        ld a,(alarm)
        or a
        jr z,.ordb
        call raid_bribe
        jr .nob
.ordb:  ld a,WANT_BOUGATSA
        call order_stock
.nob:   call open_orders                ; F, K, J: the kantina, while open too
        call sim_run
        call draw_frame
        ld a,(go_report)
        or a
        jr z,.flip
        call show_report
        jp .loop
.flip:  ld a,(full_hud_off)             ; leaving the report page: the split
        or a                            ; comes back with this flip
        jr z,.f
        xor a
        ld (full_hud),a
        ld (full_hud_off),a
.f:     call scr_flip
        jp .loop

; -----------------------------------------------------------------------------
; new_game -- January 1982, one small room, 750.000 drachmas
; -----------------------------------------------------------------------------
new_game:
        call month_reset                ; (adds to tot_visitors, cleared next)
        ld a,(language)                 ; everything saved goes, but the language
        push af
        ld hl,save_start
        ld de,save_start+1
        ld bc,SAVE_LEN-1
        ld (hl),0
        ldir
        pop af
        ld (language),a
        xor a
        ld (m_bankrupt_last),a
        ld (alarm),a
        ld (fast),a
        ld (bsmt_closed),a
        ld (go_report),a
        ld (closing),a
        call room_init
        ld hl,START_CASH & #FFFF
        ld (money),hl
        ld hl,START_CASH >> 16
        ld (money+2),hl
        ld hl,START_YEAR
        ld (year),hl
        xor a
        ld (month),a
        ld (view),a
        ld (sel_machine),a
        ld a,START_PRICE
        ld (token_price),a
        ld a,4
        ld (cur_x),a
        ld a,5
        ld (cur_y),a
        call start_common
        ld a,STR_MSG_WELCOME
        jp set_msg

; after_load -- a saved game is in place: rebuild what is not saved
after_load:
        xor a
        ld (view),a
        call start_common
        call first_item
        ld a,STR_MSG_LOADED
        jp set_msg

start_common:
        xor a
        ld (phase),a
        ld hl,low_flags
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        ld a,HELP_TICKS
        ld (help_timer),a
        call cust_reset
        jp calendar_update

; help_tick -- cycle the prep help line through its pages
help_tick:
        ld hl,help_timer
        dec (hl)
        ret nz
        ld (hl),HELP_TICKS
        ld a,(help_page)
        inc a
        cp HELP_PAGES
        jr c,.p
        xor a
.p:     ld (help_page),a
        jr hud_changed

; -----------------------------------------------------------------------------
set_msg:
        ld (msg_id),a
        push hl                         ; a sound to go with it?
        push bc
        ld c,a
        ld hl,msg_sfx
.s:     ld a,(hl)
        cp #FF
        jr z,.q
        inc hl
        cp c
        ld a,(hl)
        inc hl
        jr nz,.s
        call sfx_play
.q:     pop bc
        pop hl
        xor a
        ld (msg_has_val),a
hud_changed:
        ld a,3
        ld (hud_dirty),a
        ret

; messages that make a sound (message, effect), &FF ends
msg_sfx:
        db STR_MSG_PLACED, SFX_BUY,     STR_MSG_SOLD, SFX_SELL
        db STR_MSG_BLOCKED, SFX_ERROR,  STR_MSG_NOCASH, SFX_ERROR
        db STR_MSG_NOTHING, SFX_ERROR,  STR_MSG_NOMACH, SFX_ERROR
        db STR_MSG_NODIG, SFX_ERROR,    STR_MSG_HAVEBSMT, SFX_ERROR
        db STR_MSG_NOBSMT, SFX_ERROR,   STR_MSG_WRONGFLOOR, SFX_ERROR
        db STR_MSG_NOKANTINA, SFX_ERROR, STR_MSG_STOCKFULL, SFX_ERROR
        db STR_MSG_NOEXPAND, SFX_ERROR, STR_MSG_NOTNEXT, SFX_ERROR
        db STR_MSG_NEEDROOM4, SFX_ERROR, STR_MSG_EXPANDED, SFX_DIG
        db STR_MSG_DISKERR, SFX_ERROR,  STR_MSG_THIRSTY, SFX_ERROR
        db STR_MSG_HUNGRY, SFX_ERROR,   STR_MSG_KID, SFX_ERROR
        db STR_MSG_REPAIRED, SFX_REPAIR, STR_MSG_FIXED, SFX_REPAIR
        db STR_MSG_BROKE, SFX_BREAK,    STR_MSG_DUG, SFX_DIG
        db STR_MSG_BROKE2, SFX_BREAK,   STR_MSG_BROKE3, SFX_BREAK
        db STR_MSG_HIRE_C, SFX_COIN,    STR_MSG_BOUNCED, SFX_HIDE
        db STR_MSG_QUEUE, SFX_ERROR
        db STR_MSG_HIRE_E, SFX_COIN,    STR_MSG_HIRE_G, SFX_COIN
        db STR_MSG_HIRE_T, SFX_COIN,    STR_MSG_FRAPPE, SFX_COIN
        db STR_MSG_BOUGATSA, SFX_COIN,  STR_MSG_BRIBED, SFX_COIN
        db STR_MSG_TOAST, SFX_COIN,     STR_MSG_JUICE, SFX_COIN
        db STR_MSG_OPENED, SFX_BELL,    STR_MSG_NEWGAME, SFX_BELL
        db STR_MSG_SAVED, SFX_BELL,     STR_MSG_HIDDEN, SFX_HIDE
        db STR_MSG_RAIDED, SFX_RAID
        db STR_MSG_LOW_F, SFX_BELL,     STR_MSG_LOW_B, SFX_BELL
        db STR_MSG_LOW_T, SFX_BELL,     STR_MSG_LOW_J, SFX_BELL
        db STR_MSG_OUT_F, SFX_ERROR,    STR_MSG_OUT_B, SFX_ERROR
        db STR_MSG_OUT_T, SFX_ERROR,    STR_MSG_OUT_J, SFX_ERROR
        db STR_MSG_NOSNACK, SFX_ERROR,  STR_MSG_KBUSY, SFX_ERROR
        db #FF

; set_msg_val -- A = message, (msg_val) = amount in drachmas shown after it
set_msg_val:
        call set_msg
        ld a,1
        ld (msg_has_val),a
        ret

; set_msg_num -- A = message, B = plain number shown after it
set_msg_num:
        call set_msg
        ld l,b
        ld h,0
        ld (msg_val),hl
        ld hl,0
        ld (msg_val+2),hl
        ld a,2
        ld (msg_has_val),a
        ret

; -----------------------------------------------------------------------------
; toggle_view -- look at the other floor (once there is a basement)
; -----------------------------------------------------------------------------
toggle_view:
        ld a,(basement)
        or a
        ld a,STR_MSG_NOBSMT
        jp z,set_msg
        ld a,(view)
        xor 1
        ld (view),a
        call first_item                 ; something that belongs down here
        call render_all
        jp hud_changed

; first_item -- select the first item that may go on the floor in view
first_item:
        ld a,ITEM_COUNT-1
        ld (sel_machine),a
        ; fall through

; next_item -- select the next item for the floor in view that is out yet
next_item:
        ld a,(sel_machine)
        ld b,ITEM_COUNT
.n:     inc a
        cp ITEM_COUNT
        jr c,.c
        xor a
.c:     ld c,a
        ld hl,item_floor
        call item_byte
        ld hl,view
        cp (hl)
        jr nz,.skip
        ld a,c
        call item_age
        jr c,.skip
        ld a,c
        ld (sel_machine),a
        ret
.skip:  ld a,c
        djnz .n
        ret

; item_desc -- show the selected game's one-liner
item_desc:
        ld a,(sel_machine)
        cp AGE_ITEMS                    ; games and pinballs have one
        jp nc,hud_changed
        add a,STR_DESC0
        jp set_msg

; -----------------------------------------------------------------------------
; prep_input -- shop closed: cursor, building, staff, stock, open
; -----------------------------------------------------------------------------
prep_input:
        ld a,(act_edge)
        ld c,a
        ld hl,cur_y
        bit 0,c                         ; up
        jr z,.nu
        ld a,(hl)
        cp CUR_MIN_Y
        jr z,.nu
        dec (hl)
.nu:    bit 1,c                         ; down
        jr z,.nd
        ld a,(hl)
        cp CUR_MAX_Y
        jr z,.nd
        inc (hl)
.nd:    ld hl,cur_x
        bit 2,c                         ; left
        jr z,.nl
        ld a,(hl)
        cp CUR_MIN_X
        jr z,.nl
        dec (hl)
.nl:    bit 3,c                         ; right
        jr z,.nr
        ld a,(hl)
        cp CUR_MAX_X
        jr z,.nr
        inc (hl)
.nr:    bit 6,c                         ; TAB / fire 2: next item
        jr z,.nnext
        push bc
        call next_item
        call item_desc
        pop bc
.nnext: bit 4,c
        jr z,.nplace
        push bc
        call try_place
        pop bc
.nplace:
        bit 5,c
        jr z,.nsell
        call try_sell

.nsell: ld a,(act2_edge)
        ld c,a
        and ACT2_SELS                   ; 1-4: arcade machines (ground floor)
        jr z,.ndig
        ld a,(view)
        or a
        jr nz,.ndig
        ld a,c
        ld b,0
.find:  rrca
        jr c,.got
        inc b
        jr .find
.got:   ld a,b
        ld (sel_machine),a
        push bc
        call hud_changed
        pop bc
.ndig:  bit 5,c                         ; R: repair
        jr z,.nrep
        push bc
        call try_repair
        pop bc
.nrep:  bit 6,c                         ; , : cheaper tokens
        jr z,.nlow
        push bc
        call price_down
        pop bc
.nlow:  bit 7,c                         ; . : dearer tokens
        jr z,.nhigh
        push bc
        call price_up
        pop bc
.nhigh: bit 4,c                         ; S: open the shop
        jp nz,sim_open

        ld a,(act4_edge)                ; X: knock down a wall
        and ACT4_EXPAND
        call nz,try_expand
        ld a,(act4_edge)                ; C: a second cashier
        and ACT4_CASHIER
        call nz,toggle_cashier
        ld a,(act4_edge)                ; D: decor and amenities
        and ACT4_DECOR
        jp nz,decor_page
        ld a,(act4_edge)                ; K: toast, J: Amita Motion
        and ACT4_TOAST
        ld a,WANT_TOAST
        call nz,order_stock
        ld a,(act4_edge)
        and ACT4_JUICE
        ld a,WANT_JUICE
        call nz,order_stock
        ld a,(act3_edge)                ; third key byte
        ld c,a
        bit 1,c
        jr z,.n_u
        push bc
        call try_dig
        pop bc
.n_u:   bit 2,c
        jr z,.n_e
        push bc
        call toggle_elec
        pop bc
.n_e:   bit 3,c
        jr z,.n_g
        push bc
        call toggle_guard
        pop bc
.n_g:   bit 4,c
        jr z,.n_t
        push bc
        call toggle_lookout
        pop bc
.n_t:   bit 5,c
        jr z,.n_f
        push bc
        ld a,WANT_FRAPPE
        call order_stock
        pop bc
.n_f:   bit 6,c
        ret z
        ld a,WANT_BOUGATSA
        jp order_stock

; price_step -- A = token price -> B = step to the next one up
price_step:
        ld b,5
        cp 50
        ret c
        ld b,10
        cp 100
        ret c
        ld b,25
        ret

price_up:
        ld a,(token_price)
        cp PRICE_MAX
        ret nc
        call price_step
        add a,b
        jr price_set
price_down:
        ld a,(token_price)
        cp PRICE_MIN+1
        ret c
        dec a                           ; the step below the price
        call price_step
        inc a
        sub b
price_set:
        ld (token_price),a
        jp hud_changed


; -----------------------------------------------------------------------------
try_place:
        call cursor_cell
        call cell_free
        ld a,STR_MSG_BLOCKED
        jp nz,set_msg
        ld a,(sel_machine)              ; right floor for this item?
        ld hl,item_floor
        call item_byte
        or a
        ld b,TF_GROUND
        jr z,.fl
        ld b,TF_BASEMENT
.fl:    push bc
        call cursor_cell
        call cell_free
        pop bc
        and b
        ld a,STR_MSG_WRONGFLOOR
        jp z,set_msg
        ld a,(sel_machine)
        call price_now
        ld hl,money
        call sub32
        ld a,STR_MSG_NOCASH
        jp c,set_msg
        call cursor_cell
        push hl
        ld de,obj_map
        add hl,de
        ld a,(sel_machine)
        inc a
        ld (hl),a
        pop hl
        ld de,cond_map
        add hl,de
        ld (hl),COND_NEW
        ld a,(cur_x)
        call render_column
        ld a,STR_MSG_PLACED
        jp set_msg

; -----------------------------------------------------------------------------
try_sell:
        call room_obj_ptr
        ld a,(hl)
        call obj_item
        jr c,.nothing
        ld (hl),OBJ_NONE
        call price_now                  ; refund half of what it costs today
        ex de,hl
        ld de,refund
        ld bc,4
        ldir
        ld hl,refund
        call half32
        ld hl,money
        ld de,refund
        call add32
        ld a,(cur_x)
        call render_column
        ld a,STR_MSG_SOLD
        jp set_msg
.nothing:
        ld a,STR_MSG_NOTHING
        jp set_msg

; -----------------------------------------------------------------------------
; try_repair -- pay price/200 per 1% of wear, condition back to 100
; -----------------------------------------------------------------------------
try_repair:
        call cursor_cell
        push hl
        ld de,obj_map
        add hl,de
        ld a,(hl)
        pop hl
        call obj_item
        jr c,.nothing
        push hl
        call repair_unit                ; DE = cost per 1%
        pop hl
        ld bc,cond_map
        add hl,bc
        ld a,COND_NEW
        sub (hl)                        ; wear in %
        jr z,.fine
        push hl
        ex de,hl
        call mul16x8
        ld iy,msg_val
        call store24
        ld hl,money
        ld de,msg_val
        call sub32
        pop hl
        ld a,STR_MSG_NOCASH
        jp c,set_msg
        ld a,(hl)                       ; was it dead? the sign has to go
        ld (hl),COND_NEW
        or a
        jr nz,.paid
        ld a,(cur_x)
        call render_column
.paid:  ld hl,m_repairs
        ld de,msg_val
        call add32
        ld a,STR_MSG_REPAIRED
        jp set_msg_val
.fine:  ld a,STR_MSG_NOREPAIR
        jp set_msg
.nothing:
        ld a,STR_MSG_NOTHING
        jp set_msg

; -----------------------------------------------------------------------------
; try_dig -- U: the secret basement behind a curtain in the back corner
; -----------------------------------------------------------------------------
try_dig:
        ld a,(basement)
        or a
        ld a,STR_MSG_HAVEBSMT
        jp nz,set_msg
        ld a,(rooms_open)               ; the stairs go in room 4
        and %1000
        ld a,STR_MSG_NEEDROOM4
        jp z,set_msg
        ld hl,money
        ld de,dig_cost_32
        call sub32
        ld a,STR_MSG_NOCASH
        jp c,set_msg
        call dig_basement
        jr nc,.dug
        ld hl,money                     ; corner not empty: money back
        ld de,dig_cost_32
        call add32
        ld a,STR_MSG_NODIG
        jp set_msg
.dug:   call render_all
        ld a,STR_MSG_DUG
        jp set_msg
; -----------------------------------------------------------------------------
; try_expand -- X with the cursor on a neighbour's room: knock the wall down
; and rent it (ROOM_COST at today's prices, RENT_ROOM more a month)
; -----------------------------------------------------------------------------
try_expand:
        ld a,(view)
        or a
        ld a,STR_MSG_NOEXPAND
        jp nz,set_msg
        ld a,(cur_x)
        ld d,a
        ld a,(cur_y)
        ld e,a
        call room_of
        ld (xp_room),a
        cp #FF
        ld a,STR_MSG_NOEXPAND
        jp z,set_msg
        ld a,(xp_room)
        call room_bit
        ld hl,rooms_open
        and (hl)
        ld a,STR_MSG_NOEXPAND           ; already ours
        jp nz,set_msg
        ld hl,ROOM_COST/10
        call infl_mul
        ld iy,msg_val
        call store24
        ld hl,money
        ld de,msg_val
        call sub32
        ld a,STR_MSG_NOCASH
        jp c,set_msg
        ld a,(xp_room)
        call knock_room
        jr nc,.done
        ld hl,money                     ; not next to an open room: money back
        ld de,msg_val
        call add32
        ld a,STR_MSG_NOTNEXT
        jp set_msg
.done:  call render_all
        ld a,STR_MSG_EXPANDED
        jp set_msg_val

dig_cost_32:
        dw DIG_COST & #FFFF, DIG_COST >> 16

; -----------------------------------------------------------------------------
; staff: E electrician, G guard (needs the basement), T lookout
; -----------------------------------------------------------------------------
toggle_elec:
        ld hl,elec_hired
        ld a,(hl)
        xor 1
        ld (hl),a
        ld a,STR_MSG_HIRE_E
        jp nz,set_msg
        ld a,STR_MSG_FIRE_E
        jp set_msg

toggle_guard:                           ; at the door; at the stairs once dug
        ld hl,guard_hired
        ld a,(hl)
        xor 1
        ld (hl),a
        ld b,STR_MSG_HIRE_G
        jr nz,.h
        ld b,STR_MSG_FIRE_G
.h:     ld a,(basement)
        or a
        jr z,.m
        ld a,(guard_hired)
        or a
        ld a,OBJ_GUARD
        jr nz,.g
        ld a,OBJ_STAFF
.g:     ld (obj_map+GUARD_POST),a
        push bc
        call ground_redraw
        pop bc
.m:     ld a,b
        jp set_msg

; toggle_cashier -- C: a second cashier behind the counter
toggle_cashier:
        ld hl,cashier2
        ld a,(hl)
        xor 1
        ld (hl),a
        ld a,OBJ_CASHIER
        ld b,STR_MSG_HIRE_C
        jr nz,.c
        ld a,OBJ_STAFF
        ld b,STR_MSG_FIRE_C
.c:     ld (obj_map+CASHIER2_POST),a
        push bc
        call ground_redraw
        pop bc
        ld a,b
        jp set_msg

toggle_lookout:
        ld hl,lookout_hired
        ld a,(hl)
        xor 1
        ld (hl),a
        ld a,OBJ_LOOKOUT
        ld b,STR_MSG_HIRE_T
        jr nz,.t
        xor a
        ld b,STR_MSG_FIRE_T
.t:     ld (obj_map+LOOKOUT_POST),a
        push bc
        call ground_redraw
        pop bc
        ld a,b
        jp set_msg

; ground_redraw -- staff changed on the ground floor: redraw if in view
ground_redraw:
        ld a,(view)
        or a
        ret nz
        jp render_all

; -----------------------------------------------------------------------------
; order_stock -- A = WANT_FRAPPE / WANT_BOUGATSA: STOCK_ORDER more for the
; kantina (there has to be one)
; -----------------------------------------------------------------------------
order_stock:
        ld (order_what),a
        ld hl,obj_map
        ld b,WORLD
.k:     ld a,(hl)
        cp ITEM_KANTINA+1
        jr z,.have
        inc hl
        djnz .k
        ld a,STR_MSG_NOKANTINA
        jp set_msg
.have:  ld a,(order_what)
        call stock_ptr
        ld a,(hl)
        cp STOCK_MAX-STOCK_ORDER+1
        ld a,STR_MSG_STOCKFULL
        jp nc,set_msg
        push hl
        ld a,(order_what)               ; cost = units * CROWD * wholesale
        dec a
        add a,a
        ld e,a
        ld d,0
        ld hl,stock_cost
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call infl_mul
        ld iy,msg_val
        call store24
        ld hl,money
        ld de,msg_val
        call sub32
        pop hl
        ld a,STR_MSG_NOCASH
        jp c,set_msg
        ld a,(hl)
        add a,STOCK_ORDER
        ld (hl),a
        push af
        ld hl,m_supplies
        ld de,msg_val
        call add32
        pop af
        ld b,a
        ld a,(order_what)
        ld hl,stock_msg-1
        add a,l
        ld l,a
        jr nc,.m
        inc h
.m:     ld a,(hl)
        jp set_msg_num

; open_orders -- F / K / J while the shop is open (B is in the main loop)
open_orders:
        ld a,(act3_edge)
        and ACT3_FRAPPE
        ld a,WANT_FRAPPE
        call nz,order_stock
        ld a,(act4_edge)
        and ACT4_TOAST
        ld a,WANT_TOAST
        call nz,order_stock
        ld a,(act4_edge)
        and ACT4_JUICE
        ld a,WANT_JUICE
        ret z
        jp order_stock

stock_cost:
        dw STOCK_COST_F, STOCK_COST_B, STOCK_COST_T, STOCK_COST_J
stock_msg:
        db STR_MSG_FRAPPE, STR_MSG_BOUGATSA, STR_MSG_TOAST, STR_MSG_JUICE

; =============================================================================
; HUD
;   row 0  shop / BASEMENT, CLOSED / OPEN - DAY n, month year
;   row 1  cash, token price
;   row 2  prep: item to buy + price      open: visitors, income so far
;   row 3  last message (+ amount)
;   row 4  prep: help pages               open: keys + heat (or raid keys)
; =============================================================================
hud_draw:
        call hud_clear

        ld a,1                          ; row 0
        call set_pen
        ld a,(view)
        or a
        ld a,STR_TITLE
        jr z,.t
        ld a,STR_BASEMENT
.t:     ld de,#0000
        call print_id
        ld a,(phase)
        cp PH_OPEN
        jr z,.r0open
        ld a,STR_CLOSED
        ld de,10*256+0
        call print_id
        jr .r0date
.r0open:
        ld a,STR_OPEN_DAY
        ld de,10*256+0
        call print_id
        ld a,(day)
        call fmt_byte
        ld de,27*256+0
        call print_right
        ld a,(fast)
        or a
        jr z,.r0date
        ld a,STR_FAST
        ld de,28*256+0
        call print_id
.r0date:
        ld a,2
        call set_pen
        ld a,(month)
        add a,STR_MONTH1
        ld de,31*256+0
        call print_id
        ld hl,year
        ld de,numbuf
        xor a
        call fmt_u32
        ld hl,numbuf
        ld de,40*256+0
        call print_right

        ld a,3                          ; row 1
        call set_pen
        ld a,STR_CASH
        ld de,0*256+1
        call print_id
        ld a,STR_TOKEN
        ld de,26*256+1
        call print_id
        ld a,2
        call set_pen
        ld hl,money
        call fmt_money
        ld de,8*256+1
        call print_text
        ld a,(token_price)
        ld (token_price_32),a
        ld hl,token_price_32
        call fmt_money
        ld de,40*256+1
        call print_right

        ld a,(phase)                    ; row 2
        cp PH_OPEN
        jr z,.r2open
        ld a,3
        call set_pen
        ld a,STR_BUY
        ld de,0*256+2
        call print_id
        ld a,(sel_machine)              ; the price first: the name gets
        call price_now                  ; what room is left of the row
        ex de,hl
        call fmt_money
        ld b,0
.pl:    ld a,(hl)
        or a
        jr z,.pld
        inc hl
        inc b
        jr .pl
.pld:   ld a,40-8-1
        sub b
        push af
        ld a,2
        call set_pen
        ld a,(sel_machine)
        add a,STR_GAME0
        call get_str
        pop af
        ld e,a
        ld d,0
        add hl,de
        ld (hl),0
        ld hl,strbuf
        ld de,8*256+2
        call print_text
        ld a,1
        call set_pen
        ld hl,numbuf
        ld de,40*256+2
        call print_right
        jr .r3
.r2open:
        ld a,3
        call set_pen
        ld a,STR_VISITORS
        ld de,0*256+2
        call print_id
        ld a,STR_TAKINGS
        ld de,16*256+2
        call print_id
        ld a,2
        call set_pen
        ld hl,m_visitors
        ld de,numbuf
        ld a,'.'
        call fmt_u32
        ld hl,numbuf
        ld de,15*256+2
        call print_right
        ld hl,m_takings                 ; tokens + kantina + froutakia so far
        ld de,m_income
        ld bc,4
        ldir
        ld hl,m_income
        ld de,m_kantina
        call add32
        ld hl,m_income
        ld de,m_gambling
        call add32
        ld hl,m_income
        call fmt_money
        ld de,40*256+2
        call print_right

.r3:    ld a,(msg_id)                   ; row 3
        cp NO_MSG
        jr z,.r4
        push af
        ld a,1
        call set_pen
        pop af
        ld de,0*256+3
        call print_id
        ld a,(msg_has_val)
        or a
        jr z,.r4
        ld hl,msg_val
        cp 2
        jr z,.plain
        call fmt_money
        jr .val
.plain: ld de,numbuf
        xor a
        call fmt_u32
        ld hl,numbuf
.val:   ld de,40*256+3
        call print_right

.r4:    ld a,3                          ; row 4
        call set_pen
        ld a,(phase)
        cp PH_OPEN
        jr z,.r4open
        ld a,(help_page)
        add a,STR_HELP1
        ld de,0*256+4
        jp print_id
.r4open:
        ld a,(alarm)
        or a
        jr z,.calm
        ld a,1
        call set_pen
        ld a,STR_HELP_ALERT
        ld de,0*256+4
        jp print_id
.calm:  ld a,(basement)                 ; with the heat gauge: a shorter line
        or a
        ld a,STR_HELP_OPEN
        jr z,.hl
        ld a,STR_HELP_HEAT
.hl:    ld de,0*256+4
        call print_id
        ld a,(basement)
        or a
        ret z
        ld a,STR_HEAT                   ; heat gauge: 8 blocks
        ld de,26*256+4
        call print_id
        ld a,(heat)
        rlca
        rlca
        rlca
        and 7
        inc a                           ; 1..8 lit
        ld b,a
        ld hl,numbuf
        ld c,8
.g:     ld a,'#'
        dec b
        jp p,.lit
        ld a,'.'
.lit:   ld (hl),a
        inc hl
        dec c
        jr nz,.g
        ld (hl),0
        ld a,1
        call set_pen
        ld hl,numbuf
        ld de,40*256+4
        jp print_right

; -----------------------------------------------------------------------------
; fmt_money     -- HL = 32-bit amount -> HL = "750.000 GRD" (numbuf)
; fmt_money_neg -- same with a leading minus
; -----------------------------------------------------------------------------
fmt_money_neg:
        ld de,numbuf
        ld a,'-'
        ld (de),a
        inc de
        jr fmt_money_de
fmt_money:
        ld de,numbuf
fmt_money_de:
        ld a,(euro)
        or a
        jr nz,.eur
        ld a,'.'
        call fmt_u32
        ld a,STR_CURRENCY
.cur:   push af
        ld a,' '
        ld (de),a
        inc de
        pop af
        push de
        call get_str
        pop de
.cp:    ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,.cp
        ld hl,numbuf
        ret

.eur:   push de                         ; 2002: euros and cents
        call to_cents
        ld hl,conv
        ld c,100
        call div32_8
        ld (conv_r),a
        pop de
        ld hl,conv
        ld a,'.'
        call fmt_u32
        ld a,','
        ld (de),a
        inc de
        ld a,(conv_r)
        ld b,'0'-1
.t:     inc b
        sub 10
        jr nc,.t
        add a,'0'+10
        ex de,hl
        ld (hl),b
        inc hl
        ld (hl),a
        inc hl
        ex de,hl
        ld a,STR_EURO
        jr .cur

; -----------------------------------------------------------------------------
; to_cents -- (HL) = drachmas -> conv = euro cents, rounded.
; 1 EUR = 340.75 GRD = 1363/4, and 1363 = 29 * 47: two 8-bit divisions give
; the whole euros' worth (q) and the remainder r, then
; cents = 400 q + round(400 r / 1363).
; -----------------------------------------------------------------------------
to_cents:
        ld de,conv
        ld bc,4
        ldir
        ld hl,conv
        ld c,29
        call div32_8
        ld (conv_r),a                   ; r1
        ld c,47
        call div32_8                    ; conv = q, A = r2
        ld l,a
        ld h,0
        ld a,29
        call mul16x8                    ; HL = 29 r2
        ld a,(conv_r)
        ld e,a
        ld d,0
        add hl,de                       ; HL = r = 29 r2 + r1 (< 1363)
        push hl
        ld hl,conv
        ld a,20
        call mul32_8
        ld a,20
        call mul32_8                    ; conv = 400 q
        pop hl
        ld a,200
        call mul16x8                    ; E:HL = 200 r
        add hl,hl
        rl e                            ; 400 r
        ld bc,1363/2                    ; rounding
        add hl,bc
        jr nc,.r
        inc e
.r:     ld (conv_t),hl
        ld a,e
        ld (conv_t+2),a
        xor a
        ld (conv_t+3),a
        ld hl,conv_t
        ld c,29
        call div32_8
        ld c,47
        call div32_8                    ; conv_t = round(400 r / 1363)
        ld hl,conv
        ld de,conv_t
        jp add32

; fmt_byte -- A -> HL = decimal text (numbuf)
fmt_byte:
        ld l,a
        ld h,0
        ld (fmt_val),hl
        ld hl,0
        ld (fmt_val+2),hl
        ld hl,fmt_val
        ld de,numbuf
        xor a
        call fmt_u32
        ld hl,numbuf
        ret
