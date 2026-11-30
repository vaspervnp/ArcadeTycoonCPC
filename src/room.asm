; =============================================================================
; room.asm -- the shop's two floors, objects and the static-layer renderer
;
; The world is WORLD = 200 cells: rows 0-9 are the ground floor, rows 10-19
; the secret basement, each 10x10 cells of 16x16 Mode 0 pixels (one cell row
; = 16 lines, a floor = the 160x160 playfield). A cell index is row*10+column
; across both floors, so one map, one BFS and one set of object arrays cover
; the whole shop; the stairs are the only link between the floors.
;
; The *static layer* (tiles, machines, standing staff) of the floor on view is
; rendered into RAM bank &C6 with the same layout as the screen; anything that
; moves is drawn over the back buffer and erased by copying the static layer
; back over it.
; =============================================================================

WORLD           equ ROOM_W*ROOM_H*2
FLOOR_ROWS      equ ROOM_H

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
T_STAIRS_DOWN   equ 13
T_CURTAIN       equ 14
T_BWALL         equ 15
T_BWALL_LOW     equ 16
T_BFLOOR_A      equ 17
T_BFLOOR_B      equ 18
T_BFRONT        equ 19
T_STAIRS_UP     equ 20

; per tile: 1 = customers may walk on it, 2 = ground floor build spot,
; 4 = basement build spot
tile_flags:
        db 1+2, 1+2, 0,0,0,0,0,0,0,0    ; floor A/B, walls...
        db 1, 0, 0, 1, 0                ; door, counter L/R, stairs down, curtain
        db 0, 0, 1+4, 1+4, 0, 1         ; basement walls, floor A/B, front, stairs up
TF_WALK         equ 1
TF_GROUND       equ 2
TF_BASEMENT     equ 4

; object codes
OBJ_NONE        equ 0           ; 1..ITEM_COUNT = item id + 1 (see items in game.asm)
OBJ_WALKWAY     equ #80         ; keep clear: customers walk here
OBJ_CASHIER     equ #81         ; staff sprites (blocked cells)
OBJ_STAFF       equ #82         ;   staff only, no sprite
OBJ_GUARD       equ #83
OBJ_LOOKOUT     equ #84

; fixed places (column, world row)
STAIRS_G_X      equ 8           ; stairs down, ground floor
STAIRS_G_Y      equ 2
STAIRS_B_X      equ 8           ; stairs up, basement (same spot, one floor down)
STAIRS_B_Y      equ 12
STAIRS_G        equ STAIRS_G_Y*ROOM_W+STAIRS_G_X
STAIRS_B        equ STAIRS_B_Y*ROOM_W+STAIRS_B_X
GUARD_POST      equ 2*ROOM_W+7  ; next to the stairs
LOOKOUT_POST    equ 9*ROOM_W+5  ; in the right-hand door, on the street
CASHIER2_POST   equ 6*ROOM_W+2  ; behind the counter, next to the first
ELEC_HOME_X     equ 3           ; the electrician's bench (in room 1)
ELEC_HOME_Y     equ 8

; The ground floor is four rooms. In 1982 the shop is room 1 (front left:
; door, counter, till); rooms 2-4 belong to the neighbours and show as brick
; wall until a wall is knocked down (X, knock_room). Each room is a block of
; cells: column from-to, row from-to. A room can be opened once it touches
; an open one: 2 and 3 touch room 1, room 4 (the back right corner, with
; the basement stairs) touches 2 and 3.
ROOMS           equ 4
room_blocks:
        db 1,5, 5,8                     ; 1: front left
        db 6,8, 5,8                     ; 2: front right
        db 1,5, 2,4                     ; 3: back left
        db 6,8, 2,4                     ; 4: back right
room_needs:                             ; open rooms (bits) any one of which
        db 0, %0001, %0001, %0110       ; must be open first

; Ground floor, 1982: a narrow shop near Kamara. FLR cells become a
; checkerboard of floor A/B (basement: BFLOOR A/B).
FLR equ #FF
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

; The basement, once dug.
basement_tiles:
        db T_SIDE_L, T_BWALL, T_BWALL, T_BWALL, T_BWALL, T_BWALL, T_BWALL, T_BWALL, T_BWALL, T_SIDE_R
        db T_SIDE_L, T_BWALL_LOW, T_BWALL_LOW, T_BWALL_LOW, T_BWALL_LOW, T_BWALL_LOW, T_BWALL_LOW, T_BWALL_LOW, T_BWALL_LOW, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_STAIRS_UP, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_SIDE_L, FLR,FLR,FLR,FLR,FLR,FLR,FLR,FLR, T_SIDE_R
        db T_BFRONT, T_BFRONT, T_BFRONT, T_BFRONT, T_BFRONT, T_BFRONT, T_BFRONT, T_BFRONT, T_BFRONT, T_BFRONT

