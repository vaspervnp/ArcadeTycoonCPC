; =============================================================================
; menu.asm -- RETURN / ENTER in the shop: what you can do right now, as a
; menu (high RAM)
;
; The menu lists only what makes sense at the moment: the phase (prep or
; open), the police (hide / fakelaki), the cursor (sell and repair only over
; a machine), the staff (hire or fire), the kantina (orders), the basement,
; the rooms. Up / down choose, RETURN / ENTER (or SPACE, fire) do it, ESC
; goes back. Choosing an entry presses its key: menu_screen returns it and
; the main loop carries on as if that key had just been pressed.
;
; The labels are the rows of one string, STR_MENU_PAGE: row 0 the title,
; rows M_BUY..M_HELP the entries (label and key), row M_FOOT the keys.
;
; BUY opens a second list (menu_kind 1): everything that can go on the floor
; in view, with today's price. The one chosen becomes the item to buy and
; goes in at the cursor (as SPACE); ESC goes back to the first list.
; =============================================================================

M_BUY           equ 1
M_SELL          equ 2
M_REPAIR        equ 3
M_NEXT          equ 4
M_PRICE_UP      equ 5
M_PRICE_DN      equ 6
M_OPEN          equ 7
M_FAST          equ 8               ; +1: back to normal speed
M_VIEW          equ 10
M_DIG           equ 11
M_EXPAND        equ 12
M_DECOR         equ 13
M_ELEC          equ 14              ; hire; +1 fire
M_GUARD         equ 16
M_LOOKOUT       equ 18
M_CASHIER       equ 20
M_FRAPPE        equ 22
M_BOUGATSA      equ 23
M_TOAST         equ 24
M_JUICE         equ 25
M_HIDE          equ 26
M_BRIBE         equ 27
M_SAVE          equ 28
M_RADIO         equ 29
M_LANG          equ 30
M_HELP          equ 31
M_FOOT          equ 32
M_BUY_TITLE     equ 33              ; the title of the list of things to buy

KEY_SPACE       equ 0*8+4           ; what buying from the list presses

MENU_MAX        equ ITEM_COUNT      ; entries at most (menu_list)
MENU_VIS        equ 18              ; entries on screen at once
MENU_ROW1        equ 3               ; screen row of the first
MENU_LEN        equ 34              ; characters in a row (label + key)

; the key each entry presses: act byte * 8 + bit number
menu_key:
        db 0                            ; (the title)
        db 0*8+4, 0*8+5, 1*8+5, 0*8+6   ; buy SPACE, sell DEL, repair R, next TAB
        db 1*8+7, 1*8+6, 1*8+4          ; price . ,  open S
        db 0*8+4, 0*8+4                 ; fast / normal: SPACE
        db 2*8+0, 2*8+1, 3*8+2, 3*8+5   ; floor V, dig U, wall X, decor D
        db 2*8+2, 2*8+2, 2*8+3, 2*8+3   ; electrician E, guard G
        db 2*8+4, 2*8+4, 3*8+6, 3*8+6   ; lookout T, second cashier C
        db 2*8+5, 2*8+6, 3*8+3, 3*8+4   ; frappe F, bougatsa B, toast K, juice J
        db 2*8+7, 2*8+6                 ; hide H, fakelaki B
        db 3*8+0, 3*8+1, 0*8+7, 3*8+7   ; save W, radio M, language L, help f1

; -----------------------------------------------------------------------------
; menu_screen -- the menu until ESC or a choice. Carry set and A = the key
; (act byte * 8 + bit) if something was chosen. Either way the key edges are
; cleared; the caller redraws the shop.
; -----------------------------------------------------------------------------
menu_screen:
        xor a
        ld (menu_kind),a
        call menu_build
        ld a,1
        ld (in_menu),a
        xor a
.sel:   ld (menu_sel),a                 ; A = the entry chosen at first
        xor a
        ld (menu_top),a
        call menu_scroll
.page:  call draw_menu                  ; the whole page, into both buffers
        ld a,1
        ld (full_hud),a
        call scr_flip
        call draw_menu
        ld a,(menu_sel)                 ; both drawn with this choice
        ld (mb_sel),a
        ld (mb_sel+1),a
        ld a,(menu_top)
        ld (mb_top),a
        ld (mb_top+1),a
.w:     call wait_frame
        call menu_sync                  ; a move: what changed, buffer by buffer
        call input_update
        ld a,(act4_edge)                ; M, L work here too
        and ACT4_MUSIC
        call nz,music_toggle
        ld a,(act_edge)
        and ACT_LANG
        jr z,.nl
        ld a,(language)
        xor 1
        ld (language),a
        jr .page
