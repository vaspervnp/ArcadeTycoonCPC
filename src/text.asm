; =============================================================================
; text.asm -- Mode 1 HUD text (character rows 20-24), English / Greek
;
; The font is 1 bpp, 8x8, codes FONT_FIRST..FONT_LAST (see build_assets.py).
; Each glyph row expands to two Mode 1 bytes through pen_tab.
; =============================================================================

LANG_EN         equ 0
LANG_GR         equ 1

; -----------------------------------------------------------------------------
; set_pen -- A = Mode 1 pen (0-3) for the following prints
; pen_tab[n] = Mode 1 byte showing the 4-pixel pattern n in that pen.
; -----------------------------------------------------------------------------
set_pen:
        ld c,a
        ld hl,pen_tab
        ld b,0                          ; B = nibble 0..15
.l:     ld e,0
        bit 0,c
        jr z,.p1
        ld a,b
        add a,a
        add a,a
        add a,a
        add a,a                         ; plane 0 -> bits 7..4
        ld e,a
.p1:    bit 1,c
        jr z,.st
        ld a,e
        or b                            ; plane 1 -> bits 3..0
        ld e,a
.st:    ld (hl),e
        inc hl
        inc b
        ld a,b
        cp 16
        jr nz,.l
        ret

; -----------------------------------------------------------------------------
; get_str -- A = string id -> HL = text in the current language.
; The text lives in bank &C7 (TEXT.BIN); the string is copied to strbuf.
; Call with RAM_MAIN paged in; leaves it paged in.
; -----------------------------------------------------------------------------
get_str:
        ld b,0
; get_row -- A = string id, B = row: row B of a page of text (the '+' rows
; in strings.txt) -> HL = text, as get_str
get_row:
        push af
        ld a,b
        ld (str_row),a
        pop af
        cp STR_FAR_FIRST                ; carry: the text is in &C7 with
        push af                         ; the table, else in &C4
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl                       ; id * 4
        ld a,(language)
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld de,TEXT_BASE
        add hl,de
        RAMCFG RAM_TEXT
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        pop af
        jr c,.near
        RAMCFG RAM_SPRITES              ; the descriptions: behind the sprites
.near:  ld a,(str_row)                  ; skip to the row asked for
        or a
        jr z,.row
        ld b,a
.skip:  ld a,(hl)
        inc hl
        or a
        jr nz,.skip
        djnz .skip
.row:   ld de,strbuf
.cp:    ld a,(hl)
        inc hl
        cp ' '
        jr nc,.ch                       ; a glyph
        or a
        jr z,.end
        ld b,a                          ; 2-31: a run of that many spaces
        ld a,' '
.sp:    ld (de),a
        inc de
        djnz .sp
        jr .cp
.ch:    ld (de),a
        inc de
        jr .cp
.end:   ld (de),a
        RAMCFG RAM_MAIN
        ld hl,strbuf
        ret

; -----------------------------------------------------------------------------
; hud_addr -- D = column (0-39), E = row below text_top -> HL in the back buffer
; -----------------------------------------------------------------------------
hud_addr:
        ld a,(text_top)                 ; 20 for the HUD, 0 for full-screen pages
        add a,e
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl                       ; *16
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl                       ; *64
        add hl,bc                       ; *80
        ld a,d
        add a,a
        ld c,a
        ld b,0
        add hl,bc
        ld a,(back_hi)
        or h
        ld h,a
        ret

; -----------------------------------------------------------------------------
; print_id -- A = string id, D = column, E = row (current pen)
; print_text -- HL = 0-terminated text,  D = column, E = row
; -----------------------------------------------------------------------------
print_id:
        push de
        call get_str
        pop de
print_text:
        push hl
        call hud_addr
        ex de,hl                        ; DE = screen
        pop hl                          ; HL = text
.char:  ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        push de
        sub FONT_FIRST
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,font_gfx
        add hl,bc                       ; HL = glyph
        ld b,pen_tab/256                ; BC indexes the page-aligned pen table
        ; 8 glyph rows, unrolled. The 8 lines of a character row are &800
        ; apart and never wrap, so "next line" is just D += 8.
        repeat 8
        ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        and #0F
        ld c,a
        ld a,(bc)
        ld (de),a                       ; left 4 pixels
        inc de
        ld a,(hl)
        and #0F
        ld c,a
        ld a,(bc)
        ld (de),a                       ; right 4 pixels
        dec de
        inc hl
        ld a,d
        add a,#08
        ld d,a
        rend
        pop de
        inc de
        inc de                          ; next character cell
        pop hl
        jp .char

; -----------------------------------------------------------------------------
; hud_clear -- blank HUD rows 20-24 of the back buffer
; -----------------------------------------------------------------------------
hud_clear:
        ld a,(back_hi)
        ld h,a
        ld l,0
        ld de,HUD_ROW*SCR_BYTES
        add hl,de                       ; line 0 of char row 20
        ld b,8
.blk:   push bc
        push hl
        ld d,h
        ld e,l
        inc de
        ld (hl),0
        ld bc,HUD_ROWS*SCR_BYTES-1
        ldir
        pop hl
        ld a,h
        add a,#08
        ld h,a
        pop bc
        djnz .blk
        ret

; -----------------------------------------------------------------------------
; hud_copy -- copy HUD rows 20-24 from the front buffer into the back buffer
; (cheaper than drawing the text a second time)
; -----------------------------------------------------------------------------
hud_copy:
        ld a,(back_hi)
        ld d,a
        xor #40
        ld h,a                          ; front buffer
        ld l,HUD_ROW*SCR_BYTES & #FF
        ld a,h
        add a,HUD_ROW*SCR_BYTES >> 8
        ld h,a
        ld a,d
        add a,HUD_ROW*SCR_BYTES >> 8
        ld d,a
        ld e,l
        ld a,8
.blk:   push hl
        push de
        ld bc,HUD_ROWS*SCR_BYTES
        ldir
        pop de
        pop hl
        ex af,af'
        ld a,h
        add a,#08
        ld h,a
        ld a,d
        add a,#08
        ld d,a
        ex af,af'
        dec a
        jr nz,.blk
        ret

; -----------------------------------------------------------------------------
; print_right -- HL = text, D = column just past the last character, E = row
; -----------------------------------------------------------------------------
print_right:
        push hl
        ld b,0
.len:   ld a,(hl)
        or a
        jr z,.go
        inc hl
        inc b
        jr .len
.go:    ld a,d
        sub b
        ld d,a
        pop hl
        jp print_text

; print_id_right -- A = string id, D = right edge, E = row
print_id_right:
        push de
        call get_str
        pop de
        jr print_right

; -----------------------------------------------------------------------------
; cls_back -- clear the whole back buffer
; -----------------------------------------------------------------------------
cls_back:
        ld a,(back_hi)
        ld h,a
        ld l,0
        ld d,h
        ld e,1
        ld (hl),0
        ld bc,#3FFF
        ldir
        ret