; fixed objects: column, world row, code
room1_objects:
        db 1,6, OBJ_CASHIER     ; cashier behind the counter
        db 2,6, OBJ_STAFF       ; space behind the counter
        db 1,8, OBJ_WALKWAY     ; token queue in front of the counter
        db 2,8, OBJ_WALKWAY
        db 4,8, OBJ_WALKWAY     ; inside the entrance
        db 5,8, OBJ_WALKWAY
        db ELEC_HOME_X,ELEC_HOME_Y, OBJ_WALKWAY ; electrician's bench, kept clear
        db #FF
basement_objects:
        db STAIRS_G_X,STAIRS_G_Y+1, OBJ_WALKWAY ; landing in front of the stairs
        db 7,2, OBJ_STAFF                       ; guard post
        db STAIRS_B_X,STAIRS_B_Y+1, OBJ_WALKWAY ; foot of the basement stairs
        db #FF

; -----------------------------------------------------------------------------
; room_init -- ground floor built, basement still solid earth
; -----------------------------------------------------------------------------
room_init:
        ld hl,room1_tiles
        ld de,room_map
        ld c,T_FLOOR_A
        call copy_floor
        ld a,1                          ; only room 1 is ours
        ld (rooms_open),a
        ld c,1                          ; rooms 2-4: the neighbours' wall
.lock:  push bc
        ld a,c
        call room_lock
        pop bc
        inc c
        ld a,c
        cp ROOMS
        jr nz,.lock
        ld hl,room_map+ROOM_W*ROOM_H    ; basement: solid until dug
        ld de,room_map+ROOM_W*ROOM_H+1
        ld bc,ROOM_W*ROOM_H-1
        ld (hl),T_BWALL
        ldir
        ld hl,room1_objects
        jp place_objects

; -----------------------------------------------------------------------------
; dig_basement -- turn the back right corner into stairs and build the
; basement. Carry set (nothing done) if the corner is not empty.
; -----------------------------------------------------------------------------
dig_basement:
        ld hl,obj_map+STAIRS_G          ; stairs, landing and guard post free?
        ld a,(hl)
        ld hl,obj_map+STAIRS_G+ROOM_W
        or (hl)
        ld hl,obj_map+GUARD_POST
        or (hl)
        scf
        ret nz
        ld hl,basement_tiles
        ld de,room_map+ROOM_W*ROOM_H
        ld c,T_BFLOOR_A
        call copy_floor
        ld a,T_STAIRS_DOWN
        ld (room_map+STAIRS_G),a
        ld a,T_CURTAIN
        ld (room_map+STAIRS_G-ROOM_W),a
        ld hl,basement_objects
        call place_objects
        ld a,(guard_hired)              ; a guard hired before the dig takes his post
        or a
        jr z,.done
        ld a,OBJ_GUARD
        ld (obj_map+GUARD_POST),a
.done:  ld a,1
        ld (basement),a
        or a
        ret

; -----------------------------------------------------------------------------
; room_cells -- A = room (0-3): D,E = first column/row, B,C = last column/row
; -----------------------------------------------------------------------------
room_cells:
        add a,a
        add a,a
        ld hl,room_blocks
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     ld d,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld c,(hl)
        ret

; room_lock -- A = room: brick wall over it (skirting along its front row)
room_lock:
        call room_cells
.row:   push de
.col:   push de
        push bc
        call map_index
        ld de,room_map
        add hl,de
        pop bc
        pop de
        ld a,e
        cp c
        ld a,T_WALL
        jr nz,.t
        ld a,T_WALL_LOW
.t:     ld (hl),a
        ld a,d
        inc d
        cp b
        jr nz,.col
        pop de
        ld a,e
        inc e
        cp c
        jr nz,.row
        ret

; room_of -- D,E = cell -> A = its room (0-3), or #FF if in none
room_of:
        ld c,0
.r:     push bc
        push de
        ld a,c
        push de
        call room_cells                 ; D,E first, B,C last
        pop hl                          ; H = column, L = row
        ld a,h
        cp d
        jr c,.no
        ld a,b
        cp h
        jr c,.no
        ld a,l
        cp e
        jr c,.no
        ld a,c
        cp l
        jr c,.no
        pop de
        pop bc
        ld a,c
        ret
.no:    pop de
        pop bc
        inc c
        ld a,c
        cp ROOMS
        jr nz,.r
        ld a,#FF
        ret

; room_bit -- A = room -> A = its bit in rooms_open
room_bit:
        ld b,a
        inc b
        ld a,1
.s:     dec b
        ret z
        add a,a
        jr .s

