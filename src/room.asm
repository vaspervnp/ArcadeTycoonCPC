; =============================================================================
; room.asm -- Room 1 tile map, object map and the static-layer renderer
;
; The room is ROOM_W x ROOM_H cells of 16x16 Mode 0 pixels (160x160 = the whole
; playfield). The *static layer* (tiles + cabinets + cashier) is rendered into
; RAM bank &C6 with the same layout as the screen; anything that moves (the
; cursor now, customers in Milestone 3) is drawn on top of the back buffer and
; erased by copying the static layer back over it.
; =============================================================================

; tile ids (order of assets/tiles.png)
T_FLOOR_A       equ 0
T_FLOOR_B       equ 1
T_WALL          equ 2
T_NEON_PINK     equ 3
T_NEON_CYAN     equ 4
T_POSTER        equ 5
T_WALL_LOW      equ 6
T_SIDE_L        equ 7
T_SIDE_R        equ 8
T_FRONT         equ 9
T_DOOR          equ 10
T_COUNTER_L     equ 11
T_COUNTER_R     equ 12

; object codes
OBJ_NONE        equ 0           ; 1..4 = cabinet type + 1
OBJ_CABINET_MAX equ GFX_CABINET_COUNT
OBJ_WALKWAY     equ #80         ; keep clear: queue / entrance (customers walk here)
OBJ_CASHIER     equ #81         ; staff sprite, blocked
OBJ_STAFF       equ #82         ; staff only, blocked

; Room 1, 1982: a narrow shop near Kamara. Floor cells (0/1) are filled with a
; checkerboard at init; everything else is fixed.
FLR equ #FF  ; placeholder: checkerboard floor
room1_tiles:
        db T_SIDE_L, T_NEON_PINK, T_WALL, T_POSTER, T_WALL, T_WALL, T_POSTER, T_WALL, T_NEON_CYAN, T_SIDE_R
        db T_SIDE_L, T_WALL_LOW,  T_WALL_LOW, T_WALL_LOW, T_WALL_LOW, T_WALL_LOW, T_WALL_LOW, T_WALL_LOW, T_WALL_LOW, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, T_COUNTER_L, T_COUNTER_R, FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_FRONT, T_FRONT, T_FRONT, T_FRONT, T_DOOR, T_DOOR, T_FRONT, T_FRONT, T_FRONT, T_FRONT

; fixed objects: column, row, code
room1_objects:
        db 1,6, OBJ_CASHIER     ; cashier behind the counter
        db 2,6, OBJ_STAFF       ; space behind the counter
        db 1,8, OBJ_WALKWAY     ; token queue in front of the counter
        db 2,8, OBJ_WALKWAY
        db 4,8, OBJ_WALKWAY     ; inside the entrance
        db 5,8, OBJ_WALKWAY
        db #FF

; -----------------------------------------------------------------------------
; room_init -- build room_map / obj_map for Room 1
; -----------------------------------------------------------------------------
room_init:
        ld hl,room1_tiles
        ld de,room_map
        ld bc,ROOM_W*ROOM_H
        ldir
        ld hl,room_map                  ; checkerboard the floor
        ld e,0                          ; row
.row:   ld d,0                          ; column
.col:   ld a,(hl)
        cp FLR
        jr nz,.keep
        ld a,d
        add a,e
        and 1                           ; T_FLOOR_A / T_FLOOR_B
        ld (hl),a
.keep:  inc hl
        inc d
        ld a,d
        cp ROOM_W
        jr nz,.col
        inc e
        ld a,e
        cp ROOM_H
        jr nz,.row

        ld hl,room1_objects             ; obj_map is already zero
.obj:   ld a,(hl)
        cp #FF
        ret z
        ld d,a
        inc hl
        ld e,(hl)
        inc hl
        push hl
        call map_index
        ld bc,obj_map
        add hl,bc
        ex de,hl
        pop hl
        ld a,(hl)
        ld (de),a
        inc hl
        jr .obj

; -----------------------------------------------------------------------------
; map_index -- D = column, E = row -> HL = row*ROOM_W + column. Clobbers A.
; -----------------------------------------------------------------------------
map_index:
        ld a,e
        add a,a
        add a,a
        add a,e
        add a,a                         ; row * 10
        add a,d
        ld l,a
        ld h,0
        ret

