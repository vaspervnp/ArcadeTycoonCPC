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
msg_id:         defs 1
hud_dirty:      defs 1          ; bit per buffer still to update
loop_count:     defs 1          ; main loop iterations (test/perf probe)
text_top:       defs 1          ; first text row: 20 (HUD) or 0 (report page)
msg_has_val:    defs 1
msg_val:        defs 4
fmt_val:        defs 4
token_price:    defs 1
token_price_32: defs 4          ; token_price as a 32-bit value for printing
rng_seed:       defs 2
full_hud_off:   defs 1          ; leave the report page on the next flip

; drawing
erase_cnt:      defs 2          ; rectangles to erase, per buffer
erase_tab:      defs 2*(MAX_CUST+2)*3
sort_buf:       defs MAX_CUST*2
sort_n:         defs 1
occ_type:       defs 1
occ_cond:       defs 1

; shop open
phase:          defs 1
day:            defs 1
day_timer:      defs 1
spawn_timer:    defs 1
closing:        defs 1
go_report:      defs 1
fast:           defs 1
last_frame:     defs 1
sim_ticks:      defs 1
till_busy:      defs 1
queue_len:      defs 1
queue:          defs MAX_CUST
cand_n:         defs 1
cand_pick:      defs 1
cand:           defs ROOM_W*ROOM_H
cust_tab:       defs MAX_CUST*CU_SIZE
cust_fields:    defs MAX_CUST*ROOM_W*ROOM_H
walk_map:       defs ROOM_W*ROOM_H+10
busy_map:       defs ROOM_W*ROOM_H   ; customer index + 1 holding each machine
cond_map:       defs ROOM_W*ROOM_H   ; machine condition 0-100 (0 = broken)
bfs_field:      defs 2
bfs_head:       defs 1
bfs_tail:       defs 1
bfs_q:          defs ROOM_W*ROOM_H

; month statistics (cleared by month_reset)
m_start:
m_visitors:     defs 4
m_tokens:       defs 4
m_takings:      defs 4
m_repairs:      defs 4
m_rent:         defs 4
m_dei:          defs 4
m_wages:        defs 4
m_bills:        defs 4
m_outgo:        defs 4
m_result:       defs 4
m_loss:         defs 1
m_broken:       defs 1
m_bankrupt:     defs 1
m_end:
