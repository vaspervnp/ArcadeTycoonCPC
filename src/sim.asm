; =============================================================================
; sim.asm -- the shop open for a month, police raids, and the month report
;
; One open session is one month: DAYS game days of DAY_FRAMES frames each
; (about 90 s, or a quarter of that with fast forward). At the end the doors
; close, the last customers leave and the report is shown on a full Mode 1
; page. 240 sessions take you from January 1982 to the 2002 ban.
;
; Police: every gambling play (and every kid caught downstairs) raises the
; heat; it cools a little each day. Once a day a hot shop may be raided.
; A raid starts with an alert - long with a lookout on the street, a moment
; without - while the border flashes: H hides the machines (the basement is
; shut for the rest of the month), B pays a fakelaki. If the police get in,
; it is a big fine, the gambling machines are taken and the shop closes.
; =============================================================================

PH_PREP         equ 0
PH_OPEN         equ 1

DAYS            equ 30
DAY_FRAMES      equ 150
FAST_TICKS      equ 4               ; ticks per frame on fast forward
MAX_TICKS       equ 8               ; per main-loop pass (slow frames catch up)

; monthly costs in 1982 drachmas / 10 (scaled by the inflation index)
RENT            equ 3000
RENT_BASEMENT   equ 1000
RENT_ROOM       equ 1000                ; each extra ground floor room
DEI_PER_ITEM    equ 300
WAGE_CASHIER    equ 2500
WAGE_CASHIER2   equ 2000
WAGE_ELEC       equ 3000
WAGE_GUARD      equ 2800
WAGE_LOOKOUT    equ 1500

; police
HEAT_DECAY      equ 4               ; per day
CROWD_BASE      equ 5               ; crowd = 5 + 10 * appeal (capped)
CROWD_APPEAL_MAX equ 20
RAID_HEAT       equ 80              ; no raids below this
ALERT_LOOKOUT   equ 300             ; frames of warning with a lookout
ALERT_NONE      equ 75              ; ... and without
BRIBE           equ 10000               ; / 10, scaled like the rest
FINE            equ 25000

; frames between arrivals, by number of working machines (0..8+)
spawn_gap:
        db 255, 140, 110, 90, 75, 65, 58, 52, 48

; -----------------------------------------------------------------------------
; count_machines -- A = items in the shop (they all pay electricity),
; C = machines that work, B = all machines (kantinas not counted in B/C)
; -----------------------------------------------------------------------------
count_machines:
        ld hl,obj_map
        ld de,cond_map
        ld bc,0
        xor a
        ld (cm_items),a
        ld a,WORLD
.l:     push af
        ld a,(hl)
        call obj_item
        jr c,.n
        push hl
        ld hl,cm_items
        inc (hl)
        ld hl,item_kind
        call item_byte
        pop hl
        cp IK_KANTINA
        jr z,.n
        inc b
        ld a,(de)
        or a
        jr z,.n
        inc c
.n:     inc hl
        inc de
        pop af
        dec a
        jr nz,.l
        ld a,(cm_items)
        ret

; -----------------------------------------------------------------------------
; sim_open -- S pressed in the prep phase
; -----------------------------------------------------------------------------
sim_open:
        call count_machines
        ld a,c
        or a
        ld a,STR_MSG_NOMACH
        jp z,set_msg
        call build_walk
        call cust_reset
        call elec_start
        ld a,1
        ld (day),a
        ld a,DAY_FRAMES
        ld (day_timer),a
        ld a,30
        ld (spawn_timer),a
        xor a
        ld (closing),a
        ld (go_report),a
        ld (fast),a
        ld (bsmt_closed),a
        ld (alarm),a
        ld hl,0
        ld (alert),hl
        ld a,PH_OPEN
        ld (phase),a
        ld a,(frame_count)
        ld (last_frame),a
        ld a,STR_MSG_OPENED
        jp set_msg

; -----------------------------------------------------------------------------
; sim_run -- advance the simulation by the frames since the last pass
; -----------------------------------------------------------------------------
sim_run:
        ld a,(last_frame)
        ld b,a
        ld a,(frame_count)
        ld (last_frame),a
        sub b                           ; frames elapsed
        ret z
        cp MAX_TICKS
        jr c,.n
        ld a,MAX_TICKS
.n:     ld b,a
        push bc
        call alert_frames               ; the police count real time
        pop bc
        ld a,(fast)
        or a
        jr z,.go
        ld a,b
        add a,a
        add a,a                         ; * FAST_TICKS
        ld b,a
.go:    push bc
        call sim_tick
        pop bc
        ld a,(go_report)
        or a
        ret nz
        djnz .go
        ret

