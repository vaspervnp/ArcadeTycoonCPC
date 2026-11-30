; =============================================================================
; items.asm -- everything you can put on the floor
;
; Item ids follow the order of assets/cabinets.png. The object map stores
; item id + 1. "Arcade" machines take tokens bought at the till; the kantina
; sells frappe and bougatsa; "gambling" machines (basement only) earn far more
; per play but make the police interested (heat).
; =============================================================================

ITEM_COUNT      equ 7
ITEM_KANTINA    equ 4

IK_ARCADE       equ 0
IK_KANTINA      equ 1
IK_GAMBLE       equ 2

;                Uzay Puck Gaid Galx Kant Frou Poker
item_kind:  db   0,   0,   0,   0,   1,   2,   2
item_floor: db   0,   0,   0,   0,   0,   1,   1         ; 1 = basement
item_pop:   db   6,   8,   7,   5,   0,   7,   5         ; out of 8
item_price:
        dw 180000 & #FFFF, 180000 >> 16 ; Uzay Marauders
        dw 220000 & #FFFF, 220000 >> 16 ; Puck-Makis
        dw 200000 & #FFFF, 200000 >> 16 ; Gaidaros Kong
        dw 160000 & #FFFF, 160000 >> 16 ; Galaxias '82
        dw 120000 & #FFFF, 120000 >> 16 ; Kantina
        dw 100000 & #FFFF, 100000 >> 16 ; Froutaki
        dw 140000 & #FFFF, 140000 >> 16 ; Video poker
; repair cost per 1% of wear (= price / 200: a dead machine costs half its price)
item_repair:
        dw 900, 1100, 1000, 800, 600, 500, 700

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
; price_ptr -- A = item -> DE = its 32-bit price. Clobbers HL.
; -----------------------------------------------------------------------------
price_ptr:
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,item_price
        add hl,de
        ex de,hl
        ret