; knock_room -- A = room: its wall comes down, its floor is laid (the
; template's floor pattern). Carry set if it is not next to an open room.
knock_room:
        ld (kr_room),a
        ld e,a
        ld d,0
        ld hl,room_needs
        add hl,de
        ld a,(rooms_open)
        and (hl)
        scf
        ret z
        ld a,(kr_room)
        call room_bit
        ld hl,rooms_open
        or (hl)
        ld (hl),a
        ld a,(kr_room)
        call room_cells
.row:   push de
.col:   push de
        push bc
        call map_index                  ; HL = index
        push hl
        ld de,room1_tiles
        add hl,de
        ld a,(hl)
        pop hl
        ld de,room_map
        add hl,de
        cp FLR
        jr nz,.t
        pop bc
        pop de
        push de
        push bc
        ld a,d                          ; checkerboard: (column + row) & 1
        add a,e
        and 1
        add a,T_FLOOR_A
.t:     ld (hl),a
        pop bc
        pop de
        ld a,d
        inc d
        cp b
        jr nz,.col
        pop de
        ld a,e
        inc e
        cp c
        jr nz,.row
        or a
        ret

; copy_floor -- HL = 10x10 template, DE = map, C = floor tile A.
; FLR cells get C / C+1 in a checkerboard.
copy_floor:
        xor a
        ld (cf_row),a
.row:   ld b,ROOM_W                     ; B = 10 - column: same parity as column
.col:   ld a,(hl)
        cp FLR
        jr nz,.st
        ld a,(cf_row)
        add a,b
        and 1
        add a,c
.st:    ld (de),a
        inc hl
        inc de
        djnz .col
        ld a,(cf_row)
        inc a
        ld (cf_row),a
        cp ROOM_H
        jr nz,.row
        ret

; place_objects -- HL = list of (column, world row, code), #FF-terminated
place_objects:
        ld a,(hl)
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
        jr place_objects

; -----------------------------------------------------------------------------
; map_index -- D = column, E = world row (0-19) -> HL = cell index. Clobbers A.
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
; cell_free -- D,E = cell. Z set if something may be built there (a floor
; tile of either floor with nothing on it). A = the tile's flags.
; -----------------------------------------------------------------------------
cell_free:
        call map_index
        push hl
        ld bc,room_map
        add hl,bc
        ld c,(hl)
        ld b,0
        ld hl,tile_flags
        add hl,bc
        ld a,(hl)
        pop hl
        and TF_GROUND+TF_BASEMENT
        jr z,.no
        ld c,a
        ld de,obj_map
        add hl,de
        ld a,(hl)
        or a
        ld a,c
        ret                             ; Z if empty
.no:    or 1                            ; NZ
        ret

; -----------------------------------------------------------------------------
; render_all -- whole static layer of the floor on view into bank &C6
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

; view_row -- E = local row (0-9) -> E = world row on the floor on view
view_row:
        ld a,(view)
        or a
        ret z
        ld a,e
        add a,ROOM_H
        ld e,a
        ret

; -----------------------------------------------------------------------------
; render_column -- A = column: redraw its tiles and objects (floor on view)
; into &C6 and mark the column dirty in both screen buffers.
; Leaves RAM_MAIN paged in.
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
        call view_row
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
        pop de
        push de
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
        call view_row
        call map_index
        ld (rc_idx),hl
        ld bc,obj_map
        add hl,bc
        ld a,(hl)
        or a
        jp z,.next
        cp OBJ_CASHIER
        jr nc,.person
        cp ITEM_COUNT+1
        jp nc,.next
        ; item: 16x32, its top half overlaps the cell above
        dec a
        ld (rc_item),a
        call stage_item
        pop de
        push de
        dec e
        call cell_offset
        ld a,h
        or #40
        ld h,a
        ld de,stage_buf
        ld b,GFX_GAME_H
        ld c,GFX_GAME_W
        call blit_masked
        ld hl,(rc_idx)                  ; broken machine? stick the sign on it
        ld bc,cond_map
        add hl,bc
        ld a,(hl)
        or a
        jr nz,.next
        ld hl,GFX_SIGN
        ld bc,GFX_SIGN_SIZE
        xor a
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
.person:
        sub OBJ_CASHIER                 ; standing staff
        ld e,a
        ld d,0
        ld hl,staff_sprite
        add hl,de
        ld a,(hl)
        cp #FF
        jr z,.next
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

; person sprite for OBJ_CASHIER.. (#FF = nobody drawn)
staff_sprite:
        db 0                            ; OBJ_CASHIER
        db #FF                          ; OBJ_STAFF
        db 13                           ; OBJ_GUARD
        db 14                           ; OBJ_LOOKOUT

; -----------------------------------------------------------------------------
; stage_item -- copy item A's cabinet (bank &C4 or &C5) into stage_buf.
; Leaves RAM_BG paged in.
; -----------------------------------------------------------------------------
stage_item:
        call item_sprite                ; C = its bank, HL = address
        ld b,#7F
        out (c),c
        ld de,stage_buf
        ld bc,GFX_GAME_SIZE
        ldir
        RAMCFG RAM_BG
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
        call cursor_cell
        ld bc,obj_map
        add hl,bc
        ret
