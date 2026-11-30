; =============================================================================
; items.asm -- everything you can put on the floor (lives in low RAM: the
; renderer reads these tables with a sprite bank paged in)
;
; Items 0-29 are the games, 6 per era, in release order within each era;
; their cabinets come from the era packs (bank &C5). 30-32 are the kantina,
; the froutaki and the video poker (sprite bank &C4). The object map stores
; item id + 1.
;
; "Arcade" machines take tokens bought at the till; the kantina sells frappe
; and bougatsa; "gambling" machines (basement only) earn far more per play
; but make the police interested (heat).
; =============================================================================

ITEM_COUNT      equ 33
ITEM_KANTINA    equ 30
ITEM_FROUTAKI   equ 31

IK_ARCADE       equ 0
IK_KANTINA      equ 1
IK_GAMBLE       equ 2

IF_BASKET       equ 1               ; item_flags: basketball game

; release: months since January 1982
item_rel:
        db 0, 0, 0, 0, 15, 30                   ; Uzay, Puck, Gaidaros, Galaxias, Vatrahos, Saranta
        db 48, 57, 62, 66, 72, 87               ; Souvlaki, Egnatia, Dribble, Bobble, Drakoumel, Tetrakis
        db 98, 113, 129, 135, 148, 142          ; Fasaria, Omonoia II, Kombos, Galis Jam, Dafni, Samouraki
        db 188, 172, 169, 182, 207, 213         ; Tekes 3, Saligkari, Krisi, Spiti, Zeibekiko, Taxi
        db 217, 220, 224, 227, 234, 238         ; Kafeneio, Tekes Tag, Tavli, Papou, Dimitris, Pro Evo
        db 0, 0, 0                              ; kantina, froutaki, poker
; popularity when new (out of 8)
item_pop:
        db 6, 8, 7, 5, 7, 6
        db 7, 8, 6, 7, 8, 7
        db 7, 8, 8, 8, 8, 6
        db 8, 7, 7, 7, 8, 7
        db 8, 7, 6, 7, 8, 8
        db 0, 7, 5
item_flags:
        db 0, 0, 0, 0, 0, 0
        db 0, 0, IF_BASKET, 0, 0, 0
        db 0, 0, 0, IF_BASKET, 0, 0
        db 0, 0, 0, 0, 0, 0
        db 0, 0, 0, 0, 0, 0
        db 0, 0, 0
item_kind:
        defs GAME_COUNT, IK_ARCADE
        db IK_KANTINA, IK_GAMBLE, IK_GAMBLE
item_floor:                                     ; 1 = basement
        defs GAME_COUNT, 0
        db 0, 1, 1

macro PRICE value
        dw ({value}) & #FFFF, ({value}) >> 16
mend
; price new, in the drachmas of its release year
item_price:
        PRICE 180000
        PRICE 220000
        PRICE 200000
        PRICE 160000
        PRICE 190000
        PRICE 200000
        PRICE 240000
        PRICE 380000
        PRICE 250000
        PRICE 230000
        PRICE 260000
        PRICE 220000
        PRICE 300000
        PRICE 420000
        PRICE 450000
        PRICE 400000
        PRICE 900000
        PRICE 380000
        PRICE 600000
        PRICE 420000
        PRICE 700000
        PRICE 650000
        PRICE 800000
        PRICE 750000
        PRICE 500000
        PRICE 650000
        PRICE 550000
        PRICE 750000
        PRICE 950000
        PRICE 500000
        PRICE 120000                            ; kantina
        PRICE 100000                            ; froutaki
        PRICE 140000                            ; video poker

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
.extra: sub GAME_COUNT                  ; kantina / froutaki / poker: bank &C4
        add a,a
        ld h,a
        ld l,0
        ld de,GFX_ITEM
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
; price_now -- A = item -> DE = its price today (games older than four years
; go second-hand at half price). Clobbers A, BC, HL.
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
        cp GAME_COUNT
        jr nc,.new
        call item_age
        cp AGE_SECONDHAND
        jr c,.new
        ld hl,price_buf
        call half32
.new:   ld de,price_buf
        ret

; repair_unit -- A = item -> DE = repair cost per 1% of wear (base price / 200)
repair_unit:
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,item_price
        add hl,de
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
        cp GAME_COUNT
        ld a,b
        ret nc                          ; not a game: fixed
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
        call item_age
        ld c,0                          ; years past their best
        cp 12
        jr c,.done
        inc c
        cp 36
        jr c,.done
        inc c
        cp 60
        jr c,.done
        inc c
        cp 96
        jr c,.done
        inc c
.done:  ld a,b
        sub c
        jr z,.one
        ret nc
.one:   ld a,1
        ret
