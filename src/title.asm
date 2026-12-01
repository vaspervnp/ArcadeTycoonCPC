; =============================================================================
; title.asm -- title page, disc pages, saving and loading (high RAM)
; =============================================================================

SAVE_MAGIC_0    equ 85              ; "UFA" + version
SAVE_MAGIC_1    equ 70
SAVE_MAGIC_2    equ 65
SAVE_VERSION    equ 11               ; bump when the save block changes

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
        ld b,0
; centre_row -- the same for row B of a page of text
centre_row:
        push de
        call get_row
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
        ld a,(act4_edge)                ; f1: the help page
        and ACT4_HELP
        jr z,.nohelp
        call help_screen
        jp .draw
.nohelp:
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
; starter_page -- New game: choose three of the four 1982 cabinets. They go
; in at fixed places and are paid for from the starting cash.
; -----------------------------------------------------------------------------
STARTERS        equ 4
ST_ROW          equ 6               ; first row of the list, 3 rows each

starter_cells:                          ; where each one is installed (room 1,
        db 5*ROOM_W+3, 5*ROOM_W+5, 7*ROOM_W+3, 7*ROOM_W+5   ; column 4 kept free)

starter_page:
        ld a,%0111                      ; the first three, as a start
        ld (starter_set),a
        ld a,1
        ld (in_starter),a
.draw:  call draw_starters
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
        ld a,(act2_edge)                ; 1-4: toggle
        and ACT2_SELS
        jr z,.nosel
        ld hl,starter_set
        xor (hl)
        ld (hl),a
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
        call starters_n
        cp 3
        jr nz,.w
        ; install them
        ld c,0
.inst:  ld a,(starter_set)
        ld b,c
        inc b
.bit:   rrca
        djnz .bit
        jr nc,.next
        push bc
        ld hl,starter_cells
        ld e,c
        ld d,0
        add hl,de
        ld e,(hl)
        ld hl,obj_map
        add hl,de
        ld a,c
        inc a
        ld (hl),a                       ; item c (0-3) + 1
        ld hl,cond_map
        add hl,de
        ld (hl),COND_NEW
        ld a,c
        call price_now
        ld hl,money
        call sub32
        pop bc
.next:  inc c
        ld a,c
        cp STARTERS
        jr nz,.inst
        xor a
        ld (in_starter),a
        ret

; starters_n -- A = how many are chosen
starters_n:
        ld a,(starter_set)
        ld b,STARTERS
        ld c,0
.l:     rrca
        jr nc,.n
        inc c
.n:     djnz .l
        ld a,c
        ret

draw_starters:
        xor a
        ld (text_top),a
        call cls_back
        ld a,1
        call set_pen
        ld a,STR_ST_TITLE
        ld e,2
        call centre
        ld c,0
.it:    push bc
        ld a,(starter_set)              ; chosen: yellow, else cyan
        ld b,c
        inc b
.b:     rrca
        djnz .b
        ld a,1
        jr c,.p
        ld a,3
.p:     call set_pen
        pop bc
        push bc
        ld a,c                          ; row = ST_ROW + 3 * n
        add a,a
        add a,c
        add a,ST_ROW
        ld (st_line),a
        ld a,c                          ; "1" .. "4"
        add a,'1'
        ld (numbuf),a
        xor a
        ld (numbuf+1),a
        ld hl,numbuf
        ld a,(st_line)
        ld e,a
        ld d,0
        call print_text
        pop bc
        push bc
        ld a,(st_line)                   ; the name
        ld e,a
        ld a,c
        add a,STR_GAME0
        ld d,3
        call print_id
        pop bc
        push bc
        ld a,c
        call price_now
        ex de,hl
        call fmt_money
        ld a,(st_line)
        ld e,a
        ld d,38
        call print_right
        ld a,2
        call set_pen
        pop bc
        push bc
        ld a,(st_line)                   ; and its one-liner below
        inc a
        ld e,a
        ld a,c
        add a,STR_DESC0
        ld d,0                            ; (up to 40 wide)
        call print_id
        pop bc
        inc c
        ld a,c
        cp STARTERS
        jr nz,.it
        call starters_n
        cp 3
        ld a,STR_ST_HELP
        jr z,.h
        ld a,STR_ST_NEED
.h:     push af
        ld a,3
        call set_pen
        pop af
        ld e,21
        jp centre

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
