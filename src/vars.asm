; =============================================================================
; vars.asm -- engine variables (included inside vars_start..vars_end, zeroed)
;
; Everything here lives below &4000, so it can be read while a bank is paged
; into the &4000 window (drawing, rendering the static layer). The large
; pathfinding buffers live above &4000 instead (hivars in main.asm).
; =============================================================================

; page-aligned tables first
        align 256
pen_tab:        defs 16         ; Mode 1 byte for each 4-pixel pattern (set_pen)

; input
kbd_matrix:     defs 10
act_now:        defs 3
act_prev:       defs 3
act_edge:       defs 3          ; newly pressed: byte 1, 2, 3
act2_edge       equ act_edge+1
act3_edge       equ act_edge+2
rep_timer:      defs 1

; text
language:       defs 1          ; LANG_EN / LANG_GR
numbuf:         defs 24
fmt_tmp:        defs 4
fmt_sep:        defs 1
text_top:       defs 1          ; first text row: 20 (HUD) or 0 (report page)
msg_id:         defs 1
msg_has_val:    defs 1          ; 1 = msg_val in drachmas, 2 = plain number
msg_val:        defs 4
fmt_val:        defs 4
help_page:      defs 1
help_timer:     defs 1
hud_dirty:      defs 1          ; bit per buffer still to update
full_hud_off:   defs 1          ; leave the report page on the next flip

; world (both floors)
room_map:       defs WORLD
obj_map:        defs WORLD
cond_map:       defs WORLD      ; machine condition 0-100 (0 = broken)
view:           defs 1          ; floor on screen: 0 ground, 1 basement
basement:       defs 1          ; dug?
rc_col:         defs 1
rc_idx:         defs 2
rc_item:        defs 1
cf_row:         defs 1
col_dirty:      defs ROOM_W         ; bit 0 = buffer &8000, bit 1 = buffer &C000
stage_buf:      defs GFX_CABINET_SIZE

; drawing
erase_cnt:      defs 2          ; rectangles to erase, per buffer
erase_tab:      defs 2*ERASE_MAX*3
sort_buf:       defs N_ENT*2
sort_n:         defs 1
occ_type:       defs 1
occ_cond:       defs 1
cur_bit:        defs 1          ; dirty bit of the buffer being drawn
loop_count:     defs 1          ; main loop iterations (test/perf probe)

; game
money:          defs 4
refund:         defs 4
year:           defs 4
month:          defs 1          ; 0 = January
sel_machine:    defs 1          ; item to buy
cur_x:          defs 1
cur_y:          defs 1
token_price:    defs 1
token_price_32: defs 4          ; token_price as a 32-bit value for printing
rng_seed:       defs 2
elec_hired:     defs 1
guard_hired:    defs 1
lookout_hired:  defs 1
frappe_stock:   defs 1
bougatsa_stock: defs 1
order_what:     defs 1
heat:           defs 1          ; police interest 0-255
cm_items:       defs 1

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
cand_gamble:    defs 1
bsmt_closed:    defs 1          ; basement shut for the rest of the month
alarm:          defs 1          ; police alert running (border flashes)
alert:          defs 2          ; frames until they arrive
fine_due:       defs 4
cust_tab:       defs N_ENT*CU_SIZE
bfs_field:      defs 2
bfs_head:       defs 1
bfs_tail:       defs 1

; month statistics (cleared by month_reset)
m_start:
m_visitors:     defs 4
m_tokens:       defs 4
m_takings:      defs 4
m_kantina:      defs 4
m_gambling:     defs 4
m_income:       defs 4
m_repairs:      defs 4
m_supplies:     defs 4
m_fines:        defs 4
m_rent:         defs 4
m_dei:          defs 4
m_wages:        defs 4
m_bills:        defs 4
m_outgo:        defs 4
m_result:       defs 4
m_loss:         defs 1
m_broken:       defs 1
m_bankrupt:     defs 1
m_raided:       defs 1
m_end:
m_bankrupt_last: defs 1