; -----------------------------------------------------------------------------
; sim_tick -- one frame of shop life
; -----------------------------------------------------------------------------
sim_tick:
        ld hl,sim_ticks
        inc (hl)
        call sim_spawn
        call queue_update
        ld ix,cust_tab
        ld b,MAX_CUST
.c:     push bc
        call cust_update
        ld de,CU_SIZE
        add ix,de
        pop bc
        djnz .c
        call elec_update

        ld a,(closing)                  ; after closing: report once empty
        or a
        jr z,.clock
        call cust_active
        or a
        ret nz
        ld a,1
        ld (go_report),a
        ret

.clock: ld hl,day_timer
        dec (hl)
        ret nz
        ld (hl),DAY_FRAMES
        ld a,3
        ld (hud_dirty),a
        call new_day
        ld hl,day
        ld a,(hl)
        cp DAYS
        jr nc,close_shop
        inc (hl)
        ret

close_shop:
        ld a,1
        ld (closing),a
        call cust_all_leave
        ld a,STR_MSG_CLOSING
        jp set_msg

; new_day -- the heat cools; a hot shop may get a visit
new_day:
        call smoke_day                  ; the air clears a little overnight
        ld hl,heat
        ld a,(hl)
        sub HEAT_DECAY
        jr nc,.c
        xor a
.c:     ld (hl),a
        ld a,(alarm)
        or a
        ret nz
        ld a,(basement)
        or a
        ret z
        ld a,(bsmt_closed)
        or a
        ret nz
        ld a,(heat)
        cp RAID_HEAT
        ret c
        sub RAID_HEAT-16                ; chance (heat - 64) / 256 a day
        ld b,a
        call rand
        cp b
        ret nc
        ; fall through: here they come

; raid_start -- police on the way
raid_start:
        ld a,1
        ld (alarm),a
        xor a
        ld (fast),a                     ; no fast forward through a raid
        ld hl,ALERT_NONE
        ld a,(obj_map+LOOKOUT_POST)
        cp OBJ_LOOKOUT
        jr nz,.t
        ld hl,ALERT_LOOKOUT
.t:     ld (alert),hl
        ld a,STR_MSG_POLICE
        jp set_msg

; alert_frames -- B = frames gone by: count the alert down
alert_frames:
        ld a,(alarm)
        or a
        ret z
        ld hl,(alert)
        ld e,b
        ld d,0
        or a
        sbc hl,de
        jr z,raid_hit
        jr c,raid_hit
        ld (alert),hl
        ret

; raid_hit -- too late: fine, the gambling machines are taken, doors shut
raid_hit:
        xor a
        ld (alarm),a
        ld (heat),a
        ld a,1
        ld (bsmt_closed),a
        ld (m_raided),a
        ld hl,FINE                      ; the fine, as far as the cash goes
        call infl_mul
        ld iy,fine_due
        call store24
        ld hl,money
        ld de,fine_due
        call sub32
        jr nc,.paid
        ld hl,money                     ; not enough: everything that is there
        ld de,fine_due
        ld bc,4
        ldir
        ld hl,0
        ld (money),hl
        ld (money+2),hl
.paid:  ld hl,m_fines
        ld de,fine_due
        call add32
        ld hl,obj_map                   ; confiscate the gambling machines
        ld b,0
.conf:  ld a,(hl)
        call obj_item
        jr c,.cn
        push hl
        ld hl,item_kind
        call item_byte
        pop hl
        cp IK_GAMBLE
        jr nz,.cn
        ld (hl),OBJ_NONE
.cn:    inc hl
        inc b
        ld a,b
        cp WORLD
        jr nz,.conf
        ld a,(view)
        or a
        call nz,render_all
        call close_shop
        ld a,STR_MSG_RAIDED
        jp set_msg

; raid_hide -- H in time: the machines vanish behind the false wall
raid_hide:
        ld a,(alarm)
        or a
        ret z
        xor a
        ld (alarm),a
        ld (heat),a
        ld a,1
        ld (bsmt_closed),a
        call cust_basement_leave
        ld a,STR_MSG_HIDDEN
        jp set_msg

; raid_bribe -- B: a fakelaki for the sergeant
raid_bribe:
        ld a,(alarm)
        or a
        ret z
        ld hl,BRIBE
        call infl_mul
        ld iy,msg_val
        call store24
        ld hl,money
        ld de,msg_val
        call sub32
        ld a,STR_MSG_NOCASH
        jp c,set_msg
        ld hl,m_fines
        ld de,msg_val
        call add32
        xor a
        ld (alarm),a
        ld hl,heat
        srl (hl)
        ld a,STR_MSG_BRIBED
        jp set_msg_val


