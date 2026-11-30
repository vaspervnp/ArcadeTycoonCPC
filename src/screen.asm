; =============================================================================
; screen.asm -- double buffer, screen addressing, blitters
;
; Both screen buffers and the background bank (&C6 at &4000) use the same
; interleaved CPC layout, so a screen *offset* (0-&3FFF) is valid in all three:
;     offset(y, xbyte) = (y AND 7) * &800 + (y >> 3) * 80 + xbyte
; =============================================================================

; -----------------------------------------------------------------------------
; crtc_set_start -- A = high byte of the buffer to display (&80 or &C0)
; -----------------------------------------------------------------------------
crtc_set_start:
        rrca                            ; &C0 -> &30, &80 -> &20
        rrca
        and #30
        ld bc,#BC0C                     ; R12
        out (c),c
        ld b,CRTC_WRITE
        out (c),a
        ld bc,#BC0D                     ; R13 = 0
        out (c),c
        ld b,CRTC_WRITE
        xor a
        out (c),a
        ret

; -----------------------------------------------------------------------------
; wait_frame -- sleep until the next VSYNC interrupt
; -----------------------------------------------------------------------------
wait_frame:
        ld a,(frame_count)
        ld b,a
.w:     halt
        ld a,(frame_count)
        cp b
        jr z,.w
        ret

; -----------------------------------------------------------------------------
; scr_flip -- show the buffer just drawn, wait for it to latch, swap
; R12/R13 are latched at the start of the next frame; the VSYNC interrupt we
; wait for comes after the last displayed line, so the old front buffer is
; free to draw into once wait_frame returns.
; -----------------------------------------------------------------------------
scr_flip:
        ld a,(back_hi)
        call crtc_set_start
        call wait_frame
        ld a,(back_hi)
        xor #40                         ; &80 <-> &C0
        ld (back_hi),a
        ret

; -----------------------------------------------------------------------------
; buf_bit -- A = 1 if drawing into &8000, 2 if into &C000 (dirty-mask bit)
; -----------------------------------------------------------------------------
buf_bit:
        ld a,(back_hi)
        and #40
        ld a,1
        ret z
        inc a
        ret

; -----------------------------------------------------------------------------
; next_line -- HL = address of the pixel line below (any 16K-aligned base)
; Clobbers A.
; -----------------------------------------------------------------------------
next_line:
        ld a,h
        add a,#08
        ld h,a
        and #38
        ret nz
        ld a,l
        add a,SCR_BYTES
        ld l,a
        ld a,h
        adc a,#C0
        ld h,a
        ret

; -----------------------------------------------------------------------------
; scr_offset -- A = line (0-199), C = byte column -> HL = offset. Clobbers DE, B.
; -----------------------------------------------------------------------------
scr_offset:
        ld l,a
        ld h,0
        add hl,hl
        ld de,scr_lines
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld b,0
        add hl,bc
        ret

; -----------------------------------------------------------------------------
; cell_offset -- D = column, E = row of a room cell (world rows 10-19 map to
; the same screen rows as 0-9) -> HL = offset of its top-left byte.
; Each cell is 2 character rows (160 bytes). Clobbers A, BC.
; -----------------------------------------------------------------------------
cell_offset:
        ld a,e
        cp ROOM_H
        jr c,.row
        sub ROOM_H
.row:   ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl                       ; row * 32
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl                       ; row * 128
        add hl,bc                       ; row * 160
        ld a,d
        add a,a
        add a,a
        add a,a                         ; column * 8
        ld c,a
        ld b,0
        add hl,bc
        ret

; -----------------------------------------------------------------------------
; blit_tile -- opaque 8x16 bytes: DE = source, HL = destination
; -----------------------------------------------------------------------------
blit_tile:
        ld a,TILE_H
.row:   push af
        push hl
        ex de,hl
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ex de,hl
        pop hl
        call next_line
        pop af
        dec a
        jr nz,.row
        ret

; -----------------------------------------------------------------------------
; blit_masked -- DE = (mask,data) pairs, HL = destination,
;                B = height in lines, C = width in bytes
; screen = (screen AND mask) OR data
; -----------------------------------------------------------------------------
blit_masked:
.row:   push bc
        push hl
        ld b,c
.col:   ld a,(de)                       ; mask
        and (hl)
        inc de
        ex de,hl
        or (hl)                         ; data
        ex de,hl
        ld (hl),a
        inc de
        inc hl
        djnz .col
        pop hl
        call next_line
        pop bc
        djnz .row
        ret

; -----------------------------------------------------------------------------
; restore_rect -- copy from the background bank to the back buffer.
; RAM_BG must be paged in. HL = offset, B = lines, C = width in bytes.
; -----------------------------------------------------------------------------
restore_rect:
        ld a,h
        or #40                          ; source = &4000 + offset
        ld h,a
.row:   push bc
        push hl
        ld a,(back_hi)
        sub #40
        add a,h
        ld d,a                          ; destination = back buffer + offset
        ld e,l
        ld b,0
        ldir
        pop hl
        call next_line
        pop bc
        djnz .row
        ret

; -----------------------------------------------------------------------------
; line offset table (200 lines)
; -----------------------------------------------------------------------------
scr_lines:
        repeat 200,yy
        dw (((yy-1)&7)*#800)+(((yy-1)>>3)*SCR_BYTES)
        rend
