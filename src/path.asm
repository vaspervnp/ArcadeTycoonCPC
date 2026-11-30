; =============================================================================
; path.asm -- grid pathfinding for customers
;
; The room is 10x10 cells, so instead of A* each trip gets a breadth-first
; distance field from its goal (100 bytes per customer). A walker standing on
; a cell with distance d steps to any neighbour holding d-1; 255 = unreachable.
; One field costs a few ms and is only rebuilt when a customer picks a new
; goal; the layout cannot change while the shop is open.
; =============================================================================

UNREACHABLE     equ 255

; -----------------------------------------------------------------------------
; build_walk -- walk_map[i] = 1 where customers may stand: floor or door tiles
; with no object, or a walkway. Call when the shop opens.
; -----------------------------------------------------------------------------
build_walk:
        ld hl,walk_map                  ; 110 bytes: the 10 past the end stay 0
        ld de,walk_map+1
        ld bc,ROOM_W*ROOM_H+9
        ld (hl),0
        ldir
        ld hl,room_map
        ld de,obj_map
        ld ix,walk_map
        ld b,ROOM_W*ROOM_H
.cell:  ld a,(hl)
        cp T_FLOOR_B+1
        jr c,.floor
        cp T_DOOR
        jr nz,.no
.floor: ld a,(de)
        or a
        jr z,.yes
        cp OBJ_WALKWAY
        jr nz,.no
.yes:   ld (ix+0),1
.no:    inc hl
        inc de
        inc ix
        djnz .cell
        ret

; -----------------------------------------------------------------------------
; bfs -- A = goal cell index, HL = field (100 bytes) -> distances
; The room is walled on every side, so a walkable cell's left/right
; neighbours never wrap a row; up/down only need a range check.
; -----------------------------------------------------------------------------
bfs:
        ld (bfs_field),hl
        push af
        ld d,h
        ld e,l
        inc de
        ld (hl),UNREACHABLE
        ld bc,ROOM_W*ROOM_H-1
        ldir
        pop af
        ld hl,(bfs_field)
        ld e,a
        ld d,0
        add hl,de
        ld (hl),0
        ld (bfs_q),a
        ld a,1
        ld (bfs_tail),a
        xor a
        ld (bfs_head),a
.loop:  ld a,(bfs_head)
        ld hl,bfs_tail
        cp (hl)
        ret z
        ld e,a
        ld d,0
        ld hl,bfs_q
        add hl,de
        ld c,(hl)                       ; C = current cell
        inc a
        ld (bfs_head),a
        ld hl,(bfs_field)
        ld e,c
        add hl,de
        ld b,(hl)
        inc b                           ; B = distance of the neighbours
        ld a,c
        sub ROOM_W
        call .try
        ld a,c
        add a,ROOM_W
        call .try
        ld a,c
        dec a
        call .try
        ld a,c
        inc a
        call .try
        jr .loop

.try:   cp ROOM_W*ROOM_H                ; also catches "0 - 10" wrapping round
        ret nc
        ld e,a
        ld d,0
        ld hl,walk_map
        add hl,de
        ld a,(hl)
        or a
        ret z
        ld hl,(bfs_field)
        add hl,de
        ld a,(hl)
        inc a                           ; 255 -> 0: not visited yet
        ret nz
        ld (hl),b
        ld a,(bfs_tail)
        ld l,a
        ld h,0
        push de
        ld de,bfs_q
        add hl,de
        pop de
        ld (hl),e
        ld hl,bfs_tail
        inc (hl)
        ret

; -----------------------------------------------------------------------------
; idx_to_cell -- A = cell index -> D = column, E = row
; -----------------------------------------------------------------------------
idx_to_cell:
        ld e,0
.l:     cp ROOM_W
        jr c,.d
        sub ROOM_W
        inc e
        jr .l
.d:     ld d,a
        ret
