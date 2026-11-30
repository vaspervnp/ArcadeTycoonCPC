; =============================================================================
; draw.asm -- everything that draws with a bank paged into &4000 (low RAM)
;
; draw_frame pages the background bank (&C6) to erase, then the sprite banks
; (&C4 people/cursor/items, &C5 game cabinets) to draw. While a bank is in,
; nothing above &4000 in base RAM is visible, so this code, and every table
; it reads, has to live below &4000.
; =============================================================================

; pose by state: 0 standing, 1 walking, 2 back view (at a machine)
state_pose:
        db 0, 1, 0, 1, 0, 1, 2, 0, 1, 1, 0      ; CS_FREE .. CS_EAT
        db 0, 1, 2, 1                           ; ES_IDLE .. ES_HOME

cust_ptrs:
        repeat N_ENT,ci
        dw cust_tab+(ci-1)*CU_SIZE
        rend

; -----------------------------------------------------------------------------
; cust_ptr -- A = entity index -> IX. Clobbers DE, HL.
; -----------------------------------------------------------------------------
cust_ptr:
        ld l,a
        ld h,0
        add hl,hl
        ld de,cust_ptrs
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        push hl
        pop ix
        ret

; =============================================================================
; frame drawing
; =============================================================================

; -----------------------------------------------------------------------------
; erase_base -- HL = &erase_cnt[back buffer], DE = its rectangle table
; -----------------------------------------------------------------------------
erase_base:
        ld a,(cur_bit)
        dec a
        ld e,a
        ld d,0
        ld hl,erase_cnt
        add hl,de
        or a
        ld de,erase_tab
        ret z
        ld de,erase_tab+ERASE_MAX*3
        ret

; -----------------------------------------------------------------------------
; erase_add -- remember HL = screen offset, C = width (16 lines) for erasing
; from this buffer next time. Preserves HL, BC.
; -----------------------------------------------------------------------------
erase_add:
        push hl
        push bc
        push hl
        call erase_base
        ld a,(hl)
        cp ERASE_MAX
        jr nc,.full
        inc (hl)
        ld l,a
        ld h,0
        ld b,h
        ld c,l
        add hl,hl
        add hl,bc                       ; * 3
        add hl,de
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        pop bc
        ld (hl),c
        pop hl
        ret
.full:  pop de
        pop bc
        pop hl
        ret

; -----------------------------------------------------------------------------
; erase_run -- restore every rectangle drawn into this buffer last time
; (RAM_BG paged in)
; -----------------------------------------------------------------------------
erase_run:
        call erase_base
        ld b,(hl)
        ld (hl),0
        ld a,b
        or a
        ret z
        ex de,hl
.l:     push bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        push hl
        ex de,hl
        ld b,TILE_H
        call restore_rect
        pop hl
        pop bc
        djnz .l
        ret

; -----------------------------------------------------------------------------
; draw_frame -- bring the back buffer up to date
; -----------------------------------------------------------------------------
draw_frame:
        call buf_bit
        ld (cur_bit),a

        RAMCFG RAM_BG
        call erase_run                  ; 1. cursor / walkers from last time

        ld hl,col_dirty                 ; 2. columns whose static layer changed
        ld d,0
.col:   ld a,(cur_bit)
        and (hl)
        jr z,.clean
        ld a,(cur_bit)
        cpl
        and (hl)
        ld (hl),a
        push hl
        push de
        ld a,d
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld b,PLAY_LINES
        ld c,TILE_BYTES_W
        call restore_rect
        pop de
        pop hl
.clean: inc hl
        inc d
        ld a,d
        cp ROOM_W
        jr nz,.col

        RAMCFG RAM_SPRITES              ; 3. moving things
        ld a,(phase)
        cp PH_OPEN
        jr z,.cust
        call draw_cursor
        jr .moved
.cust:  call draw_customers
.moved: RAMCFG RAM_MAIN

        ; 4. HUD: draw it into the first buffer that needs it, then copy
        ;    that into the other buffer on the next frame
        ld hl,hud_dirty
        ld a,(cur_bit)
        and (hl)
        ret z
        ld a,(cur_bit)
        cpl
        and (hl)
        ld (hl),a
        jp nz,hud_draw                  ; other buffer still stale: draw here
        jp hud_copy                     ; other buffer is up to date: copy it

; -----------------------------------------------------------------------------
; draw_cursor -- green on a free floor cell, red otherwise (RAM_SPRITES in)
; -----------------------------------------------------------------------------
; -----------------------------------------------------------------------------
; splash_blit -- the title picture (SPLASH.BIN in bank &C6: 160 screen lines
; of 80 bytes) into the playfield of the back buffer
; -----------------------------------------------------------------------------
splash_blit:
        RAMCFG RAM_BG
        ld hl,SPLASH_ADDR
        ld a,(back_hi)
        ld d,a
        ld e,0
        ld b,PLAY_LINES
.l:     push bc
        push de
        ld bc,SCR_BYTES
        ldir
        ex (sp),hl                      ; HL = this line, (sp) = source
        call next_line
        ex de,hl
        pop hl
        pop bc
        djnz .l
        RAMCFG RAM_MAIN
        ret

; cursor_cell -- DE = cursor (x,y) on the floor in view, HL = its world index
; (low RAM: draw_cursor runs with the sprite bank paged in)
cursor_cell:
        ld a,(cur_x)
        ld d,a
        ld a,(cur_y)
        ld e,a
        call view_row
        jp map_index

draw_cursor:
        call cursor_cell
        push de
        call cell_free
        ld hl,GFX_CURSOR
        jr z,.ok
        ld hl,GFX_CURSOR+GFX_CURSOR_SIZE
.ok:    pop de
        push hl
        call cell_offset
        ld c,GFX_CURSOR_W
        call erase_add
        ld a,(back_hi)
        or h
        ld h,a
        pop de
        ld b,GFX_CURSOR_H
        ld c,GFX_CURSOR_W
        jp blit_masked

; =============================================================================
; drawing (RAM_SPRITES paged in, back buffer target)
; =============================================================================

; -----------------------------------------------------------------------------
; draw_customers -- every walker on the floor in view, back to front, with
; cabinet occlusion
; -----------------------------------------------------------------------------
draw_customers:
        ld hl,sort_buf                  ; (top line, index) pairs
        ld ix,cust_tab
        ld bc,N_ENT*256
.c:     ld a,(ix+CU_STATE)
        or a
        jr z,.n
        ld a,(ix+CU_CY)                 ; on the floor we are looking at?
        cp ROOM_H
        ld a,0
        jr c,.fl
        inc a
.fl:    push hl
        ld hl,view
        cp (hl)
        pop hl
        jr nz,.n
        ld a,(ix+CU_PY)
        ld (hl),a
        inc hl
        ld a,(ix+CU_IDX)
        ld (hl),a
        inc hl
        inc c
.n:     ld de,CU_SIZE
        add ix,de
        djnz .c
        ld a,c
        or a
        ret z
        ld (sort_n),a
        call sort_pairs
        ld hl,sort_buf+1
        ld a,(sort_n)
        ld b,a
.d:     push bc
        push hl
        ld a,(hl)
        call cust_ptr
        call cust_draw
        pop hl
        inc hl
        inc hl
        pop bc
        djnz .d
        ret

; sort_pairs -- bubble sort sort_buf by the first byte of each pair
sort_pairs:
        ld a,(sort_n)
        cp 2
        ret c
.pass:  ld a,(sort_n)
        dec a
        ld b,a
        ld hl,sort_buf
        ld c,0