; -----------------------------------------------------------------------------
; sim_spawn -- let somebody in now and then
; -----------------------------------------------------------------------------
sim_spawn:
        ld a,(closing)
        or a
        ret nz
        ld hl,spawn_timer
        dec (hl)
        ret nz
        call shop_appeal                ; gap shrinks with the appeal of the
        push af                         ; machines, grows with dear tokens
        cp CROWD_APPEAL_MAX             ; each sprite stands for a crowd that
        jr c,.cr                        ; grows with the appeal too
        ld a,CROWD_APPEAL_MAX
.cr:    add a,a
        ld b,a
        add a,a
        add a,a
        add a,b                         ; * 10
        add a,CROWD_BASE
        ld (crowd_now),a
        pop af
        or a
        jr nz,.some
        ld a,255                        ; nothing worth playing: nobody comes
        ld (spawn_timer),a
        ret
.some:  cp 8
        jr c,.t
        ld a,8
.t:     ld e,a
        ld d,0
        ld hl,spawn_gap
        add hl,de
        push hl
        ld a,(token_price)              ; price in 1982 drachmas:
        ld l,a                          ; price * 10 / inflation index
        ld h,0
        ld a,10
        call mul16x8
        ld a,(infl)
        ld c,a
        ld e,0
        call div24_8
        ld a,l
        sub 10                          ; 10 or less: no penalty
        jr nc,.p
        xor a
.p:     add a,a
        jr nc,.p2
        ld a,255
.p2:    pop hl
        add a,(hl)
        jr nc,.c1
        ld a,255
.c1:    ld c,a
        call rand
        and 31
        add a,c
        jr nc,.c2
        ld a,255
.c2:    ld (spawn_timer),a
        jp cust_spawn

; shop_appeal -- A = how much the machines draw a crowd: the popularity of
; every working machine (arcade or gambling) added up, / 6 (two new 1982
; machines = 2)
shop_appeal:
        ld hl,obj_map
        ld de,cond_map
        ld bc,WORLD*256                 ; B = cells, C = total (saturates)
.l:     push bc
        ld a,(hl)
        call obj_item
        jr c,.n
        cp ITEM_KANTINA
        jr z,.n
        ld a,(de)
        or a
        jr z,.n
        ld a,(hl)
        dec a
        push hl
        push de
        call item_pop_now
        pop de
        pop hl
        pop bc
        add a,c
        jr nc,.s
        ld a,255
.s:     ld c,a
        push bc
.n:     inc hl
        inc de
        pop bc
        djnz .l
        ld a,c
        ld b,0
.d:     sub 6
        jr c,.r
        inc b
        jr .d
.r:     ld a,b                          ; nothing to play: no crowd, whatever
        or a                            ; the neon says
        ret z
        ld a,(decor_neon)               ; neon and posters: seen from the street
        add a,b
        ld b,a
        ld a,(decor_posters)
        add a,b
        ret

; =============================================================================
; month report
; =============================================================================

; add_const -- (HL) += the 16-bit value stored right after the call (a 1982
; amount / 10), at today's prices
add_const:
        ex (sp),hl                      ; HL = return address = the constant
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ex (sp),hl                      ; return past the constant
        push hl
        ex de,hl
        call infl_mul
        ld iy,book_tmp
        call store24
        pop hl
        ld de,book_tmp
        jp add32

; -----------------------------------------------------------------------------
; month_bills -- rent, electricity and wages for this month into m_rent,
; m_dei, m_wages
; -----------------------------------------------------------------------------
month_bills:
        ld hl,m_rent
        call add_const
        dw RENT
        ld a,(basement)
        or a
        jr z,.dei
        ld hl,m_rent
        call add_const
        dw RENT_BASEMENT
        ld a,(rooms_open)               ; each room besides the first
        srl a
.rr:    or a
        jr z,.dei
        srl a
        jr nc,.rr
        push af
        ld hl,m_rent
        call add_const
        dw RENT_ROOM
        pop af
        jr .rr
.dei:   call count_machines             ; A = items installed
        push bc
        push af
        ld hl,DEI_PER_ITEM
        call infl_mul                   ; (fits 16 bits)
        pop af
        call mul16x8
        ld iy,m_dei
        call store24
        pop bc
        ld a,b
        sub c
        ld (m_broken),a
        ld hl,m_wages
        call add_const
        dw WAGE_CASHIER
        ld a,(elec_hired)
        or a
        jr z,.g
        ld hl,m_wages
        call add_const
        dw WAGE_ELEC
        ld a,(cashier2)
        or a
        jr z,.g
        ld hl,m_wages
        call add_const
        dw WAGE_CASHIER2
