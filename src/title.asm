; =============================================================================
; title.asm -- title page, disc pages, saving and loading (high RAM)
; =============================================================================

SAVE_MAGIC_0    equ 85              ; "UFA" + version
SAVE_MAGIC_1    equ 70
SAVE_MAGIC_2    equ 65
SAVE_VERSION    equ 7               ; bump when the save block changes

; -----------------------------------------------------------------------------
; page_start -- begin a full Mode 1 page in the back buffer
; page_show  -- show it (whole frame Mode 1)
; -----------------------------------------------------------------------------
page_start:
        xor a
        ld (text_top),a
        jp cls_back
page_show:
        ld a,1
        ld (full_hud),a
        jp scr_flip

; centre -- A = string id, E = row: print it centred in pen (already set)
centre:
        push de
        call get_str
        pop de
        push hl
        ld b,0
.n:     ld a,(hl)
        or a
        jr z,.c
        inc hl
        inc b
        jr .n
.c:     ld a,40
        sub b
        srl a
        ld d,a
        pop hl
        jp print_text

; -----------------------------------------------------------------------------
; title_page -- A = 0 new game, 1 load a saved one. B = message id to show
; (NO_MSG for none).
; -----------------------------------------------------------------------------
title_page:
        ld a,b
        ld (title_msg),a
        ld a,1
        ld (in_title),a
.draw:  xor a                           ; the split screen: picture above,
        ld (full_hud),a                 ; text in the Mode 1 strip below
        ld a,HUD_ROW
        ld (text_top),a
        ld b,2                          ; the same page into both buffers
.both:  push bc
        call splash_blit
        call hud_clear
        ld a,(title_msg)                ; row 0: the subtitle, or a message
        cp NO_MSG                       ; (no saved game) in its place
        jr z,.sub
        push af
        ld a,1
        call set_pen
        pop af
        jr .row0
.sub:   ld a,2
        call set_pen
        ld a,STR_T_SUB
.row0:  ld e,0
        call centre
        ld a,1                          ; row 4: the signature
        call set_pen
        ld a,STR_T_SIGN
        ld e,4
        call centre
        ld a,3
        call set_pen
        ld a,STR_T_NEW
        ld de,4*256+1
        call print_id
        ld a,STR_T_LOAD
        ld de,4*256+2
        call print_id
        ld a,STR_T_LANG
        ld de,4*256+3
        call print_id
        ld a,STR_T_MUSIC
        ld de,22*256+3
        call print_id
        call scr_flip
        pop bc
        djnz .both
.wait:  call wait_frame
        call input_update
        ld a,(act4_edge)                ; M: radio
        and ACT4_MUSIC
        call nz,music_toggle
        ld a,(act2_edge)
        bit 0,a
        ld a,0
        jr nz,.go                       ; 1: new game
        ld a,(act2_edge)
        bit 1,a
        ld a,1
        jr nz,.go                       ; 2: load
        ld a,(act_edge)
        and ACT_LANG
        jr z,.wait
        ld a,(language)
        xor 1
        ld (language),a
        jp .draw
.go:    push af
        xor a
        ld (in_title),a
        pop af
        ret

; -----------------------------------------------------------------------------
; disk_page -- A = message: show it on screen A, ready for fw_run (which
; overwrites screen B)
; -----------------------------------------------------------------------------
disk_page:
        push af
        ld a,SCREEN_A
        ld (back_hi),a
        call page_start
        ld a,1
        call set_pen
        pop af
        ld e,12
        call centre
        ld a,1
        ld (full_hud),a
        ld a,SCREEN_A
        call crtc_set_start
        call wait_frame
        jp wait_frame

; after_disk -- screen A is on show; draw into B from now on
after_disk:
        ld a,SCREEN_B
        ld (back_hi),a
        xor a
        ld (erase_cnt),a
        ld (erase_cnt+1),a
        ret

; -----------------------------------------------------------------------------
; enter_shop -- back to the split screen with the shop on view (prep)
; -----------------------------------------------------------------------------
enter_shop:
        ld a,HUD_ROW
        ld (text_top),a
        ld a,1
        ld (full_hud_off),a             ; the split returns with the next flip
        xor a
        ld (erase_cnt),a
        ld (erase_cnt+1),a
        call render_all
        jp hud_changed

; -----------------------------------------------------------------------------
; save_game -- W in the prep phase
; -----------------------------------------------------------------------------
save_game:
        ld a,STR_T_SAVING
        call disk_page
        ld a,SAVE_MAGIC_0
        ld (save_start),a
        ld a,SAVE_MAGIC_1
        ld (save_start+1),a
        ld a,SAVE_MAGIC_2
        ld (save_start+2),a
        ld a,SAVE_VERSION
        ld (save_start+3),a
        ld hl,save_start
        ld de,FW_DATA
        ld bc,SAVE_LEN
        ldir
        call disk_save
        push af
        call after_disk
        call enter_shop
        pop af
        ld a,STR_MSG_SAVED
        jp c,set_msg
        ld a,STR_MSG_DISKERR
        jp set_msg

; -----------------------------------------------------------------------------
; load_game -- from the title page. Carry set if a game was loaded.
; -----------------------------------------------------------------------------
load_game:
        ld a,STR_T_LOADING
        call disk_page
        call disk_load
        push af
        call after_disk
        pop af
        ret nc
        ld hl,FW_DATA                   ; ours, and this version?
        ld a,(hl)
        cp SAVE_MAGIC_0
        jr nz,.bad
        inc hl
        ld a,(hl)
        cp SAVE_MAGIC_1
        jr nz,.bad
        inc hl
        ld a,(hl)
        cp SAVE_MAGIC_2
        jr nz,.bad
        inc hl
        ld a,(hl)
        cp SAVE_VERSION
        jr nz,.bad
        ld hl,FW_DATA
        ld de,save_start
        ld bc,SAVE_LEN
        ldir
        scf
        ret
.bad:   or a
        ret
