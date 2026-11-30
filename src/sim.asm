; =============================================================================
; sim.asm -- the shop open for a month, and the month report
;
; One open session is one month: DAYS game days of DAY_FRAMES frames each
; (about 90 s, or a quarter of that with fast forward). At the end the doors
; close, the last customers leave and the report is shown on a full Mode 1
; page. 240 sessions take you from January 1982 to the 2002 ban.
; =============================================================================

PH_PREP         equ 0
PH_OPEN         equ 1

DAYS            equ 30
DAY_FRAMES      equ 150
FAST_TICKS      equ 4               ; ticks per frame on fast forward
MAX_TICKS       equ 8               ; per main-loop pass (slow frames catch up)

; monthly costs (1982 drachmas). Milestone 6 adds inflation.
RENT            equ 30000
DEI_PER_MACHINE equ 3000
WAGE_CASHIER    equ 25000

; frames between arrivals, by number of working machines (0..8+)
spawn_gap:
        db 255, 140, 110, 90, 75, 65, 58, 52, 48

; -----------------------------------------------------------------------------
; count_machines -- A = cabinets in the shop, C = how many of them work
; -----------------------------------------------------------------------------
count_machines:
        ld hl,obj_map
        ld de,cond_map
        ld bc,0
        ld a,ROOM_W*ROOM_H
.l:     push af
        ld a,(hl)
        or a
        jr z,.n
        cp OBJ_CABINET_MAX+1
        jr nc,.n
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
        ld a,b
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
        ld hl,day
        ld a,(hl)
        cp DAYS
        jr nc,.close
        inc (hl)
        ret
.close: ld a,1
        ld (closing),a
        call cust_all_leave
        ld a,STR_MSG_CLOSING
        jp set_msg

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
        call count_machines             ; gap shrinks with more machines,
        ld a,c                          ; grows with the token price
        cp 8
        jr c,.t
        ld a,8
.t:     ld e,a
        ld d,0
        ld hl,spawn_gap
        add hl,de
        ld a,(token_price)
        sub 10
        add a,a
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
        ld a,(hl)                       ; no working machines: nobody comes
        cp 255
        ret z
        jp cust_spawn

; =============================================================================
; month report
; =============================================================================

rent_value:     dw RENT & #FFFF, RENT >> 16
wage_value:     dw WAGE_CASHIER & #FFFF, WAGE_CASHIER >> 16

; -----------------------------------------------------------------------------
; show_report -- costs, profit, the page, wait for SPACE, next month
; -----------------------------------------------------------------------------
show_report:
        ; costs this month
        ld hl,rent_value
        ld de,m_rent
        ld bc,4
        ldir
        ld hl,wage_value
        ld de,m_wages
        ld bc,4
        ldir
        call count_machines             ; A = installed, C = working
        push af
        push bc
        ld hl,DEI_PER_MACHINE           ; DEI bills every installed machine
        call mul16x8
        ld iy,m_dei
        call store24
        pop bc
        pop af
        sub c
        ld (m_broken),a

        ; total out = rent + DEI + wages (+ repairs already paid)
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
        ld hl,m_bills                   ; pay the bills
        ld de,m_outgo
        ld bc,4
        ldir
        ld hl,m_outgo
        ld de,m_repairs
        call add32
        xor a
        ld (m_bankrupt),a
        ld hl,money
        ld de,m_bills
        call sub32
        jr nc,.paid
        ld hl,0                         ; cannot pay: cash to zero
        ld (money),hl
        ld (money+2),hl
        ld a,1
        ld (m_bankrupt),a
.paid:
        ; result = takings - outgo, sign in m_loss
        ld hl,m_takings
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
        ld de,m_takings
        call sub32
        ld a,1
        ld (m_loss),a
.drawn:
        call draw_report
        ld a,1
        ld (full_hud),a
        call scr_flip
.wait:  call wait_frame
        call input_update
        ld a,(act_edge)
        and ACT_PLACE
        jr nz,.next
        ld a,(act_edge)
        and ACT_LANG                    ; L redraws the page in the other language
        jr z,.wait
        ld a,(language)
        xor 1
        ld (language),a
        call draw_report
        call scr_flip
        jr .wait

.next:  ; next month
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
        ld (erase_cnt),a
        ld (erase_cnt+1),a
        ld a,HUD_ROW
        ld (text_top),a
        ld a,1
        ld (full_hud_off),a             ; back to the split on the next flip
        ld hl,col_dirty                 ; both buffers: whole playfield again
        ld b,ROOM_W
.cd:    ld (hl),3
        inc hl
        djnz .cd
        ld a,(m_bankrupt)
        or a
        ld a,STR_MSG_NEWMONTH
        jr z,.msg
        ld a,STR_BANKRUPT
.msg:   jp set_msg

; month_reset -- clear the monthly counters
month_reset:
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
        ld e,5
        call rep_count
        ld a,STR_TOKENS_SOLD
        ld hl,m_tokens
        ld e,6
        call rep_count
        ld a,STR_TOKEN                  ; token price
        ld e,7
        call rep_label
        ld hl,token_price_32
        ld a,(token_price)
        ld (hl),a
        call fmt_money
        ld de,REP_R*256+7
        call rep_value

        ld a,STR_TAKINGS
        ld hl,m_takings
        ld e,9
        call rep_money
        ld a,STR_RENT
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
        ld a,STR_REPAIRS
        ld hl,m_repairs
        ld e,13
        call rep_cost

        ld a,1                          ; result line
        call set_pen
        ld a,(m_loss)
        or a
        ld a,STR_PROFIT
        jr z,.p
        ld a,STR_LOSS
.p:     ld de,REP_L*256+15
        call print_id
        ld hl,m_result
        ld a,(m_loss)
        or a
        jr z,.pos
        call fmt_money_neg
        jr .res
.pos:   call fmt_money
.res:   ld de,REP_R*256+15
        call print_right

        ld a,STR_CASH
        ld hl,money
        ld e,17
        call rep_money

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
        ld e,19
        call rep_count
.nobroken:
        ld a,(m_bankrupt)
        or a
        jr z,.ok
        ld a,1
        call set_pen
        ld a,STR_BANKRUPT
        ld de,REP_L*256+21
        call print_id
.ok:    ld a,1
        call set_pen
        ld a,STR_PRESS_SPACE
        ld de,14*256+23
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