.g:     ld a,(guard_hired)
        or a
        jr z,.t
        ld hl,m_wages
        call add_const
        dw WAGE_GUARD
.t:     ld a,(lookout_hired)
        or a
        ret z
        ld hl,m_wages
        call add_const
        dw WAGE_LOOKOUT
        ret

; -----------------------------------------------------------------------------
; show_report -- costs, profit, the page, wait for SPACE, next month
; -----------------------------------------------------------------------------
show_report:
        call month_bills

        ; income = tokens + kantina + froutakia
        ld hl,m_takings
        ld de,m_income
        ld bc,4
        ldir
        ld hl,m_income
        ld de,m_kantina
        call add32
        ld hl,m_income
        ld de,m_gambling
        call add32

        ; bills paid now = rent + DEI + wages
        ld hl,m_rent
        ld de,m_bills
        ld bc,4
        ldir
        ld hl,m_bills
        ld de,m_dei
        call add32
        ld hl,m_bills
        ld de,m_wages
        call add32
        ; outgo = bills + supplies + repairs + fines (the last three already paid)
        ld hl,m_bills
        ld de,m_outgo
        ld bc,4
        ldir
        ld hl,m_outgo
        ld de,m_supplies
        call add32
        ld hl,m_outgo
        ld de,m_repairs
        call add32
        ld hl,m_outgo
        ld de,m_fines
        call add32

        xor a
        ld (m_bankrupt),a
        ld hl,money                     ; pay the bills
        ld de,m_bills
        call sub32
        jr nc,.paid
        ld hl,0                         ; cannot pay: cash to zero
        ld (money),hl
        ld (money+2),hl
        ld a,1
        ld (m_bankrupt),a
.paid:
        ; result = income - outgo, sign in m_loss
        ld hl,m_income
        ld de,m_result
        ld bc,4
        ldir
        xor a
        ld (m_loss),a
        ld hl,m_result
        ld de,m_outgo
        call sub32
        jr nc,.drawn
        ld hl,m_outgo
        ld de,m_result
        ld bc,4
        ldir
        ld hl,m_result
        ld de,m_income
        call sub32
        ld a,1
        ld (m_loss),a
.drawn:
        xor a                           ; no flashing border on the report
        ld (alarm),a
        call draw_report
        ld a,1
        ld (full_hud),a
        call scr_flip
.wait:  call wait_frame
        call input_update
        ld a,(act_edge)
        and ACT_PLACE
        jr nz,.next
        ld a,(act4_edge)                ; f1: the help page, then this one again
        and ACT4_HELP
        jr z,.nohelp
        call help_screen
        call draw_report
        call scr_flip
        jr .wait
.nohelp:
        ld a,(act_edge)
        and ACT_LANG                    ; L redraws the page in the other language
        jr z,.wait
        ld a,(language)
        xor 1
        ld (language),a
        call draw_report
        call scr_flip
        jr .wait

.next:  ld a,(now_m)                    ; that was July 2002: the law
        cp LAST_M
        jr nz,.go
        call month_reset
        jp ending
.go:    ; next month
        ld hl,month
        inc (hl)
        ld a,(hl)
        cp 12
        jr c,.same
        ld (hl),0
        ld hl,(year)
        inc hl
        ld (year),hl
.same:  call month_reset
        xor a
        ld (phase),a
        ld (go_report),a
        ld (bsmt_closed),a
        call month_news                 ; also: calendar, inflation, events
        ld (news),a
        call ensure_eras                ; a new era: its cabinets from the disc
        call enter_shop
        ld a,(m_bankrupt_last)
        or a
        ld a,STR_BANKRUPT
        jr nz,.msg
        ld a,(news)
        cp NO_MSG
        jr nz,.msg
        call stock_remind               ; something ran low last month?
        cp NO_MSG
        jr nz,.msg
        ld a,STR_MSG_NEWMONTH
.msg:   jp set_msg