; -----------------------------------------------------------------------------
; cell_free -- D,E = cell. Z set if a cabinet may be placed there.
; -----------------------------------------------------------------------------
cell_free:
        call map_index
        push hl
        ld bc,room_map
        add hl,bc
        ld a,(hl)
        pop hl
        cp T_FLOOR_B+1                  ; floor tiles only
        jr nc,.no
        ld bc,obj_map
        add hl,bc
        ld a,(hl)
        or a
        ret                             ; Z if empty
.no:    or 1                            ; NZ
        ret

; -----------------------------------------------------------------------------
; render_all -- whole static layer into bank &C6, all columns marked dirty
; -----------------------------------------------------------------------------
render_all:
        xor a
.l:     push af
        call render_column
        pop af
        inc a
        cp ROOM_W
        jr nz,.l
        ret

; -----------------------------------------------------------------------------
; render_column -- A = column: redraw its tiles and objects into &C6 and mark
; the column dirty in both screen buffers. Leaves RAM_MAIN paged in.
; -----------------------------------------------------------------------------
render_column:
        ld (rc_col),a
        ld e,a
        ld d,0
        ld hl,col_dirty
        add hl,de
        ld (hl),3                       ; both buffers need the new pixels

        RAMCFG RAM_BG
        ld e,0                          ; tiles, top to bottom
.tile:  ld a,(rc_col)
        ld d,a
        push de
        call map_index
        ld bc,room_map
        add hl,bc
        ld a,(hl)                       ; tile id * 128 -> source
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,tiles_gfx
        add hl,bc
        push hl
        call cell_offset
        ld a,h
        or #40
        ld h,a
        pop de
        call blit_tile
        pop de
        inc e
        ld a,e
        cp ROOM_H
        jr nz,.tile

        ld e,0                          ; objects, top to bottom (painter's order)
.obj:   ld a,(rc_col)
        ld d,a
        push de
        call map_index
        ld bc,obj_map
        add hl,bc
        ld a,(hl)
        or a
        jr z,.next
        cp OBJ_CASHIER
        jr z,.cashier
        cp OBJ_CABINET_MAX+1
        jr nc,.next
        ; cabinet: 16x32, its top half overlaps the cell above
        dec a
        ld hl,GFX_CABINET
        ld bc,GFX_CABINET_SIZE
        call stage_sprite
        pop de
        push de
        dec e
        call cell_offset
        ld a,h
        or #40
        ld h,a
        ld de,stage_buf
        ld b,GFX_CABINET_H
        ld c,GFX_CABINET_W
        call blit_masked
        pop de                          ; broken? stick the sign on it
        push de
        call map_index
        ld bc,cond_map
        add hl,bc
        ld a,(hl)
        or a
        jr nz,.next
        ld hl,GFX_SIGN
        ld bc,GFX_SIGN_SIZE
        call stage_sprite
        pop de
        push de
        dec e
        call sign_offset
        ld a,h
        or #40
        ld h,a
        ld de,stage_buf
        ld b,GFX_SIGN_H
        ld c,GFX_SIGN_W
        call blit_masked
        jr .next
.cashier:
        xor a
        ld hl,GFX_PERSON
        ld bc,GFX_PERSON_SIZE
        call stage_sprite
        pop de
        push de
        call cell_offset
        inc hl                          ; centre the 4-byte sprite in the cell
        inc hl
        ld a,h
        or #40
        ld h,a
        ld de,stage_buf
        ld b,GFX_PERSON_H
        ld c,GFX_PERSON_W
        call blit_masked
.next:  pop de
        inc e
        ld a,e
        cp ROOM_H
        jp nz,.obj
        RAMCFG RAM_MAIN
        ret

; -----------------------------------------------------------------------------
; stage_sprite -- copy sprite A of a sheet from the sprite bank into stage_buf
; (the sprite bank and the background bank share the &4000 window).
; HL = sheet address, BC = sprite size. Leaves RAM_BG paged in.
; -----------------------------------------------------------------------------
stage_sprite:
        or a
        jr z,.go
.mul:   add hl,bc
        dec a
        jr nz,.mul
.go:    push bc
        RAMCFG RAM_SPRITES
        pop bc
        ld de,stage_buf
        ldir
        RAMCFG RAM_BG
        ret

; -----------------------------------------------------------------------------
; room_obj_ptr -- HL = &obj_map[cursor cell]
; -----------------------------------------------------------------------------
room_obj_ptr:
        ld a,(cur_x)
        ld d,a
        ld a,(cur_y)
        ld e,a
        call map_index
        ld bc,obj_map
        add hl,bc
        ret
