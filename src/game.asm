; =============================================================================
; game.asm -- main loop, prep phase (shop closed), frame drawing, HUD
; =============================================================================

START_CASH      equ 750000              ; drachmas, January 1982
START_YEAR      equ 1982
START_PRICE     equ 20                  ; drachmas per token (marka)
PRICE_MIN       equ 10
PRICE_MAX       equ 50
PRICE_STEP      equ 5
COND_NEW        equ 100

DIG_COST        equ 350000              ; the secret basement
STOCK_ORDER     equ 10                  ; units per F / B press (x CROWD portions)
STOCK_MAX       equ 99
FRAPPE_COST     equ 20                  ; wholesale, per portion
BOUGATSA_COST   equ 30
HELP_PAGES      equ 4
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
        call room_init
        ld hl,START_CASH & #FFFF
        ld (money),hl
        ld hl,START_CASH >> 16
        ld (money+2),hl
        ld hl,START_YEAR
        ld (year),hl
        ld a,START_PRICE
        ld (token_price),a
        ld a,HUD_ROW
        ld (text_top),a
        ld a,HELP_TICKS
        ld (help_timer),a
        ld a,4
        ld (cur_x),a
        ld a,5
        ld (cur_y),a
        call cust_reset
        ld a,STR_MSG_WELCOME
        call set_msg
        call render_all

.loop:  ld hl,loop_count
        inc (hl)
        call input_update
        ld a,(act_edge)                 ; L works in every phase
        and ACT_LANG
        jr z,.nolang
        ld a,(language)
        xor 1
        ld (language),a
        call hud_changed
.nolang:
        ld a,(act3_edge)                ; V: the other floor, in every phase
        and ACT3_VIEW
        call nz,toggle_view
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
        ld a,(act3_edge)
        and ACT3_B
        call nz,raid_bribe
        call sim_run
        call draw_frame
        ld a,(go_report)
        or a
        jr z,.flip
        call show_report
        jr .loop
.flip:  ld a,(full_hud_off)             ; leaving the report page: the split
        or a                            ; comes back with this flip
        jr z,.f
        xor a
        ld (full_hud),a
        ld (full_hud_off),a
.f:     call scr_flip
        jr .loop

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
        xor a
        ld (msg_has_val),a
hud_changed:
        ld a,3
        ld (hud_dirty),a
        ret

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

; next_item -- select the next item for the floor in view
next_item:
        ld a,(sel_machine)
.n:     inc a
        cp ITEM_COUNT
        jr c,.c
        xor a
.c:     ld c,a
        ld hl,item_floor
        call item_byte
        ld hl,view
        cp (hl)
        ld a,c
        jr nz,.n
        ld (sel_machine),a
        ret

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
        call hud_changed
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
.nrep:  ld hl,token_price
        bit 6,c                         ; , : cheaper tokens
        jr z,.nlow
        ld a,(hl)
        cp PRICE_MIN+1
        jr c,.nlow
        sub PRICE_STEP
        ld (hl),a
        push bc
        call hud_changed
        pop bc
        ld hl,token_price
.nlow:  bit 7,c                         ; . : dearer tokens
        jr z,.nhigh
        ld a,(hl)
        cp PRICE_MAX
        jr nc,.nhigh
        add a,PRICE_STEP
        ld (hl),a
        push bc
        call hud_changed
        pop bc
.nhigh: bit 4,c                         ; S: open the shop
        jp nz,sim_open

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

; cursor_cell -- D,E = cursor cell (world row), HL = its index
cursor_cell:
        ld a,(cur_x)
        ld d,a
        ld a,(cur_y)
        ld e,a
        call view_row
        jp map_index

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
        call price_ptr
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
        call price_ptr                  ; refund half the price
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
        add a,a
        ld e,a
        ld d,0
        push hl
        ld hl,item_repair
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; DE = cost per 1%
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

toggle_guard:
        ld a,(basement)
        or a
        ld a,STR_MSG_NOBSMT
        jp z,set_msg
        ld hl,guard_hired
        ld a,(hl)
        xor 1
        ld (hl),a
        ld a,OBJ_GUARD
        ld b,STR_MSG_HIRE_G
        jr nz,.g
        ld a,OBJ_STAFF
        ld b,STR_MSG_FIRE_G
.g:     ld (obj_map+GUARD_POST),a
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
        cp WANT_FRAPPE
        ld hl,STOCK_ORDER*CROWD*FRAPPE_COST
        jr z,.c
        ld hl,STOCK_ORDER*CROWD*BOUGATSA_COST