; month_reset -- clear the monthly counters (remembering a bankruptcy for
; the next prep's message)
month_reset:
        ld hl,tot_visitors              ; twenty years of visitors
        ld de,m_visitors
        call add32
        ld a,(m_bankrupt)
        ld (m_bankrupt_last),a
        ld hl,m_start
        ld de,m_start+1
        ld bc,m_end-m_start-1
        ld (hl),0
        ldir
        ret

; -----------------------------------------------------------------------------
; draw_report -- the month report page into the back buffer
; -----------------------------------------------------------------------------
REP_L           equ 2               ; label column
REP_R           equ 38              ; values end here

draw_report:
        xor a
        ld (text_top),a
        call cls_back

        ld a,1
        call set_pen
        ld a,STR_REPORT
        ld de,REP_L*256+2
        call print_id
        ld a,2
        call set_pen
        ld a,(month)
        add a,STR_MONTH1
        ld de,30*256+2
        call print_id
        ld hl,year
        ld de,numbuf
        xor a
        call fmt_u32
        ld hl,numbuf
        ld de,REP_R*256+2
        call print_right

        ld a,STR_VISITORS
        ld hl,m_visitors
        ld e,4
        call rep_count
        ld a,STR_TOKENS_SOLD
        ld hl,m_tokens
        ld e,5
        call rep_count

        ld a,STR_TAKINGS
        ld hl,m_takings
        ld e,7
        call rep_money
        ld a,STR_KANTINA_INC
        ld hl,m_kantina
        ld e,8
        call rep_money
        ld a,(basement)
        or a
        jr z,.nob
        ld a,STR_GAMBLING
        ld hl,m_gambling
        ld e,9
        call rep_money
.nob:   ld a,STR_RENT
        ld hl,m_rent
        ld e,10
        call rep_cost
        ld a,STR_DEI
        ld hl,m_dei
        ld e,11
        call rep_cost
        ld a,STR_WAGES
        ld hl,m_wages
        ld e,12
        call rep_cost
        ld a,STR_SUPPLIES
        ld hl,m_supplies
        ld e,13
        call rep_cost
        ld a,STR_REPAIRS
        ld hl,m_repairs
        ld e,14
        call rep_cost
        ld a,STR_FINES
        ld hl,m_fines
        ld e,15
        call rep_cost

        ld a,1                          ; result line
        call set_pen
        ld a,(m_loss)
        or a
        ld a,STR_PROFIT
        jr z,.p
        ld a,STR_LOSS
.p:     ld de,REP_L*256+17
        call print_id
        ld hl,m_result
        ld a,(m_loss)
        or a
        jr z,.pos
        call fmt_money_neg
        jr .res
.pos:   call fmt_money
.res:   ld de,REP_R*256+17
        call print_right

        ld a,STR_CASH
        ld hl,money
        ld e,18
        call rep_money

        ld a,3                          ; the air
        call set_pen
        ld a,STR_AIR
        ld de,REP_L*256+19
        call print_id
        call air_pct
        call fmt_byte
        ld de,REP_R*256+19
        call print_right

        ld a,(m_broken)
        or a
        jr z,.nobroken
        ld l,a
        ld h,0
        ld (fmt_val),hl
        ld hl,0
        ld (fmt_val+2),hl
        ld a,STR_BROKEN
        ld hl,fmt_val
        ld e,20
        call rep_count
.nobroken:
        ld a,1
        call set_pen
        ld a,(m_raided)
        or a
        jr z,.noraid
        ld a,STR_RAIDED_NOTE
        ld de,REP_L*256+21
        call print_id
.noraid:
        ld a,(m_bankrupt)
        or a
        jr z,.ok
        ld a,STR_BANKRUPT
        ld de,REP_L*256+22
        call print_id
.ok:    ld a,STR_PRESS_SPACE
        ld de,14*256+24
        jp print_id

; rep_label -- A = string id, E = row (pen 3, left column)
rep_label:
        push de
        push af
        ld a,3
        call set_pen
        pop af
        pop de
        ld d,REP_L
        jp print_id

; rep_value -- HL = text, E = row: pen 2, right-aligned
rep_value:
        push hl
        push de
        ld a,2
        call set_pen
        pop de
        pop hl
        ld d,REP_R
        jp print_right

; rep_count / rep_money / rep_cost -- A = label, HL = u32, E = row
rep_count:
        push hl
        push de
        call rep_label
        pop de
        pop hl
        push de
        ld de,numbuf
        ld a,'.'
        call fmt_u32
        ld hl,numbuf
        pop de
        jr rep_value
rep_money:
        push hl
        push de
        call rep_label
        pop de
        pop hl
        push de
        call fmt_money
        pop de
        jr rep_value
rep_cost:
        push hl
        push de
        call rep_label
        pop de
        pop hl
        push de
        ld a,(hl)                       ; nothing spent: no minus sign
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        dec hl
        dec hl
        dec hl
        jr z,.zero
        call fmt_money_neg
        pop de
        jr rep_value
.zero:  call fmt_money
        pop de
        jr rep_value