.cmp:   ld a,(hl)
        inc hl
        inc hl
        cp (hl)
        jr c,.next
        jr z,.next
        ld d,(hl)                       ; swap the two pairs
        ld (hl),a
        dec hl
        dec hl
        ld (hl),d
        inc hl
        ld a,(hl)
        inc hl
        inc hl
        ld e,(hl)
        ld (hl),a
        dec hl
        dec hl
        ld (hl),e
        inc hl
        ld c,1
.next:  djnz .cmp
        ld a,c
        or a
        jr nz,.pass
        ret

; -----------------------------------------------------------------------------
; cust_draw -- the walker at IX
; -----------------------------------------------------------------------------
cust_draw:
        ld a,(ix+CU_STATE)
        ld hl,state_pose
        call item_byte                  ; (any byte table will do)
        ld b,a
        cp 1
        jr nz,.frame
        ld b,0                          ; walking: alternate the two frames
        ld a,(ix+CU_ANIM)
        and 4
        jr z,.frame
        inc b
.frame: ld a,(ix+CU_TYPE)
        ld c,a
        add a,a
        add a,c
        add a,b
        inc a                           ; sprite 0 is the cashier
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl                       ; * 128
        ld de,GFX_PERSON
        add hl,de
        push hl
        ld a,(ix+CU_PY)
        ld c,(ix+CU_PX)
        call scr_offset
        ld c,GFX_PERSON_W
        call erase_add
        ld a,(back_hi)
        or h
        ld h,a
        pop de
        ld b,GFX_PERSON_H
        ld c,GFX_PERSON_W
        call blit_masked

        ; a cabinet whose footprint is just below the feet stands in front:
        ; draw it again over the walker
        ld a,(ix+CU_PY)
        add a,GFX_PERSON_H+TILE_H-1
        rrca
        rrca
        rrca
        rrca
        and #0F                         ; row of that footprint
        cp ROOM_H
        ret nc
        ld e,a
        ld a,(ix+CU_PX)
        rrca
        rrca
        rrca
        and #1F
        ld d,a
        push de
        call occlude
        pop de
        ld a,(ix+CU_PX)
        add a,GFX_PERSON_W-1
        rrca
        rrca
        rrca
        and #1F
        cp d
        ret z
        ld d,a
        ; fall through

; -----------------------------------------------------------------------------
; occlude -- D,E = cell on the floor in view: if it holds an item, draw it
; (and its out-of-order sign) directly into the back buffer
; -----------------------------------------------------------------------------
occlude:
        push de
        call view_row
        call map_index
        pop de
        push hl
        ld bc,obj_map
        add hl,bc
        ld a,(hl)
        pop hl
        call obj_item
        ret c
        ld (occ_type),a
        ld bc,cond_map
        add hl,bc
        ld a,(hl)
        ld (occ_cond),a
        dec e                           ; sprite starts one cell up
        push de
        call cell_offset
        ld a,(back_hi)
        or h
        ld h,a
        push hl
        ld a,(occ_type)
        call item_sprite                ; C = its bank, HL = address
        ld b,#7F
        out (c),c
        ex de,hl
        pop hl
        ld b,GFX_GAME_H
        ld c,GFX_GAME_W
        call blit_masked
        RAMCFG RAM_SPRITES              ; people (and the sign) again
        pop de
        ld a,(occ_cond)
        or a
        ret nz
        call sign_offset
        ld a,(back_hi)
        or h
        ld h,a
        ld de,GFX_SIGN
        ld b,GFX_SIGN_H
        ld c,GFX_SIGN_W
        jp blit_masked

; sign_offset -- D,E = cell where an item sprite starts (row on its floor)
; -> HL = offset of its out-of-order sign (over the screen)
sign_offset:
        ld a,d
        add a,a
        add a,a
        add a,a
        add a,2
        ld c,a
        ld a,e
        cp ROOM_H
        jr c,.r
        sub ROOM_H
.r:     add a,a
        add a,a
        add a,a
        add a,a
        add a,8
        jp scr_offset