.nl:    ld a,(act5_edge)
        and ACT5_ESC
        jp nz,.esc
        ld a,(act5_edge)
        and ACT5_MENU
        jr nz,.pick
        ld a,(act_edge)
        and ACT_PLACE
        jr nz,.pick
        ld a,(act_edge)
        ld c,a
        ld hl,menu_sel
        bit 0,c                         ; ACT_UP
        jr z,.nu
        ld a,(hl)
        or a
        jr z,.nu
        dec (hl)
        call menu_scroll
.nu:    bit 1,c                         ; ACT_DOWN
        jr z,.nd
        ld a,(menu_n)
        dec a
        cp (hl)
        jr z,.nd
        inc (hl)
        call menu_scroll
.nd:    bit 2,c                         ; ACT_LEFT: a page up
        jr z,.nl2
        ld a,(hl)
        sub MENU_VIS-1
        jr nc,.pu
        xor a
.pu:    ld (hl),a
        call menu_scroll
.nl2:   bit 3,c                         ; ACT_RIGHT: a page down
        jp z,.w
        ld a,(menu_n)
        dec a
        ld b,a
        ld a,(hl)
        add a,MENU_VIS-1
        cp b
        jr c,.pd
        ld a,b
.pd:    ld (hl),a
        call menu_scroll
        jp .w

.pick:  ld a,(menu_sel)                 ; the entry
        ld e,a
        ld d,0
        ld hl,menu_list
        add hl,de
        ld e,(hl)
        ld a,(menu_kind)
        or a
        jr nz,.item
        ld a,e
        cp M_BUY
        jr nz,.key
        ld a,1                          ; BUY: the list of what to buy
        ld (menu_kind),a
        call buy_build
        jp .sel
.item:  ld a,e                          ; a thing to buy: it, at the cursor
        ld (sel_machine),a
        call menu_out
        ld a,KEY_SPACE
        scf
        ret
.key:   ld hl,menu_key                  ; -> its key
        add hl,de
        ld a,(hl)
        push af
        call menu_out
        pop af
        scf
        ret
.esc:   ld a,(menu_kind)                ; from the list of things to buy:
        or a                            ; back to the first list, on BUY
        jr z,.quit
        xor a
        ld (menu_kind),a
        call menu_build
        xor a
        jp .sel
.quit:  call menu_out
        or a
        ret

menu_out:
        xor a
        ld (in_menu),a
        ld hl,act_edge                  ; the key that closed the menu must
        ld b,ACT_BYTES                  ; not do anything else
.c:     ld (hl),0
        inc hl
        djnz .c
        ret

; menu_sync -- bring the back buffer up to the choice and the scroll, then
; show it: the two rows that changed, or every row after a scroll
menu_sync:
        ld a,(menu_bb)
        ld e,a
        ld d,0
        ld hl,mb_top
        add hl,de
        ld a,(menu_top)
        cp (hl)
        jr z,.same
        ld (hl),a
        ld hl,mb_sel
        add hl,de
        ld a,(menu_sel)
        ld (hl),a
        call menu_rows
        jr .flip
.same:  ld hl,mb_sel
        add hl,de
        ld a,(menu_sel)
        cp (hl)
        ret z
        ld b,(hl)
        ld (hl),a
        push af
        ld a,b
        call menu_one                   ; the one it was
        pop af
        call menu_one                   ; the one it is
.flip:  call scr_flip
        ld hl,menu_bb
        ld a,(hl)
        xor 1
        ld (hl),a
        ret

; menu_scroll -- keep the chosen entry on screen, a page at a time: off the
; bottom it becomes the top one, off the top the bottom one (a scroll redraws
; every row; a move within the page only two)
menu_scroll:
        ld a,(menu_top)
        ld b,a
        ld a,(menu_sel)
        cp b
        jr nc,.lo
        sub MENU_VIS-1                  ; above: at the bottom
        jr nc,.set
        xor a
.set:   ld (menu_top),a
        ret
.lo:    sub b
        cp MENU_VIS
        ret c                           ; on screen
        ld a,(menu_n)                   ; below: at the top, but no empty
        sub MENU_VIS                    ; rows at the end
        ld b,a
        ld a,(menu_sel)
        cp b
        jr c,.set
        ld a,b
        jr .set

; menu_press -- A = act byte * 8 + bit: as if that key had just been pressed
menu_press:
        ld c,a
        and 7
        ld b,a
        inc b
        ld a,%10000000
