; =============================================================================
; keyboard.asm -- direct keyboard/joystick scan (firmware is off) and mapping
; to game actions with auto-repeat for the cursor.
;
; The CPC joystick port is wired into keyboard matrix line 9, so "joystick
; support" is just more entries in the key table below.
; =============================================================================

ACT_UP          equ %00000001
ACT_DOWN        equ %00000010
ACT_LEFT        equ %00000100
ACT_RIGHT       equ %00001000
ACT_PLACE       equ %00010000
ACT_SELL        equ %00100000
ACT_NEXT        equ %01000000
ACT_LANG        equ %10000000
ACT_DIRS        equ %00001111

; second action byte
ACT2_SEL1       equ %00000001       ; 1-4: pick a machine directly
ACT2_SEL2       equ %00000010
ACT2_SEL3       equ %00000100
ACT2_SEL4       equ %00001000
ACT2_SELS       equ %00001111
ACT2_OPEN       equ %00010000       ; S: open the shop
ACT2_REPAIR     equ %00100000       ; R: repair the machine under the cursor
ACT2_PRICE_DN   equ %01000000       ; , : token price -5
ACT2_PRICE_UP   equ %10000000       ; . : token price +5

; third action byte
ACT3_VIEW       equ %00000001       ; V: look at the other floor
ACT3_DIG        equ %00000010       ; U: dig the basement
ACT3_ELEC       equ %00000100       ; E: hire / fire the electrician
ACT3_GUARD      equ %00001000       ; G: hire / fire the guard
ACT3_LOOKOUT    equ %00010000       ; T: hire / fire the lookout
ACT3_FRAPPE     equ %00100000       ; F: order frappe
ACT3_B          equ %01000000       ; B: order bougatsa / pay a fakelaki
ACT3_HIDE       equ %10000000       ; H: hide the machines (raid)

; fourth action byte
ACT4_SAVE       equ %00000001       ; W: save the game
ACT4_MUSIC      equ %00000010       ; M: radio on / off
ACT4_EXPAND     equ %00000100       ; X: knock down a wall
ACT4_TOAST      equ %00001000       ; K: order toast
ACT4_JUICE      equ %00010000       ; J: order Amita Motion
ACT4_DECOR      equ %00100000       ; D: decor and amenities
ACT4_CASHIER    equ %01000000       ; C: a second cashier
ACT4_HELP       equ %10000000       ; f1: the help page, from any screen
ACT5_MENU       equ %00000001       ; RETURN / ENTER: the menu, and its choice
ACT5_ESC        equ %00000010       ; ESC: out of the menu
ACT_BYTES       equ 5

REPEAT_DELAY    equ 8           ; loop iterations before auto-repeat starts
REPEAT_RATE     equ 3

; -----------------------------------------------------------------------------
; kbd_scan -- read the 10 matrix lines into kbd_matrix (1 = pressed)
; -----------------------------------------------------------------------------
kbd_scan:
        ld a,i                          ; IFF2 -> parity: were interrupts on?
        push af
        di                              ; the interrupt writes the PSG too
        ld bc,#F40E                     ; PPI A = PSG register 14 (keyboard port)
        out (c),c
        ld bc,#F6C0                     ; PSG: latch register
        out (c),c
        ld bc,#F600                     ; PSG: inactive
        out (c),c
        ld bc,#F792                     ; PPI A = input
        out (c),c
        ld hl,kbd_matrix
        ld e,#40                        ; PSG read + line 0
.line:  ld b,PPI_C
        out (c),e
        ld b,PPI_A
        in a,(c)
        cpl
        ld (hl),a
        inc hl
        inc e
        ld a,e
        cp #4A
        jr nz,.line
        ld bc,#F782                     ; PPI A = output again
        out (c),c
        ld bc,#F600
        out (c),c
        pop af
        ret po
        ei
        ret

