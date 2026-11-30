; =============================================================================
; events.asm -- the calendar: inflation, eras, historical events (high RAM)
;
; now_m counts months since January 1982. Prices of new machines are in the
; drachmas of their release year; everything else that costs or earns money
; (rent, wages, electricity, snacks, bets, budgets, fines) is a 1982 figure
; scaled by the inflation index of the current year.
;
; Eras: the game cabinets come in five packs on the disc. When the calendar
; reaches an era its pack is streamed into bank &C5 (ensure_eras).
; =============================================================================

ERA1_M          equ 48              ; 1986
ERA2_M          equ 96              ; 1990
ERA3_M          equ 156             ; 1995
ERA4_M          equ 216             ; 2000
BASKET_FROM     equ 66              ; July 1987: EuroBasket '87 fever...
BASKET_TO       equ 71              ; ... until the end of the year
TOURIST_FROM    equ 180             ; 1997: Thessaloniki, Cultural Capital
TOURIST_TO      equ 191
EURO_M          equ 240             ; January 2002: the euro
LAW_NEWS_M      equ 245             ; June 2002: the ban is debated
LAST_M          equ 246             ; July 2002: Law 3037/2002, the last month

; consumer prices, 1982 = 10 (Greek CPI, rounded)
infl_tab:
        db 10, 12, 14, 17, 21, 24, 28, 32, 38, 46       ; 1982-1991
        db 53, 60, 66, 72, 78, 82, 86, 89, 91, 95       ; 1992-2001
        db 98                                           ; 2002

era_start:
        db 0, ERA1_M, ERA2_M, ERA3_M, ERA4_M

; -----------------------------------------------------------------------------
; calendar_update -- now_m, inflation and event flags from year / month
; -----------------------------------------------------------------------------
calendar_update:
        ld hl,(year)
        ld de,START_YEAR                ; (not ld de,-START_YEAR: rasm drops the
        or a                            ; sign on that forward reference)
        sbc hl,de
        ld a,l                          ; years since 1982
        cp 21
        jr c,.y
        ld a,20
.y:     push af
        ld e,a
        ld d,0
        ld hl,infl_tab
        add hl,de
        ld a,(hl)
        ld (infl),a
        pop af
        ld b,a                          ; now_m = years * 12 + month
        add a,a
        add a,b
        add a,a
        add a,a
        ld hl,month
        add a,(hl)
        ld (now_m),a
        ld b,a
        xor a                           ; EuroBasket fever?
        ld c,a
        ld a,b
        cp BASKET_FROM
        jr c,.nb
        cp BASKET_TO+1
        jr nc,.nb
        inc c
.nb:    ld a,c
        ld (ev_basket),a
        ld c,0                          ; tourists?
        ld a,b
        cp TOURIST_FROM
        jr c,.nt
        cp TOURIST_TO+1
        jr nc,.nt
        inc c
.nt:    ld a,c
        ld (ev_tourists),a
        ld a,b                          ; 2002: euros
        cp EURO_M
        ld a,0
        jr c,.ne
        inc a
.ne:    ld (euro),a
        ret

; -----------------------------------------------------------------------------
; month_news -- A = the message for the month that starts now (an era, an
; event, a new release), or NO_MSG
; -----------------------------------------------------------------------------
month_news:
        call calendar_update
        ld a,(now_m)
        ld b,a
        ld hl,era_start+1
        ld c,STR_ERA1
.era:   ld a,(hl)
        cp b
        ld a,c
        ret z
        inc hl
        inc c
        ld a,c
        cp STR_ERA4+1
        jr nz,.era
        ld hl,news_tab                  ; dated events
.ev:    ld a,(hl)
        inc hl
        cp #FF
        jr z,.evd
        cp b
        ld a,(hl)
        inc hl
        ret z
        jr .ev
.evd:   ld hl,item_rel                  ; a game or a pinball out this month?
        ld c,AGE_ITEMS
.rel:   ld a,(hl)
        cp b
        ld a,STR_MSG_NEWGAME
        ret z
        inc hl
        dec c
        jr nz,.rel
        ld a,NO_MSG
        ret

news_tab:
        db BASKET_FROM, STR_EV_BASKET
        db TOURIST_FROM, STR_EV_TOURISTS
        db EURO_M, STR_EV_EURO
        db LAW_NEWS_M, STR_EV_LAWNEWS
        db LAST_M, STR_EV_LASTMONTH
        db #FF

; -----------------------------------------------------------------------------
; infl_mul -- HL = a 1982 amount / 10 -> E:HL = today's amount
; -----------------------------------------------------------------------------
infl_mul:
        ld a,(infl)
        jp mul16x8

; era_now -- A = era of the current month
era_now:
        ld a,(now_m)
        ld b,a
        ld hl,era_start+1
        ld c,0
.l:     ld a,(hl)
        cp b
        jr z,.in
        jr nc,.done
.in:    inc c
        inc hl
        ld a,c
        cp ERAS-1
        jr nz,.l
.done:  ld a,c
        ret

; -----------------------------------------------------------------------------
; ensure_eras -- every era pack up to now in bank &C5 (from the disc)
; -----------------------------------------------------------------------------
ensure_eras:
        call era_now
        ld b,a
        ld c,0
.l:     push bc
        ld a,c
        call era_bit
        ld hl,eras_loaded
        and (hl)
        jr nz,.have
        ld a,STR_T_LOADING
        call disk_page
        pop bc
        push bc
        ld a,c
        call disk_load_era
        push af
        call after_disk
        pop af
        pop bc
        push bc
        jr nc,.fail
        ld a,c
        call era_bit
        ld hl,eras_loaded
        or (hl)
        ld (hl),a
.have:  pop bc
        ld a,c
        cp b
        ret z
        inc c
        jr .l
.fail:  pop bc
        ld a,STR_MSG_DISKERR
        jp set_msg

; era_bit -- A = era -> A = its bit
era_bit:
        push bc
        ld b,a
        ld a,1
        inc b
.s:     dec b
        jr z,.r
        add a,a
        jr .s
.r:     pop bc
        ret