.b:     rlca
        djnz .b
        push af
        ld a,c
        rrca
        rrca
        rrca
        and 7
        ld e,a
        ld d,0
        ld hl,act_edge
        add hl,de
        pop af
        ld (hl),a
        ret

; -----------------------------------------------------------------------------
; menu_build -- what can be done right now -> menu_list / menu_n
; -----------------------------------------------------------------------------
menu_build:
        xor a
        ld (menu_n),a
        ld a,(phase)
        cp PH_OPEN
        jp z,.open
        ld a,M_BUY                      ; prep
        call madd
        call room_obj_ptr               ; a machine under the cursor?
        ld a,(hl)
        call obj_item
        jr c,.nomach
        ld a,M_SELL
        call madd
        call cursor_cell
        ld de,cond_map
        add hl,de
        ld a,(hl)
        cp COND_NEW
        jr nc,.nomach
        ld a,M_REPAIR
        call madd
.nomach:
        ld a,M_NEXT
        call madd
        ld a,M_PRICE_UP
        call madd
        ld a,M_PRICE_DN
        call madd
        ld a,M_OPEN
        call madd
        call .view
        ld a,(basement)                 ; the basement: from room 4
        or a
        jr nz,.nodig
        ld a,(rooms_open)
        and %1000
        jr z,.nodig
        ld a,M_DIG
        call madd
.nodig: ld a,(view)                     ; the cursor in a room still to open
        or a
        jr nz,.noexp
        ld a,(cur_x)
        ld d,a
        ld a,(cur_y)
        ld e,a
        call room_of
        cp #FF
        jr z,.noexp
        call room_bit
        ld hl,rooms_open
        and (hl)
        jr nz,.noexp
        ld a,M_EXPAND
        call madd
.noexp: ld a,M_DECOR
        call madd
        ld a,(elec_hired)
        ld b,M_ELEC
        call madd2
        ld a,(guard_hired)
        ld b,M_GUARD
        call madd2
        ld a,(lookout_hired)
        ld b,M_LOOKOUT
        call madd2
        ld a,(cashier2)
        ld b,M_CASHIER
        call madd2
        call .orders
        ld a,M_SAVE
        call madd
        jr .all

.open:  ld a,(alarm)                    ; the police: these first
        or a
        jr z,.calm
        ld a,M_HIDE
        call madd
        ld a,M_BRIBE
        call madd
        jr .v
.calm:  ld a,(fast)
        ld b,M_FAST
        call madd2
.v:     call .view
        call .orders
.all:   ld a,M_RADIO
        call madd
        ld a,M_LANG
        call madd
        ld a,M_HELP
        jp madd

.view:  ld a,(basement)
        or a
        ret z
        ld a,M_VIEW
        jp madd

.orders:
        ld hl,obj_map                   ; only with a kantina
        ld b,WORLD
.k:     ld a,(hl)
        cp ITEM_KANTINA+1
        jr z,.have
        inc hl
        djnz .k
        ret
.have:  ld a,M_FRAPPE
        call madd
        ld a,(phase)                    ; (B is the fakelaki while the
        or a                            ; police are coming)
        jr z,.b
        ld a,(alarm)
        or a
        jr nz,.nb
.b:     ld a,M_BOUGATSA
        call madd
.nb:    ld a,M_TOAST
        call madd
        ld a,M_JUICE
        jp madd

; -----------------------------------------------------------------------------
; buy_build -- what can go on the floor in view and is out yet -> menu_list
; (item ids), in catalogue order. A = the entry of the item selected now
; -----------------------------------------------------------------------------
buy_build:
        xor a
        ld (menu_n),a
        ld (bb_sel),a
        ld c,a                          ; C = item
.n:     ld a,c
        ld hl,item_floor
        call item_byte
        ld hl,view
        cp (hl)
        jr nz,.skip
        ld a,c
        call item_age
        jr c,.skip
        ld a,(sel_machine)              ; the selected one: start on it
        cp c
        jr nz,.add
        ld a,(menu_n)
        ld (bb_sel),a
.add:   ld a,c
        call madd
.skip:  inc c
        ld a,c
        cp ITEM_COUNT
        jr nz,.n
        ld a,(bb_sel)
        ret

; item_label -- A = item -> strbuf: its name, then its price at the right,
; MENU_LEN characters in all
item_label:
        push af
        call price_now
        ex de,hl
        call fmt_money
        ld hl,numbuf                    ; B = length of the price
        ld b,0
.pl:    ld a,(hl)
        or a
        jr z,.pd
        inc hl
        inc b
        jr .pl
