; =============================================================================
; decor.asm -- amenities and decor (high RAM): D in the prep phase
;
;   1 ashtrays      once     no more cigarette burns on the machines (without
;                            them, a smoker's play now and then costs 1% wear)
;   2 exhaust fans  2 levels the smoke clears faster; in thick smoke (air
;                            under 50%) the kids turn round at the door
;   3 neon signs    2 levels +1 appeal each: seen from the street
;   4 posters       2 levels +1 appeal each: the latest games on the walls
;
; Every adult play adds a puff of smoke (smoke 0-200, air = 100 - smoke/2 %);
; each day the smoke drops by SMOKE_AIR, plus SMOKE_FAN per fan level.
; Neon and posters also show on the back wall.
; =============================================================================

DECOR_N         equ 4
SMOKE_MAX       equ 200
SMOKE_KIDS      equ 100             ; air under 50%: no kids
SMOKE_AIR       equ 6               ; per day, with no fans
SMOKE_FAN       equ 10              ; per day, per fan level

decor_max:
        db 1, 2, 2, 2
decor_price:                        ; 1982 drachmas / 10 (infl_mul)
        dw 3000, 8000, 15000, 4000

; -----------------------------------------------------------------------------
; decor_page -- the amenities page; SPACE back to the shop
; -----------------------------------------------------------------------------
decor_page:
.draw:  call draw_decor
        ld a,1
        ld (full_hud),a
        call scr_flip
.w:     call wait_frame
        call input_update
        ld a,(act4_edge)
        and ACT4_MUSIC
        call nz,music_toggle
        ld a,(act4_edge)                ; f1: the help page
        and ACT4_HELP
        jr z,.nohelp
        call help_screen
        jr .draw
.nohelp:
        ld a,(act2_edge)                ; 1-4: buy
        and ACT2_SELS
        jr z,.nosel
        ld c,0
.f:     rrca
        jr c,.got
        inc c
        jr .f
.got:   ld a,c
        call buy_decor
        jr .draw
.nosel: ld a,(act_edge)
        and ACT_LANG
        jr z,.nol
        ld a,(language)
        xor 1
        ld (language),a
        jr .draw
.nol:   ld a,(act_edge)
        and ACT_PLACE
        jr z,.w
        jp enter_shop

; buy_decor -- A = 0-3: the next level of it, if there is one and the money
buy_decor:
        ld (dc_item),a
        ld e,a
        ld d,0
        ld hl,decor_lvl
        add hl,de
        ld a,(hl)
        ld hl,decor_max
        add hl,de
        cp (hl)
        ld a,SFX_ERROR
        jp nc,sfx_play
        ld a,(dc_item)
        call decor_cost
        ld hl,money
        ld de,dc_cost
        call sub32
        ld a,SFX_ERROR
        jp c,sfx_play
        ld a,(dc_item)
        ld e,a
        ld d,0
        ld hl,decor_lvl
        add hl,de
        inc (hl)
        call decor_walls
        ld a,SFX_BUY
        jp sfx_play

; decor_cost -- A = 0-3 -> dc_cost = its price today
decor_cost:
        add a,a
        ld e,a
        ld d,0
        ld hl,decor_price
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call infl_mul
        ld iy,dc_cost
        jp store24

; decor_walls -- the back wall shows the neon and the posters bought
decor_walls:
        ld a,(decor_neon)
        or a
        jr z,.p
        ld a,T_NEON_CYAN
        ld (room_map+4),a
        ld a,(decor_neon)
        cp 2
        jr c,.p
        ld a,T_NEON_PINK
        ld (room_map+5),a
.p:     ld a,(decor_posters)
        or a
        ret z
        ld a,T_POSTER
        ld (room_map+2),a
        ld a,(decor_posters)
        cp 2
        ret c
        ld a,T_POSTER
        ld (room_map+7),a
        ret

; air_pct -- A = air quality in % (100 - smoke / 2)
air_pct:
        ld a,(smoke)
        srl a
        ld b,a
        ld a,100
        sub b
        ret nc
        xor a
        ret

; smoke_day -- the day's clearing: SMOKE_AIR + SMOKE_FAN per fan level
smoke_day:
        ld a,(decor_fans)
        ld b,a
        ld a,SMOKE_AIR
        inc b
.f:     dec b
        jr z,.d
        add a,SMOKE_FAN
        jr .f
.d:     ld b,a
        ld a,(smoke)
        sub b
        jr nc,.s
        xor a
.s:     ld (smoke),a
        ret

; smoke_play -- an adult's play (IX = customer): a puff of smoke, and without
; ashtrays now and then a cigarette burn on the machine (1%, never the last)
smoke_play:
        ld a,(ix+CU_TYPE)
        cp TYPE_KID
        ret z
        ld a,(smoke)
        cp SMOKE_MAX
        jr nc,.full
        inc a
        ld (smoke),a
.full:  ld a,(decor_ash)
        or a
        ret nz
        call rand
        and 15
        ret nz
        ld a,(ix+CU_MACHINE)
        dec a
        ld e,a
        ld d,0
        ld hl,cond_map
        add hl,de
        ld a,(hl)
        cp 2
        ret c
        dec (hl)
        ret

; -----------------------------------------------------------------------------
; draw_decor -- the page (full Mode 1) into the back buffer
; -----------------------------------------------------------------------------
DECOR_ROW1      equ 5               ; first item row, 4 rows each

draw_decor:
        xor a
        ld (text_top),a
        call cls_back
        ld a,1
        call set_pen
        ld a,STR_DEC_TITLE
        ld e,2
        call centre
        ld c,0
.it:    push bc
        ld a,c                          ; row = DC_ROW + 4 * n
        add a,a
        add a,a
        add a,DECOR_ROW1
        ld (dc_row),a
        ld a,3
        call set_pen
        pop bc
        push bc
        ld a,c
        add a,'1'
        ld (numbuf),a
        xor a
        ld (numbuf+1),a
        ld hl,numbuf
        ld a,(dc_row)
        ld e,a
        ld d,0
        call print_text
        ld a,1
        call set_pen
        pop bc
        push bc
        ld a,(dc_row)
        ld e,a
        ld a,c
        add a,STR_DEC_1
        ld d,3
        call print_id
        pop bc                          ; level "n/m"
        push bc
        ld e,c
        ld d,0
        ld hl,decor_lvl
        add hl,de
        ld a,(hl)
        add a,'0'
        ld (numbuf),a
        ld a,'/'
        ld (numbuf+1),a
        ld hl,decor_max
        add hl,de
        ld a,(hl)
        add a,'0'
        ld (numbuf+2),a
        xor a
        ld (numbuf+3),a
        ld a,2
        call set_pen
        ld hl,numbuf
        ld a,(dc_row)
        ld e,a
        ld d,22
        call print_text
        pop bc                          ; price, or DONE
        push bc
        ld e,c
        ld d,0
        ld hl,decor_lvl
        add hl,de
        ld a,(hl)
        ld hl,decor_max
        add hl,de
        cp (hl)
        jr c,.price
        ld a,(dc_row)
        ld e,a
        ld d,39
        ld a,STR_DEC_DONE
        call print_id_right
        jr .desc
.price: ld a,c
        call decor_cost
        ld hl,dc_cost
        call fmt_money
        ld a,(dc_row)
        ld e,a
        ld d,39
        call print_right
.desc:  ld a,2
        call set_pen
        pop bc
        push bc
        ld a,(dc_row)
        inc a
        ld e,a
        ld a,c
        add a,STR_DEC_1D
        ld d,0
        call print_id
        pop bc
        inc c
        ld a,c
        cp DECOR_N
        jp nz,.it
        ld a,3                          ; the air today
        call set_pen
        ld a,STR_AIR
        ld de,0*256+21
        call print_id
        call air_pct
        call fmt_byte
        ld de,39*256+21
        call print_right
        ld a,STR_DEC_HELP
        ld e,23
        jp centre