; key table: matrix line, bit mask, action byte index (0/1), action bit
key_table:
        db 0,%00000001, 0,ACT_UP        ; cursor up
        db 9,%00000001, 0,ACT_UP        ; joystick up
        db 8,%00001000, 0,ACT_UP        ; Q
        db 0,%00000100, 0,ACT_DOWN      ; cursor down
        db 9,%00000010, 0,ACT_DOWN      ; joystick down
        db 8,%00100000, 0,ACT_DOWN      ; A
        db 1,%00000001, 0,ACT_LEFT      ; cursor left
        db 9,%00000100, 0,ACT_LEFT      ; joystick left
        db 4,%00000100, 0,ACT_LEFT      ; O
        db 0,%00000010, 0,ACT_RIGHT     ; cursor right
        db 9,%00001000, 0,ACT_RIGHT     ; joystick right
        db 3,%00001000, 0,ACT_RIGHT     ; P
        db 5,%10000000, 0,ACT_PLACE     ; SPACE
        db 9,%00100000, 0,ACT_PLACE     ; fire 1
        db 1,%00000010, 0,ACT_PLACE     ; COPY
        db 9,%10000000, 0,ACT_SELL      ; DEL
        db 2,%00000001, 0,ACT_SELL      ; CLR
        db 8,%00010000, 0,ACT_NEXT      ; TAB
        db 9,%00010000, 0,ACT_NEXT      ; fire 2
        db 4,%00010000, 0,ACT_LANG      ; L
        db 8,%00000001, 1,ACT2_SEL1     ; 1
        db 8,%00000010, 1,ACT2_SEL2     ; 2
        db 7,%00000010, 1,ACT2_SEL3     ; 3
        db 7,%00000001, 1,ACT2_SEL4     ; 4
        db 7,%00010000, 1,ACT2_OPEN     ; S
        db 6,%00000100, 1,ACT2_REPAIR   ; R
        db 4,%10000000, 1,ACT2_PRICE_DN ; ,
        db 3,%10000000, 1,ACT2_PRICE_UP ; .
        db 6,%10000000, 2,ACT3_VIEW     ; V
        db 5,%00000100, 2,ACT3_DIG      ; U
        db 7,%00000100, 2,ACT3_ELEC     ; E
        db 6,%00010000, 2,ACT3_GUARD    ; G
        db 6,%00001000, 2,ACT3_LOOKOUT  ; T
        db 6,%00100000, 2,ACT3_FRAPPE   ; F
        db 6,%01000000, 2,ACT3_B        ; B
        db 5,%00010000, 2,ACT3_HIDE     ; H
        db 7,%00001000, 3,ACT4_SAVE     ; W
        db 4,%01000000, 3,ACT4_MUSIC    ; M
        db 7,%10000000, 3,ACT4_EXPAND   ; X
        db 4,%00100000, 3,ACT4_TOAST    ; K
        db 5,%00100000, 3,ACT4_JUICE    ; J
        db 7,%00100000, 3,ACT4_DECOR    ; D
        db 7,%01000000, 3,ACT4_CASHIER  ; C
        db 1,%00100000, 3,ACT4_HELP     ; f1 (keypad 1)
        db 2,%00000100, 4,ACT5_MENU     ; RETURN
        db 0,%01000000, 4,ACT5_MENU     ; ENTER (keypad)
        db 8,%00000100, 4,ACT5_ESC      ; ESC
        db #FF

; -----------------------------------------------------------------------------
; input_update -- scan, map, edge-detect. Results in act_edge / act2_edge /
; act3_edge (newly pressed this pass; held directions auto-repeat).
; act_prev/act2_prev/act3_prev and act_edge/act2_edge/act3_edge are laid out
; as two 3-byte arrays (see vars.asm).
; -----------------------------------------------------------------------------
input_update:
        call kbd_scan
        ld hl,act_now
        ld b,ACT_BYTES
.clr:   ld (hl),0
        inc hl
        djnz .clr
        ld hl,key_table
.key:   ld a,(hl)
        cp #FF
        jr z,.mapped
        ld e,a
        ld d,0
        inc hl
        push hl
        ld hl,kbd_matrix
        add hl,de
        ld a,(hl)                       ; matrix line
        pop hl
        and (hl)                        ; key bit
        inc hl
        ld e,(hl)                       ; which byte
        inc hl
        jr z,.skip
        push hl
        ld a,(hl)
        ld hl,act_now
        add hl,de
        or (hl)
        ld (hl),a
        pop hl
.skip:  inc hl
        jr .key

.mapped:
        ld hl,act_now                   ; edge = now AND NOT prev; prev = now
        ld de,act_prev
        ld bc,act_edge
        ld a,ACT_BYTES
.e:     push af
        ld a,(de)
        cpl
        and (hl)
        ld (bc),a
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        inc bc
        pop af
        dec a
        jr nz,.e

        ld a,(act_now)                  ; auto-repeat for held directions
        and ACT_DIRS
        ret z
        ld c,a
        ld a,(act_edge)
        and ACT_DIRS
        jr z,.held
        ld a,REPEAT_DELAY
        ld (rep_timer),a
        ret
.held:  ld hl,rep_timer
        dec (hl)
        ret nz
        ld (hl),REPEAT_RATE
        ld a,(act_edge)
        or c
        ld (act_edge),a
        ret
