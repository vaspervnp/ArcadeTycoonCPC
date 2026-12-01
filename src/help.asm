; =============================================================================
; help.asm -- f1: every key on one page, from any screen (high RAM)
;
; Page 1 is the keys: one string with rows (STR_HELP_PAGE and its '+' rows in
; strings.txt): row 0 the title, then HELP_KEYS rows of keys, then the way
; on. In English there is a page 2, the Greek words in the game
; (STR_GLOSS_PAGE): SPACE turns to it from page 1. f1 closes the help from
; either page, SPACE from the last one. The caller redraws its own screen
; afterwards.
; =============================================================================

HELP_KEYS       equ 15              ; rows of keys
GLOSS_ROWS      equ 18              ; rows of Greek words
HELP_TOP        equ 3               ; screen row of the first row
HELP_FOOT       equ 22              ; screen row of the way on

; help_screen -- show the help until f1 (or SPACE on the last page); L and M
; work on it too
help_screen:
        ld a,1
        ld (in_help),a
        xor a
        ld (help_pg),a
.draw:  call draw_help
        ld a,1
        ld (full_hud),a
        call scr_flip
.w:     call wait_frame
        call input_update
        ld a,(act4_edge)
        and ACT4_MUSIC
        call nz,music_toggle
        ld a,(act_edge)
        and ACT_LANG
        jr z,.nl
        ld a,(language)
        xor 1
        ld (language),a
        xor a                           ; (the Greek words are English only)
        ld (help_pg),a
        jr .draw
.nl:    ld a,(act4_edge)
        and ACT4_HELP
        jr nz,.out
        ld a,(act_edge)
        and ACT_PLACE
        jr z,.w
        ld a,(help_pg)                  ; SPACE: page 2, in English
        or a
        jr nz,.out
        ld a,(language)
        or a
        jr nz,.out
        inc a
        ld (help_pg),a
        jr .draw
.out:   xor a
        ld (in_help),a
        ld hl,act_edge                  ; the key that closed the page must
        ld b,ACT_BYTES                  ; not do anything else
.c:     ld (hl),0
        inc hl
        djnz .c
        ret

; draw_help -- page help_pg (full Mode 1) into the back buffer
draw_help:
        ld a,(help_pg)
        or a
        ld a,STR_HELP_PAGE              ; the keys: a blank line after the first
        ld bc,HELP_KEYS*256+1
        jr z,.p
        ld a,STR_GLOSS_PAGE             ; the Greek words
        ld bc,GLOSS_ROWS*256+0
.p:     ld (hp_id),a
        ld (hp_gap),bc                  ; hp_gap = C, hp_rows = B
        xor a
        ld (text_top),a
        call cls_back
        ld a,1                          ; the title
        call set_pen
        ld a,(hp_id)
        ld b,0
        ld e,1
        call centre_row
        ld c,1
.row:   ld a,c                          ; the rows: two pens, row by row
        and 1
        inc a
        push bc
        call set_pen
        pop bc
        push bc
        ld b,c
        ld a,(hp_id)
        call get_row
        pop bc
        push bc
        ld a,(hp_gap)                   ; screen row: HELP_TOP-1 + n, and one
        or a                            ; more after the first if there is
        ld a,c                          ; a gap
        jr z,.ng
        cp 2
        ccf
.ng:    adc a,HELP_TOP-1
        ld e,a
        ld d,1
        call print_text
        pop bc
        inc c
        ld a,(hp_rows)
        inc a
        cp c
        jr nz,.row
        ld a,3                          ; and the way on
        call set_pen
        ld a,(hp_rows)
        inc a
        ld b,a
        ld a,(hp_id)
        ld e,HELP_FOOT
        jp centre_row