.c:     ld (msg_val),hl
        ld hl,0
        ld (msg_val+2),hl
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
        cp WANT_FRAPPE
        ld a,STR_MSG_FRAPPE
        jp z,set_msg_num
        ld a,STR_MSG_BOUGATSA
        jp set_msg_num

; =============================================================================
; frame drawing
; =============================================================================

; -----------------------------------------------------------------------------
; erase_base -- HL = &erase_cnt[back buffer], DE = its rectangle table
; -----------------------------------------------------------------------------
erase_base:
        ld a,(cur_bit)
        dec a
        ld e,a
        ld d,0
        ld hl,erase_cnt
        add hl,de
        or a
        ld de,erase_tab
        ret z
        ld de,erase_tab+ERASE_MAX*3
        ret

; -----------------------------------------------------------------------------
; erase_add -- remember HL = screen offset, C = width (16 lines) for erasing
; from this buffer next time. Preserves HL, BC.
; -----------------------------------------------------------------------------
erase_add:
        push hl
        push bc
        push hl
        call erase_base
        ld a,(hl)
        cp ERASE_MAX
        jr nc,.full
        inc (hl)
        ld l,a
        ld h,0
        ld b,h
        ld c,l
        add hl,hl
        add hl,bc                       ; * 3
        add hl,de
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        pop bc
        ld (hl),c
        pop hl
        ret
.full:  pop de
        pop bc
        pop hl
        ret

; -----------------------------------------------------------------------------
; erase_run -- restore every rectangle drawn into this buffer last time
; (RAM_BG paged in)
; -----------------------------------------------------------------------------
erase_run:
        call erase_base
        ld b,(hl)
        ld (hl),0
        ld a,b
        or a
        ret z
        ex de,hl
.l:     push bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        push hl
        ex de,hl
        ld b,TILE_H
        call restore_rect
        pop hl
        pop bc
        djnz .l
        ret

; -----------------------------------------------------------------------------
; draw_frame -- bring the back buffer up to date
; -----------------------------------------------------------------------------
draw_frame:
        call buf_bit
        ld (cur_bit),a

        RAMCFG RAM_BG
        call erase_run                  ; 1. cursor / walkers from last time

        ld hl,col_dirty                 ; 2. columns whose static layer changed
        ld d,0
.col:   ld a,(cur_bit)
        and (hl)
        jr z,.clean
        ld a,(cur_bit)
        cpl
        and (hl)
        ld (hl),a
        push hl
        push de
        ld a,d
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld b,PLAY_LINES
        ld c,TILE_BYTES_W
        call restore_rect
        pop de
        pop hl
.clean: inc hl
        inc d
        ld a,d
        cp ROOM_W
        jr nz,.col

        RAMCFG RAM_SPRITES              ; 3. moving things
        ld a,(phase)
        cp PH_OPEN
        jr z,.cust
        call draw_cursor
        jr .moved
.cust:  call draw_customers
.moved: RAMCFG RAM_MAIN

        ; 4. HUD: draw it into the first buffer that needs it, then copy
        ;    that into the other buffer on the next frame
        ld hl,hud_dirty
        ld a,(cur_bit)
        and (hl)
        ret z
        ld a,(cur_bit)
        cpl
        and (hl)
        ld (hl),a
        jp nz,hud_draw                  ; other buffer still stale: draw here
        jp hud_copy                     ; other buffer is up to date: copy it

; -----------------------------------------------------------------------------
; draw_cursor -- green on a free floor cell, red otherwise (RAM_SPRITES in)
; -----------------------------------------------------------------------------
draw_cursor:
        call cursor_cell
        push de
        call cell_free
        ld hl,GFX_CURSOR
        jr z,.ok
        ld hl,GFX_CURSOR+GFX_CURSOR_SIZE
.ok:    pop de
        push hl
        call cell_offset
        ld c,GFX_CURSOR_W
        call erase_add
        ld a,(back_hi)
        or h
        ld h,a
        pop de
        ld b,GFX_CURSOR_H
        ld c,GFX_CURSOR_W
        jp blit_masked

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
        ld a,2
        call set_pen
        ld a,(sel_machine)
        add a,STR_GAME0
        ld de,8*256+2
        call print_id
        ld a,1
        call set_pen
        ld a,(sel_machine)
        call price_ptr
        ex de,hl
        call fmt_money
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
.calm:  ld a,STR_HELP_OPEN
        ld de,0*256+4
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
        ld a,'.'
        call fmt_u32
        ld a,' '
        ld (de),a
        inc de
        push de
        ld a,STR_CURRENCY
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