.pd:    pop af
        push bc
        add a,STR_GAME0
        call get_str
        pop bc
        ld a,MENU_LEN-1                 ; the name, cut or padded to the price
        sub b
        ld b,a
        ld hl,strbuf
.nm:    ld a,(hl)
        or a
        jr z,.fill
        inc hl
        djnz .nm
        jr .num
.fill:  ld (hl),' '
        inc hl
        djnz .fill
.num:   ld (hl),' '
        inc hl
        ex de,hl
        ld hl,numbuf
.cp:    ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,.cp
        ret

; madd2 -- A = 0 / not: entry B, or B+1 (hire / fire, fast / normal)
madd2:
        or a
        ld a,b
        jr z,madd
        inc a
; madd -- A = a label row: add it to the menu
madd:
        push hl
        push bc
        ld c,a
        ld a,(menu_n)
        cp MENU_MAX
        jr nc,.full
        ld hl,menu_list
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     ld (hl),c
        ld hl,menu_n
        inc (hl)
.full:  pop bc
        pop hl
        ret

; -----------------------------------------------------------------------------
; draw_menu -- the whole page (full Mode 1) into the back buffer
; menu_rows -- only the entries on screen (no clearing: every row is padded)
; -----------------------------------------------------------------------------
draw_menu:
        xor a
        ld (text_top),a
        call cls_back
        ld a,1                          ; the title
        call set_pen
        ld a,(menu_kind)                ; (what to buy: its own title)
        or a
        ld b,0
        jr z,.t
        ld b,M_BUY_TITLE
.t:     ld a,STR_MENU_PAGE
        ld e,1
        call centre_row
        ld a,3                          ; the keys
        call set_pen
        ld a,STR_MENU_PAGE
        ld b,M_FOOT
        ld e,MENU_ROW1+MENU_VIS+2
        call centre_row
menu_rows:
        ld a,(menu_top)                 ; "..." above / below: more to scroll
        or a
        ld hl,more_off
        jr z,.u
        ld hl,more_on
.u:     ld de,3*256+MENU_ROW1-1
        call more_mark
        ld a,(menu_top)
        add a,MENU_VIS
        ld b,a
        ld a,(menu_n)
        cp b
        ld hl,more_off
        jr c,.d
        jr z,.d
        ld hl,more_on
.d:     ld de,3*256+MENU_ROW1+MENU_VIS
        call more_mark
        ld c,0                          ; screen line
.r:     ld a,(menu_top)
        add a,c
        ld b,a                          ; entry
        ld a,(menu_n)
        cp b
        ret z
        ret c
        push bc
        call menu_entry
        pop bc
        inc c
        ld a,c
        cp MENU_VIS
        jr nz,.r
        ret

; menu_one -- A = entry: redraw it, if it is on screen
menu_one:
        ld b,a
        ld a,(menu_top)
        ld c,a
        ld a,b
        sub c
        ret c
        cp MENU_VIS
        ret nc
        ld c,a
; menu_entry -- B = entry, C = screen line: the mark and the padded label
menu_entry:
        push bc
        ld a,(menu_sel)                 ; the chosen one: yellow, with a mark
        cp b
        ld a,1
        ld hl,mark_on
        jr z,.p
        ld a,2
        ld hl,mark_off
.p:     push hl
        call set_pen
        pop hl
        pop bc
        push bc
        ld a,c
        add a,MENU_ROW1
        ld e,a
        ld d,1
        call print_text
        pop bc
        push bc
        ld e,b                          ; its label, padded to MENU_LEN
        ld d,0
        ld hl,menu_list
        add hl,de
        ld b,(hl)
        ld a,(menu_kind)
        or a
        jr z,.lab
        ld a,b                          ; a thing to buy: name and price
        call item_label
        jr .padded
.lab:   ld a,STR_MENU_PAGE
        call get_row
        ld b,MENU_LEN+1
.len:   ld a,(hl)
        or a
        jr z,.pad
        inc hl
        djnz .len
        jr .padded
.pad:   dec b
        jr z,.end
        ld (hl),' '
        inc hl
        jr .pad
.end:   ld (hl),0
.padded:
        pop bc
        push bc
        ld a,c
        add a,MENU_ROW1
        ld e,a
        ld d,3
        ld hl,strbuf
        call print_text
        pop bc
        ret

; more_mark -- HL = "..." or blanks at D,E in pen 3
more_mark:
        push hl
        push de
        ld a,3
        call set_pen
        pop de
        pop hl
        jp print_text

more_on:        db "...",0
more_off:       db "   ",0
mark_on:        db ">",0
mark_off:       db " ",0
