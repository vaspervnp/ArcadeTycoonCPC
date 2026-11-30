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

; -----------------------------------------------------------------------------
; add32_16 -- (HL) += DE (16-bit). Clobbers A, HL.
; -----------------------------------------------------------------------------
add32_16:
        ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,0
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,0
        ld (hl),a
        ret

; -----------------------------------------------------------------------------
; mul16x8 -- HL * A -> E:HL (24-bit). Clobbers A, B, C, D.
; -----------------------------------------------------------------------------
mul16x8:
        ex de,hl                        ; DE = multiplicand
        ld hl,0
        ld c,0                          ; result C:HL
        ld b,8
.l:     add hl,hl
        rl c
        rla                             ; next multiplier bit (MSB first)
        jr nc,.n
        add hl,de
        jr nc,.n
        inc c
.n:     djnz .l
        ld e,c
        ret

; -----------------------------------------------------------------------------
; store24 -- (IY) = E:HL as a 32-bit value
; -----------------------------------------------------------------------------
store24:
        ld (iy+0),l
        ld (iy+1),h
        ld (iy+2),e
        ld (iy+3),0
        ret

; -----------------------------------------------------------------------------
; div16x8 -- HL / C -> A = quotient (must fit 8 bits), HL = remainder
; Clobbers B, DE.
; -----------------------------------------------------------------------------
div16x8:
        ld e,c
        ld d,0
        ld b,0
.l:     or a
        sbc hl,de
        jr c,.done
        inc b
        jr .l
.done:  add hl,de
        ld a,b
        ret

; -----------------------------------------------------------------------------
; rand -- 16-bit xorshift (J. Metcalf). HL = new value, A = L. Clobbers nothing else.
; -----------------------------------------------------------------------------
rand:
        ld hl,(rng_seed)
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (rng_seed),hl
        ld a,l
        ret

; -----------------------------------------------------------------------------
; rand_below -- B = n (1-255) -> A = 0..n-1. Clobbers HL.
; -----------------------------------------------------------------------------
rand_below:
        call rand
        xor h
.m:     cp b
        ret c
        sub b
        jr .m

; -----------------------------------------------------------------------------
; div24_8 -- E:HL / C -> E:HL = quotient, A = remainder. Clobbers B.
; -----------------------------------------------------------------------------
; -----------------------------------------------------------------------------
; div32_8 -- (HL) 4-byte value /= C (C < 128), A = remainder. HL kept.
; -----------------------------------------------------------------------------
div32_8:
        push hl
        inc hl
        inc hl
        inc hl
        xor a
        ld b,4
.byte:  push bc
        ld e,(hl)
        ld b,8
.bit:   sla e
        rla
        cp c
        jr c,.n
        sub c
        inc e
.n:     djnz .bit
        ld (hl),e
        dec hl
        pop bc
        djnz .byte
        pop hl
        ret

; -----------------------------------------------------------------------------
; mul32_8 -- (HL) 4-byte value *= A (the low 32 bits). HL kept.
; -----------------------------------------------------------------------------
mul32_8:
        push hl
        ld c,a                          ; C = factor
        ld e,0                          ; E = carry into the next byte
        ld b,4
.byte:  push bc
        push hl
        ld a,e
        ld h,(hl)                       ; HL = byte * factor
        ld l,0
        ld d,0
        ld e,c
        ld b,8
.m:     add hl,hl
        jr nc,.nc
        add hl,de
.nc:    djnz .m
        ld e,a
        ld d,0
        add hl,de                       ; + carry
        ld a,l
        ld e,h
        pop hl
        ld (hl),a
        inc hl
        pop bc
        djnz .byte
        pop hl
        ret

; cmp32 -- carry set if (DE) < (HL), both 4-byte values
cmp32:
        inc hl
        inc hl
        inc hl
        inc de
        inc de
        inc de
        ld b,4
.l:     ld a,(de)
        cp (hl)
        ret nz
        dec hl
        dec de
        djnz .l
        or a
        ret

div24_8:
        xor a
        ld b,24
.l:     add hl,hl
        rl e
        rla
        jr c,.sub                       ; past 8 bits: certainly >= C
        cp c
        jr c,.n
.sub:   sub c
        inc l
.n:     djnz .l
        ret

; -----------------------------------------------------------------------------
