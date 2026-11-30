; =============================================================================
; math.asm -- 32-bit unsigned helpers (Drachma amounts outgrow 16 bits fast)
; All values are little-endian, 4 bytes.
; =============================================================================

; -----------------------------------------------------------------------------
; add32 -- (HL) += (DE). Clobbers A, B, DE, HL.
; -----------------------------------------------------------------------------
add32:
        ld b,4
        or a
.l:     ld a,(de)
        adc a,(hl)
        ld (hl),a
        inc de
        inc hl
        djnz .l
        ret

; -----------------------------------------------------------------------------
; sub32 -- (HL) -= (DE) if (HL) >= (DE). Carry set (and HL untouched) if not.
; Clobbers A, BC.
; -----------------------------------------------------------------------------
sub32:
        push hl
        push de
        ld b,4                          ; dry run: compare
        or a
.cmp:   ld a,(de)
        ld c,a
        ld a,(hl)
        sbc a,c
        inc de
        inc hl
        djnz .cmp
        pop de
        pop hl
        ret c
        push hl
        ld b,4
        or a
.l:     ld a,(de)
        ld c,a
        ld a,(hl)
        sbc a,c
        ld (hl),a
        inc de
        inc hl
        djnz .l
        pop hl
        or a
        ret

; -----------------------------------------------------------------------------
; half32 -- (HL) >>= 1. Clobbers HL.
; -----------------------------------------------------------------------------
half32:
        inc hl
        inc hl
        inc hl
        srl (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        ret

; -----------------------------------------------------------------------------
; fmt_u32 -- HL = value, DE = output buffer, A = thousands separator (0 = none)
; Writes decimal digits (no leading zeros), returns DE at the terminating 0.
; Clobbers everything except IY.
; -----------------------------------------------------------------------------
fmt_u32:
        ld (fmt_sep),a
        push de
        ld de,fmt_tmp
        ld bc,4
        ldir
        pop de
        ld ix,pow10
        ld b,10                         ; digits remaining (incl. this one)
        ld c,0                          ; 0 until the first non-zero digit
.digit: push bc
        ld c,'0'
.sub:   ld hl,fmt_tmp
        ld a,(hl)
        sub (ix+0)
        ld (hl),a
        inc hl
        ld a,(hl)
        sbc a,(ix+1)
        ld (hl),a
        inc hl
        ld a,(hl)
        sbc a,(ix+2)
        ld (hl),a
        inc hl
        ld a,(hl)
        sbc a,(ix+3)
        ld (hl),a
        jr c,.undo
        inc c
        jr .sub
.undo:  ld hl,fmt_tmp                   ; went below zero: add the power back
        ld a,(hl)
        add a,(ix+0)
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,(ix+1)
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,(ix+2)
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,(ix+3)
        ld (hl),a
        ld a,c                          ; A = digit character
        pop bc                          ; B = remaining, C = started
        ld h,a
        cp '0'
        jr nz,.emit
        ld a,c
        or a
        jr nz,.emit
        ld a,b
        cp 1                            ; always print the last digit
        jr nz,.next
.emit:  ld a,c
        or a
        jr z,.nosep
        ld a,(fmt_sep)                  ; separator before groups of three
        or a
        jr z,.nosep
        ld l,a
        ld a,b
        cp 3
        jr z,.sep
        cp 6
        jr z,.sep
        cp 9
        jr nz,.nosep
.sep:   ld a,l
        ld (de),a
        inc de
.nosep: ld a,h
        ld (de),a
        inc de
        ld c,1
.next:  inc ix
        inc ix
        inc ix
        inc ix
        djnz .digit
        xor a
        ld (de),a
        ret

pow10:
        dw 1000000000 & #FFFF, 1000000000 >> 16
        dw 100000000 & #FFFF, 100000000 >> 16
        dw 10000000 & #FFFF, 10000000 >> 16
        dw 1000000 & #FFFF, 1000000 >> 16
        dw 100000 & #FFFF, 100000 >> 16
        dw 10000, 0
        dw 1000, 0
        dw 100, 0
        dw 10, 0
        dw 1, 0
