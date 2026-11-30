; =============================================================================
; vars.asm -- engine variables (included inside vars_start..vars_end, zeroed)
; =============================================================================

; page-aligned tables first
        align 256
pen_tab:        defs 16         ; Mode 1 byte for each 4-pixel pattern (set_pen)

; input
kbd_matrix:     defs 10
act_prev:       defs 1
act_edge:       defs 1
act2_prev:      defs 1
act2_edge:      defs 1
rep_timer:      defs 1

; text
language:       defs 1          ; LANG_EN / LANG_GR
numbuf:         defs 24
fmt_tmp:        defs 4
fmt_sep:        defs 1

; room
room_map:       defs ROOM_W*ROOM_H
obj_map:        defs ROOM_W*ROOM_H
rc_col:         defs 1
col_dirty:      defs ROOM_W         ; bit 0 = buffer &8000, bit 1 = buffer &C000
stage_buf:      defs GFX_CABINET_SIZE

; game
money:          defs 4
refund:         defs 4
year:           defs 4
month:          defs 1          ; 0 = January
sel_machine:    defs 1
cur_x:          defs 1
cur_y:          defs 1
cur_bit:        defs 1          ; dirty bit of the buffer being drawn
cur_drawn:      defs 4          ; (x, y) of the cursor last drawn into each buffer
msg_id:         defs 1
hud_dirty:      defs 1          ; bit per buffer still to update
loop_count:     defs 1          ; main loop iterations (test/perf probe)
