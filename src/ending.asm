; =============================================================================
; ending.asm -- July 2002: Law 3037/2002 bans electronic games (high RAM)
;
; After the July 2002 report the shop closes for good. A page sums up twenty
; years (cash at the start and now, in euros, visitors, and what the papers
; call you), then the title picture comes back from the disc with THE END,
; and SPACE starts over at the title page.
; =============================================================================

; fortune (whole euros) needed for each title, RANK1..RANK4
rank_tab:
        dw 2000, 0
        dw 100000 & #FFFF, 100000 >> 16
        dw 500000 & #FFFF, 500000 >> 16
        dw 2000000 & #FFFF, 2000000 >> 16

ending:
        ld a,SONG_ENDING
        call music_play
        xor a
        ld (alarm),a
        ld (fast),a
        ld hl,money                     ; the fortune, in euros -> rank
        call to_cents
        ld hl,conv
        ld c,100
        call div32_8
        ld hl,rank_tab
        ld b,STR_RANK0
.rk:    push bc
        push hl
        ld de,conv
        call cmp32
        pop hl
        pop bc
        jr c,.rkd
        inc hl
        inc hl
        inc hl
        inc hl
        inc b
        ld a,b
        cp STR_RANK4
        jr nz,.rk
.rkd:   ld a,b
        ld (end_rank),a

.page:  call draw_ending
        ld a,1
        ld (full_hud),a
        call scr_flip
.w:     call wait_frame
        call input_update
        ld a,(act_edge)
        and ACT_PLACE
        jr nz,.pic
        ld a,(act_edge)
        and ACT_LANG
        jr z,.w
        ld a,(language)
        xor 1
        ld (language),a
        jr .page

.pic:   ld a,STR_T_LOADING              ; the shop drew over the picture
        call disk_page
        call disk_load_splash
        call after_disk
.fin:   xor a
        ld (full_hud),a
        ld a,HUD_ROW
        ld (text_top),a
        ld b,2
.both:  push bc
        call splash_blit
        call hud_clear
        ld a,1
        call set_pen
        ld a,STR_END_THEEND
        ld e,0
        call centre
        ld a,2
        call set_pen
        ld a,STR_END_RATING
        ld e,2
        call centre
        ld a,1
        call set_pen
        ld a,(end_rank)
        ld e,3
        call centre
        ld a,3
        call set_pen
        ld a,STR_PRESS_SPACE
        ld e,4
        call centre
        call scr_flip
        pop bc
        djnz .both
.w2:    call wait_frame
        call input_update
        ld a,(act4_edge)
        and ACT4_MUSIC
        call nz,music_toggle
        ld a,(act_edge)
        and ACT_PLACE
        jr nz,.again
        ld a,(act_edge)
        and ACT_LANG
        jr z,.w2
        ld a,(language)
        xor 1
        ld (language),a
        jr .fin
.again: ld sp,STACK_TOP                 ; a new game from the title page
        jp game_main

; -----------------------------------------------------------------------------
; draw_ending -- the summing-up page (full Mode 1) into the back buffer
; -----------------------------------------------------------------------------
draw_ending:
        xor a
        ld (text_top),a
        call cls_back
        ld a,1
        call set_pen
        ld a,STR_END_TITLE
        ld e,2
        call centre
        ld a,2
        call set_pen
        ld a,STR_END_L1
        ld e,4
        call centre
        ld a,STR_END_L2
        ld e,5
        call centre
        ld a,STR_END_L3
        ld e,6
        call centre

        ld a,3
        call set_pen
        ld a,STR_END_START
        ld de,REP_L*256+9
        call print_id
        ld hl,START_CASH & #FFFF
        ld (fmt_val),hl
        ld hl,START_CASH >> 16
        ld (fmt_val+2),hl
        ld hl,fmt_val
        call fmt_money
        ld de,REP_R*256+9
        call print_right

        ld a,STR_END_VISITS
        ld de,REP_L*256+11
        call print_id
        ld hl,tot_visitors
        ld de,numbuf
        ld a,'.'
        call fmt_u32
        ld hl,numbuf
        ld de,REP_R*256+11
        call print_right

        ld a,1
        call set_pen
        ld a,STR_END_FORTUNE
        ld de,REP_L*256+13
        call print_id
        ld hl,money
        call fmt_money
        ld de,REP_R*256+13
        call print_right

        ld a,2
        call set_pen
        ld a,STR_END_RATING
        ld e,16
        call centre
        ld a,1
        call set_pen
        ld a,(end_rank)
        ld e,18
        call centre
        ld a,3
        call set_pen
        ld a,STR_PRESS_SPACE
        ld e,22
        jp centre
