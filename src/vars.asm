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
act_now:        defs ACT_BYTES
act_prev:       defs ACT_BYTES
act_edge:       defs ACT_BYTES  ; newly pressed: byte 1, 2, 3, 4
act2_edge       equ act_edge+1
act3_edge       equ act_edge+2
act4_edge       equ act_edge+3
act5_edge       equ act_edge+4
rep_timer:      defs 1

; text
numbuf:         defs 24
strbuf:         defs 48         ; get_str copies the text here from bank &C7
str_row:        defs 1          ; get_row: which row of a page of text
low_flags:      defs 4          ; frappe/bougatsa/toast/juice ran low this month
sr_msg:         defs 1          ; stock_remind's answer
in_help:        defs 1          ; 1 while the f1 page is up (for the tests)
in_menu:        defs 1          ; 1 while the ENTER menu is up (for the tests)
menu_list:      defs 44         ; the menu: its label rows, in order
menu_kind:      defs 1          ; 0: what to do, 1: what to buy
bb_sel:         defs 1          ; buy_build: the entry of the selected item
menu_n:         defs 1          ;   how many
menu_sel:       defs 1          ;   the one chosen
menu_top:       defs 1          ;   the first one on screen
menu_bb:        defs 1          ;   which of mb_sel / mb_top is the back buffer
mb_sel:         defs 2          ;   the choice each buffer shows
mb_top:         defs 2          ;   and its scroll
help_pg:        defs 1          ; 0 the keys, 1 the Greek words (English only)
hp_id:          defs 1          ; draw_help: the page's string,
hp_gap:         defs 1          ;   a blank line after its first row?
hp_rows:        defs 1          ;   and how many rows (after hp_gap)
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

; ---- saved game: everything from save_start to save_end goes to the disc --
save_start:
save_magic:     defs 4          ; "UFA" + version (title.asm)
room_map:       defs WORLD
obj_map:        defs WORLD
cond_map:       defs WORLD      ; machine condition 0-100 (0 = broken)
basement:       defs 1          ; dug?
money:          defs 4
year:           defs 4
month:          defs 1          ; 0 = January
sel_machine:    defs 1          ; item to buy
cur_x:          defs 1
cur_y:          defs 1
token_price:    defs 1
elec_hired:     defs 1
guard_hired:    defs 1
lookout_hired:  defs 1
cashier2:       defs 1          ; a second cashier at the till
frappe_stock:   defs 1
bougatsa_stock: defs 1
toast_stock:    defs 1          ; (frappe, bougatsa, toast, juice: in this order)
juice_stock:    defs 1
heat:           defs 1          ; police interest 0-255
tot_visitors:   defs 4          ; all twenty years (the ending)
rooms_open:     defs 1          ; ground floor rooms rented (bit per room)
decor_lvl:                      ; decor.asm: levels bought, in this order
decor_ash:      defs 1
decor_fans:     defs 1
decor_neon:     defs 1
decor_posters:  defs 1
smoke:          defs 1          ; 0-200: air = 100 - smoke/2 %
language:       defs 1          ; LANG_EN / LANG_GR
save_end:
SAVE_LEN        equ save_end-save_start

view:           defs 1          ; floor on screen: 0 ground, 1 basement
now_m:          defs 1          ; months since January 1982
infl:           defs 1          ; price index, 1982 = 10
ev_basket:      defs 1          ; EuroBasket '87 fever
ev_tourists:    defs 1          ; 1997 Cultural Capital
eras_loaded:    defs 1          ; era packs in bank &C5 (bit per era)
euro:           defs 1          ; 2002: money shown in euros
conv:           defs 4          ; to_cents
conv_t:         defs 4
conv_r:         defs 1
fw_bank:        defs 1          ; bank a disc load goes into
news:           defs 1
end_rank:       defs 1          ; the ending's title (STR_RANK*)
in_title:       defs 1
in_starter:     defs 1          ; the starter page is up (tests watch this)
starter_set:    defs 1          ; New game: the 1982 cabinets chosen (bits 0-3)
st_line:        defs 1          ; the title page is up (tests watch this)
title_msg:      defs 1
price_buf:      defs 4
book_tmp:       defs 4
chk_save:       defs 1
fw_job:         defs 2
fw_sp:          defs 2
fw_ok:          defs 1
fw_name_len:    defs 1
fw_dest:        defs 2
fw_bc_alt:      defs 2
fw_af_alt:      defs 2
rc_col:         defs 1
rc_idx:         defs 2
rc_item:        defs 1
cf_row:         defs 1
kr_room:        defs 1
xp_room:        defs 1
dc_item:        defs 1
dc_row:         defs 1
dc_cost:        defs 4
col_dirty:      defs ROOM_W         ; bit 0 = buffer &8000, bit 1 = buffer &C000
stage_buf:      defs GFX_GAME_SIZE

; sound (sound.asm): sfx_mix..sfx_step are loaded as one block
music_on:       defs 1
music_song:     defs 1
music_held:     defs 1
radio_off:      defs 1
sfx_mix:        defs 1
sfx_vol:        defs 1
sfx_per:        defs 2
sfx_step:       defs 2
sfx_len:        defs 1
sfx_next:       defs 1
siren_on:       defs 1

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
refund:         defs 4
token_price_32: defs 4          ; token_price as a 32-bit value for printing
rng_seed:       defs 2
order_what:     defs 1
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
crowd_now:      defs 1          ; real visitors per sprite (sim_spawn)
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
