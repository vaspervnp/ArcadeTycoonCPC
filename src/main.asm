; =============================================================================
; Arcade Tycoon: Ufadiko -- Amstrad CPC 6128
; main.asm: boot stub, relocation, system init, interrupt handler
;
; Load sequence (see tools/make_loader.py): BASIC shows REVIVE8B.SCR, pages
;   banks in and loads GFX1.BIN (sprites, &C4), TEXT.BIN (&C7) and SPLASH.BIN
;   (&C6) to them, pages the main map back, loads ENGINE.BIN to &4000, holds
;   the picture 10 s or until SPACE, and CALLs it. The stub below kills
;   the firmware, copies the engine down to &0040 and jumps there.
;
; Memory once running:
;   &0000-&003F  restart vectors (only &0038 = JP irq is used)
;   &0040-&3FFF  engine code, data, variables, stack (top)
;   &4000-&7FFF  bank window: &C4 sprites / &C5 db / &C6 background, or in the
;                plain map (&C0) base bank 1, which holds the "high" data and
;                buffers: text, font, distance fields. Only code that runs
;                with RAM_MAIN paged in may touch those.
;   &8000-&BFFF  screen B   } double buffer, flipped with CRTC R12
;   &C000-&FFFF  screen A   }
; =============================================================================

        include "hw.asm"
        include "../build/gfx_equ.asm"
        include "../build/strings_equ.asm"

        org #4000
boot:
        di
        ld bc,#7F00+GA_MODE0            ; ROMs off from now on: the firmware is gone
        out (c),c
        ld bc,#7F00+RAM_FWSAVE          ; ... but keep its RAM for the disc
        out (c),c                       ; (extra bank 7 at &C000, see disk.asm)
        ld hl,FW_RAM
        ld de,FW_COPY
        ld bc,FW_RAM_LEN
        ldir
        ld hl,#0000
        ld de,FW_VEC_COPY
        ld bc,#40
        ldir
        exx                             ; the firmware's own registers: BC' =
        ld (FW_REGS),bc                 ; gate array port + ROM/mode state,
        exx                             ; AF' = its interrupt flag
        ex af,af'
        push af
        ex af,af'
        pop hl
        ld (FW_REGS+2),hl
        ld bc,#7F00+RAM_MAIN
        out (c),c
        ld hl,payload                   ; low engine image sits after the high part
        ld de,ENGINE_ORG
        ld bc,engine_end-engine_start
        ldir                            ; dest < src, so a forward copy is safe
        jp engine_start

; ---- high part: stays where BASIC loaded it (&4000 window, RAM_MAIN only) ----
; Code here may only run with the plain map paged in; it calls into low RAM
; freely, as every low routine that pages a bank pages RAM_MAIN back.
hi_data:
font_gfx:
        incbin "../build/font.bin"
        include "path.asm"
        include "custai.asm"
        include "sim.asm"
        include "events.asm"
        include "title.asm"
        include "ending.asm"
        include "decor.asm"
        include "help.asm"
        include "menu.asm"
        include "game.asm"
hi_data_end:

payload:
        org ENGINE_ORG,payload          ; assemble for &0040, store after the data

engine_start:
        ld sp,STACK_TOP
        call sys_init
        jp game_main

