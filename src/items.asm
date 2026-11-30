; =============================================================================
; items.asm -- everything you can put on the floor (lives in low RAM: the
; renderer reads these tables with a sprite bank paged in)
;
; Items 0-29 are the video games, 6 per era, in release order within each
; era; their cabinets come from the era packs (bank &C5). 30-39 are the
; pinballs (fliperakia), released across the same twenty years; 40-43 are the
; kantina, the froutaki, the video poker and the digital barbouti (dice). Pinballs and the last three are
; always in the sprite bank (&C4). The object map stores item id + 1.
;
; Pinballs are mechanical: they fade from fashion at half the speed of the
; video games, but wear out twice as fast (IF_MECH).
;
; "Arcade" machines take tokens bought at the till; the kantina sells frappe
; and bougatsa; "gambling" machines (basement only) earn far more per play
; but make the police interested (heat).
; =============================================================================

PIN_FIRST       equ GAME_COUNT      ; 30: the pinballs
PIN_COUNT       equ 10
AGE_ITEMS       equ PIN_FIRST+PIN_COUNT ; 40: items with a release date that age
ITEM_KANTINA    equ AGE_ITEMS
ITEM_FROUTAKI   equ AGE_ITEMS+1
ITEM_POKER      equ AGE_ITEMS+2
ITEM_BARBOUTI   equ AGE_ITEMS+3
ITEM_COUNT      equ AGE_ITEMS+4

IK_ARCADE       equ 0
IK_KANTINA      equ 1
IK_GAMBLE       equ 2

IF_BASKET       equ 1               ; item_flags: basketball game
IF_MECH         equ 2               ; pinball: slow to fade, quick to wear

; release: months since January 1982
item_rel:
        db 0, 0, 0, 0, 15, 30                   ; Uzay, Puck, Gaidaros, Galaxias, Vatrahos, Saranta
        db 48, 57, 62, 66, 72, 87               ; Souvlaki, Egnatia, Dribble, Bobble, Drakoumel, Tetrakis
        db 98, 113, 129, 135, 148, 142          ; Fasaria, Omonoia II, Kombos, Galis Jam, Dafni, Samouraki
        db 188, 172, 169, 182, 207, 213         ; Tekes 3, Saligkari, Krisi, Spiti, Zeibekiko, Taxi
        db 217, 220, 224, 227, 234, 238         ; Kafeneio, Tekes Tag, Tavli, Papou, Dimitris, Pro Evo
        db 6, 20, 40, 64, 80                    ; pinballs: Kamaki, Bouzouki Nights, Periptero,
                                                ; Frappe Frenzy, Laiki Agora
        db 104, 128, 150, 184, 212              ; Derby Night, Koumbaros Family, Kafetzou,
                                                ; Ouzo Overdrive, Millennium Bug
        db 0, 0, 0, 36                          ; kantina, froutaki, poker, barbouti (1985)
; popularity when new (out of 8)
item_pop:
        db 6, 8, 7, 5, 7, 6
        db 7, 8, 6, 7, 8, 7
        db 7, 8, 8, 8, 8, 6
        db 8, 7, 7, 7, 8, 7
        db 8, 7, 6, 7, 8, 8
        db 7, 6, 7, 7, 6, 8, 8, 7, 7, 6         ; pinballs
        db 0, 7, 5, 8
item_flags:
        db 0, 0, 0, 0, 0, 0
        db 0, 0, IF_BASKET, 0, 0, 0
        db 0, 0, 0, IF_BASKET, 0, 0
        db 0, 0, 0, 0, 0, 0
        db 0, 0, 0, 0, 0, 0
        defs PIN_COUNT, IF_MECH
        db 0, 0, 0, 0
item_kind:
        defs AGE_ITEMS, IK_ARCADE
        db IK_KANTINA, IK_GAMBLE, IK_GAMBLE, IK_GAMBLE
item_floor:                                     ; 1 = basement
        defs AGE_ITEMS, 0
        db 0, 1, 1, 1

macro PRICE value
        dw ({value}) & #FFFF, ({value}) >> 16
mend
; price new, in the drachmas of its release year (cabinets got dearer with
; everything else; sit-downs, light guns and dance stages cost the most)
item_price:
        PRICE 180000    ; Uzay Marauders, 1982
        PRICE 220000    ; Puck-Makis
        PRICE 200000    ; Gaidaros Kong
        PRICE 160000    ; Galaxias '82
        PRICE 220000    ; Vatrahos Egnatias, 1983
        PRICE 250000    ; Saranta-Podarousa, 1984
        PRICE 480000    ; Souvlaki Fighter, 1986
        PRICE 750000    ; Egnatia Drift (sit-down)
        PRICE 520000    ; Diplo Dribble, 1987
        PRICE 500000    ; Bougatsa Bobble
        PRICE 600000    ; Diplo Drakoumel, 1988
        PRICE 550000    ; Tetrakis, 1989
        PRICE 1100000   ; Final Fasaria, 1990
        PRICE 1600000   ; Omonoia Brawler II, 1991
        PRICE 1900000   ; Mortal Kombos, 1992
        PRICE 1700000   ; Galis Jam '93
        PRICE 3200000   ; Dafni USA (sit-down), 1994
        PRICE 1500000   ; Samouraki Showdown, 1993
        PRICE 2600000   ; Tekes 3, 1997
        PRICE 2200000   ; Metalliko Saligkari, 1996
        PRICE 3000000   ; Time Krisi (light gun)
        PRICE 2800000   ; Spiti ton Pethamenon, 1997
        PRICE 3500000   ; Zeibekiko Revolution (dance), 1999
        PRICE 3800000   ; Trelo Taxi (sit-down)
        PRICE 1800000   ; Kafeneio Strike (LAN PC), 2000
        PRICE 3200000   ; Tekes Tag
        PRICE 2000000   ; Virtua Tavli
        PRICE 3600000   ; Pump It Papou (dance)
        PRICE 4200000   ; Initial Dimitris (sit-down), 2001
        PRICE 2000000   ; Pro Evolution Frappe (PC)
        PRICE 200000    ; Kamaki (pinball), 1982
        PRICE 230000    ; Bouzouki Nights, 1983
        PRICE 260000    ; Periptero, 1985
        PRICE 520000    ; Frappe Frenzy, 1987
        PRICE 560000    ; Laiki Agora, 1988
        PRICE 1300000   ; Derby Night, 1990
        PRICE 1800000   ; Koumbaros Family, 1992
        PRICE 2100000   ; Kafetzou, 1994
        PRICE 2600000   ; Ouzo Overdrive, 1997
        PRICE 3000000   ; Millennium Bug, 1999
        PRICE 120000                            ; kantina   (1982: today's
                                                ; price scales with inflation)
        PRICE 100000                            ; froutaki
        PRICE 140000                            ; video poker
        PRICE 180000                            ; digital barbouti

