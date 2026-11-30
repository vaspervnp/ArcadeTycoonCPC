; =============================================================================
; game.asm -- prep phase (store closed): move the cursor, buy / sell cabinets
; =============================================================================

START_CASH      equ 750000              ; drachmas, January 1982
START_YEAR      equ 1982
MACHINE_COUNT   equ GFX_CABINET_COUNT

CUR_MIN_X       equ 1
CUR_MAX_X       equ ROOM_W-2
CUR_MIN_Y       equ 2
CUR_MAX_Y       equ ROOM_H-2

NO_MSG          equ #FF

; starter machine prices (32-bit drachmas), same order as the cabinet sheet
machine_price:
        dw 180000 & #FFFF, 180000 >> 16 ; Uzay Marauders
        dw 220000 & #FFFF, 220000 >> 16 ; Puck-Makis
        dw 200000 & #FFFF, 200000 >> 16 ; Gaidaros Kong
        dw 160000 & #FFFF, 160000 >> 16 ; Galaxias '82

; -----------------------------------------------------------------------------
game_main:
        call room_init
        ld hl,START_CASH & #FFFF
        ld (money),hl
        ld hl,START_CASH >> 16
        ld (money+2),hl
        ld hl,START_YEAR
        ld (year),hl
        ld a,4
        ld (cur_x),a
        ld a,5
        ld (cur_y),a
        ld a,NO_MSG
        ld (cur_drawn),a
        ld (cur_drawn+2),a
        ld a,STR_MSG_WELCOME
        call set_msg
        call render_all

.loop:  ld hl,loop_count
        inc (hl)
        call input_update
        call handle_input
        call draw_frame
        call scr_flip
        jr .loop

; -----------------------------------------------------------------------------
set_msg:
        ld (msg_id),a
hud_changed:
        ld a,3
        ld (hud_dirty),a
        ret

; -----------------------------------------------------------------------------
; handle_input -- act on act_edge / act2_edge
; -----------------------------------------------------------------------------
handle_input:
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
.nr:
        bit 7,c                         ; L: language
        jr z,.nlang
        ld a,(language)
        xor 1
        ld (language),a
        push bc
        call hud_changed
        pop bc
.nlang:
        bit 6,c                         ; TAB / fire 2: next machine
        jr z,.nnext
        ld a,(sel_machine)
        inc a
        cp MACHINE_COUNT
        jr c,.sel
        xor a
.sel:   ld (sel_machine),a
        push bc
        call hud_changed
        pop bc
.nnext:
        ld a,(act2_edge)                ; 1-4: pick a machine directly
        or a
        jr z,.ndig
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
.ndig:
        bit 4,c
        jr z,.nplace
        push bc
        call try_place
        pop bc
.nplace:
        bit 5,c
        ret z
        jp try_sell

; -----------------------------------------------------------------------------
; price_ptr -- A = machine -> DE = its 32-bit price
; -----------------------------------------------------------------------------
price_ptr:
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,machine_price
        add hl,de
        ex de,hl
        ret

; -----------------------------------------------------------------------------
try_place:
        ld a,(cur_x)
        ld d,a
        ld a,(cur_y)
        ld e,a
        call cell_free
        ld a,STR_MSG_BLOCKED
        jp nz,set_msg
        ld a,(sel_machine)
        call price_ptr
        ld hl,money
        call sub32
        ld a,STR_MSG_NOCASH
        jp c,set_msg
        call room_obj_ptr
        ld a,(sel_machine)
        inc a
        ld (hl),a
        ld a,(cur_x)
        call render_column
        ld a,STR_MSG_PLACED
        jp set_msg

; -----------------------------------------------------------------------------
try_sell:
        call room_obj_ptr
        ld a,(hl)
        or a
        jr z,.nothing
        cp OBJ_CABINET_MAX+1
        jr nc,.nothing
        ld (hl),OBJ_NONE
        dec a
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
; draw_frame -- bring the back buffer up to date
; -----------------------------------------------------------------------------
draw_frame:
        call buf_bit
        ld (cur_bit),a

        RAMCFG RAM_BG
        ; 1. erase the cursor this buffer showed last time
        ld a,(cur_bit)
        dec a
        add a,a
        ld e,a
        ld d,0
        ld hl,cur_drawn
        add hl,de
        ld a,(hl)
        cp NO_MSG
        jr z,.nocur
        ld d,a
        inc hl
        ld e,(hl)
        call cell_offset
        ld b,TILE_H
        ld c,TILE_BYTES_W
        call restore_rect
.nocur:
        ; 2. columns whose static layer changed
        ld hl,col_dirty
        ld d,0                          ; column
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

        ; 3. cursor: green on a free floor cell, red otherwise
        RAMCFG RAM_SPRITES
        ld a,(cur_x)
        ld d,a
        ld a,(cur_y)
        ld e,a
        push de
        call cell_free
        ld hl,GFX_CURSOR
        jr z,.ok
        ld hl,GFX_CURSOR+GFX_CURSOR_SIZE
.ok:    pop de
        push hl
        push de
        call cell_offset
        ld a,(back_hi)
        or h
        ld h,a
        pop bc                          ; remember where it went
        push hl
        ld a,(cur_bit)
        dec a
        add a,a
        ld e,a
        ld d,0
        ld hl,cur_drawn
        add hl,de
        ld (hl),b
        inc hl
        ld (hl),c
        pop hl
        pop de
        ld b,GFX_CURSOR_H
        ld c,GFX_CURSOR_W
        call blit_masked
        RAMCFG RAM_MAIN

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
; hud_draw -- the whole Mode 1 panel into the back buffer
; -----------------------------------------------------------------------------
hud_draw:
        call hud_clear

        ld a,1                          ; row 0: shop name, date
        call set_pen
        ld a,STR_TITLE
        ld de,#0000
        call print_id
        ld a,2
        call set_pen
        ld a,(month)
        add a,STR_MONTH1
        ld de,30*256+0
        call print_id
        ld hl,year
        ld de,numbuf
        xor a
        call fmt_u32
        ld hl,numbuf
        ld de,35*256+0
        call print_text

        ld a,3                          ; row 1: cash, store state
        call set_pen
        ld a,STR_CASH
        ld de,0*256+1
        call print_id
        ld a,2
        call set_pen
        ld hl,money
        call fmt_money
        ld de,8*256+1
        call print_text
        ld a,1
        call set_pen
        ld a,STR_CLOSED
        ld de,28*256+1
        call print_id

        ld a,3                          ; row 2: selected machine and price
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
        ld de,28*256+2
        call print_text

        ld a,(msg_id)                   ; row 3: last message
        cp NO_MSG
        jr z,.nomsg
        push af
        ld a,1
        call set_pen
        pop af
        ld de,0*256+3
        call print_id
.nomsg:
        ld a,3                          ; row 4: keys
        call set_pen
        ld a,STR_HELP
        ld de,0*256+4
        jp print_id

; -----------------------------------------------------------------------------
; fmt_money -- HL = 32-bit amount -> HL = "750.000 GRD" (numbuf)
; -----------------------------------------------------------------------------
fmt_money:
        ld de,numbuf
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