; -----------------------------------------------------------------------------
; sys_init -- take over the machine
; -----------------------------------------------------------------------------
sys_init:
        ld hl,vars_start                ; zero all variables
        ld de,vars_start+1
        ld bc,vars_end-vars_start-1
        ld (hl),0
        ldir
        ld hl,hivars_start              ; ... and the high buffers (over the
        ld de,hivars_start+1            ; copy of the engine BASIC loaded)
        ld bc,hivars_end-hivars_start-1
        ld (hl),0
        ldir

        ld a,#C3                        ; IM 1 vector: &0038 = JP irq
        ld (#0038),a
        ld hl,irq
        ld (#0039),hl
        im 1

        call check_128k

        ld hl,ink_black                 ; blank everything while we set up
        call set_inks

        ld bc,#7F00+GA_MODE0
        out (c),c

        ld hl,#8000                     ; clear both screen buffers
        ld de,#8001
        ld bc,#7FFF
        ld (hl),0
        ldir

        ld a,SCREEN_A                   ; show A, draw into B
        call crtc_set_start
        ld a,SCREEN_B
        ld (back_hi),a

        ld hl,ink_play
        call set_inks

        ld bc,#7F00+GA_MODE0+GA_RESET_INT
        out (c),c                       ; restart the 52-line counter cleanly
        ei
        ret

; -----------------------------------------------------------------------------
; check_128k -- stop with a red border on a 64K machine
; -----------------------------------------------------------------------------
check_128k:
        ld hl,CHECK_ADDR                ; in the gap between the firmware copy
        RAMCFG RAM_MAIN                 ; and the text in bank 7; the base RAM
        ld a,(hl)                       ; byte at the same address is kept
        ld (chk_save),a
        RAMCFG RAM_TEXT
        ld (hl),#AA
        RAMCFG RAM_MAIN
        ld (hl),#55                     ; on a 64K CPC this hits the same byte
        RAMCFG RAM_TEXT
        ld e,(hl)
        RAMCFG RAM_MAIN
        ld a,(chk_save)
        ld (hl),a
        ld a,e
        cp #AA
        ret z
        ld bc,#7F00+GA_BORDER           ; bright red border: needs a CPC 6128
        out (c),c
        ld c,#4C
        out (c),c
.stop:  di
        halt
        jr .stop
CHECK_ADDR      equ #5B00

; -----------------------------------------------------------------------------
; set_inks -- HL = 16 ink values for pens 0-15; border black
; -----------------------------------------------------------------------------
set_inks:
        ld bc,#7F00
        ld e,0
.pen:   out (c),e
        ld a,(hl)
        out (c),a
        inc hl
        inc e
        ld a,e
        cp 16
        jr nz,.pen
        ld a,GA_BORDER
        out (c),a
        ld a,#54
        out (c),a
        ret

ink_black:
        defs 16,#54

; -----------------------------------------------------------------------------
; irq -- 300 Hz gate array interrupt: frame counter + Mode 0/1 raster split,
; and once a frame the music and sound effects. Every register it touches is
; put back, so main code may use EXX/EX AF and the index registers freely.
; -----------------------------------------------------------------------------
irq:
        push af
        push bc
        push hl
        ld b,PPI_B
        in a,(c)
        rra
        jr nc,.not_vsync

        ; slot 0 -- in VSYNC, off screen: back to Mode 0 + playfield inks,
        ; or Mode 1 + HUD inks for the whole frame on full-screen text pages
        xor a
        ld (irq_slot),a
        ld hl,frame_count
        inc (hl)
        ld a,(full_hud)
        or a
        jr nz,.page
        ld bc,#7F00+GA_MODE0
        out (c),c
        ld hl,ink_play+1
        call irq_inks123
        ld a,(alarm)                    ; police on the way: flash the border
        or a
        ld a,#54
        jr z,.border
        ld a,(frame_count)
        and 8
        ld a,#4C                        ; bright red
        jr z,.border
        ld a,#55                        ; bright blue
.border:
        ld bc,#7F00+GA_BORDER
        out (c),c
        out (c),a
        jr .music
.page:  ld bc,#7F00+GA_MODE1
        out (c),c
        ld hl,ink_hud+1
        call irq_inks123

        ; the music player and the effects (sound.asm), once a frame. They
        ; use every register, both sets and the index registers.
.music: push de
        push ix
        push iy
        exx
        ex af,af'
        push af
        push bc
        push de
        push hl
        call music_tick
        pop hl
        pop de
        pop bc
        pop af
        ex af,af'
        exx
        pop iy
        pop ix
        pop de
        jr .done

.not_vsync:
        ld hl,irq_slot
        inc (hl)
        ld a,(hl)
        cp SPLIT_SLOT
        jr nz,.done
        ld a,(full_hud)
        or a
        jr nz,.done

        ; slot 4 -- wait for the end of line 159, then Mode 1 + HUD inks.
        ; Mode changes at the next HSYNC; ink writes are instant, and both the
        ; last playfield line and the first HUD line are pen 0 in both
        ; palettes, so the switch is invisible.
        ; (The music runs in the VSYNC slot instead: the player's time per
        ; tick varies, and this wait has to be exact.)
        ld b,SPLIT_WAIT1
.w1:    djnz .w1
        ld b,SPLIT_WAIT2
.w2:    djnz .w2
        ld bc,#7F00+GA_MODE1
        out (c),c
        ld hl,ink_hud+1
        call irq_inks123

.done:  pop hl
        pop bc
        pop af
        ei
        ret

; pens 1-3 <- (HL)
irq_inks123:
        ld bc,#7F01
        out (c),c
        ld a,(hl)
        out (c),a
        inc hl
        inc c
        out (c),c
        ld a,(hl)
        out (c),a
        inc hl
        inc c
        out (c),c
        ld a,(hl)
        out (c),a
        ret

; Calibrated in the headless emulator (tools/test_headless.py --split):
; each DJNZ iteration is 4 us. With WAIT1 = 255 the clean window for WAIT2 is
; 74..97 (switch too early below, line 161 still Mode 0 above); 85 sits in
; the middle, about +-44 us of slack for real hardware and other CRTC types.
SPLIT_WAIT1     equ 255
SPLIT_WAIT2     equ 85

; -----------------------------------------------------------------------------
        include "screen.asm"
        include "keyboard.asm"
        include "math.asm"
        include "text.asm"
        include "items.asm"
        include "room.asm"
        include "draw.asm"
        include "disk.asm"
        include "sound.asm"

; ---- data ---------------------------------------------------------------------
        include "../build/palette.asm"

tiles_gfx:
        incbin "../build/tiles.bin"

engine_end:

; ---- variables (zeroed by sys_init, not stored in ENGINE.BIN) -----------------
vars_start:
frame_count:    defs 1
irq_slot:       defs 1
back_hi:        defs 1          ; high byte of the buffer being drawn (&80/&C0)
full_hud:       defs 1          ; non-zero: whole frame in Mode 1 (report pages)
        include "vars.asm"
vars_end:

; ---- high buffers: above the high data, RAM_MAIN only (see vars.asm) --------
hivars_start    equ hi_data_end
cust_fields     equ hivars_start                ; a distance field per walker
walk_map        equ cust_fields+N_ENT*WORLD
busy_map        equ walk_map+WORLD+10
bfs_q           equ busy_map+WORLD
cand            equ bfs_q+WORLD
hivars_end      equ cand+WORLD
        assert hivars_end < #8000, "high buffers overflow the &4000 window"

        assert vars_end < STACK_TOP-256, "engine too big: no room left for the stack"
        assert engine_end-engine_start < #3F00

        save "build/engine.bin",#4000,payload+(engine_end-engine_start)-#4000
        print "engine: ",{hex}engine_start,"-",{hex}engine_end," vars to ",{hex}vars_end
        print "high:   data ",{hex}hi_data,"-",{hex}hi_data_end," buffers to ",{hex}hivars_end