AGE_SECONDHAND  equ 48              ; months: older games sell at half price

; -----------------------------------------------------------------------------
; item_byte -- HL = one of the byte tables above, A = item -> A = entry
; -----------------------------------------------------------------------------
item_byte:
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     ld a,(hl)
        ret

; obj_item -- A = object code -> A = item id, carry clear; carry set if the
; object is not an item
obj_item:
        or a
        scf
        ret z
        cp ITEM_COUNT+1
        ccf
        ret c
        dec a
        ret

; -----------------------------------------------------------------------------
; item_sprite -- A = item -> C = RAM configuration holding its cabinet,
; HL = its address there. Clobbers A, DE.
; -----------------------------------------------------------------------------
item_sprite:
        cp GAME_COUNT
        jr nc,.extra
        ld h,a                          ; game: bank &C5, id * 512
        ld l,0
        add hl,hl
        ld de,GFX_GAME
        add hl,de
        ld c,RAM_GAMES
        ret
.extra: sub GAME_COUNT+PIN_COUNT        ; pinballs (30-39): GFX_PINBALL,
        jr nc,.item                     ; kantina / froutaki / poker: GFX_ITEM
        add a,PIN_COUNT
        ld de,GFX_PINBALL
        jr .c4
.item:  ld de,GFX_ITEM
.c4:    add a,a                         ; * 512
        ld h,a
        ld l,0
        add hl,de
        ld c,RAM_SPRITES
        ret

; -----------------------------------------------------------------------------
; item_age -- A = item -> A = months since release, carry set if it is not
; out yet. Clobbers HL.
; -----------------------------------------------------------------------------
item_age:
        ld hl,item_rel
        call item_byte
        ld l,a
        ld a,(now_m)
        sub l
        ret

; -----------------------------------------------------------------------------
; price_now -- A = item -> DE = its price today: games at their release
; price (half that once older than four years, second-hand); the kantina and
; the gambling machines at 1982 prices scaled by inflation. Clobbers A, BC, HL.
; -----------------------------------------------------------------------------
price_now:
        push af
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,item_price
        add hl,de
        ld de,price_buf
        ld bc,4
        ldir
        pop af
        cp AGE_ITEMS
        jr nc,.infl
        call item_age
        cp AGE_SECONDHAND
        jr c,.new
        ld hl,price_buf
        call half32
.new:   ld de,price_buf
        ret
.infl:  ld hl,price_buf                 ; today's drachmas
        ld a,(infl)
        call mul32_8
        ld c,10
        call div32_8
        jr .new

; repair_unit -- A = item -> DE = repair cost per 1% of wear (its price
; today / 200)
repair_unit:
        call price_now
        ex de,hl
        ld e,(hl)                       ; 24 bits are enough for any price
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)                       ; A:DE / 200
        ex de,hl
        ld e,a
        ld c,200
        call div24_8
        ex de,hl
        ret

; -----------------------------------------------------------------------------
; item_pop_now -- A = item -> A = popularity today (1-8): games fade with age,
; basketball games are at the top during EuroBasket fever
; -----------------------------------------------------------------------------
item_pop_now:
        ld c,a
        ld hl,item_pop
        call item_byte
        ld b,a
        ld a,c
        cp AGE_ITEMS
        ld a,b
        ret nc                          ; no release date: fixed
        ld a,(ev_basket)
        or a
        jr z,.age
        ld a,c
        ld hl,item_flags
        call item_byte
        and IF_BASKET
        ld a,8
        ret nz
.age:   ld a,c
        push af
        call item_age
        ld c,a
        pop af
        ld hl,item_flags                ; a pinball fades at half the speed
        call item_byte
        and IF_MECH
        ld a,c
        jr z,.ag
        srl a
.ag:    ld c,0                          ; fading: -1 after a year, -2 after
        cp 12                           ; three, -4 after five, -6 after eight
        jr c,.done
        inc c
        cp 36
        jr c,.done
        inc c
        cp 60
        jr c,.done
        ld c,4
        cp 96
        jr c,.done
        ld c,6
.done:  ld a,b
        sub c
        jr z,.one
        ret nc
.one:   ld a,1
        ret
