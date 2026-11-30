; =============================================================================
; hw.asm -- CPC 6128 hardware constants and macros (no code is emitted here)
; =============================================================================

; ---- Gate Array (port &7Fxx) -------------------------------------------------
; Mode/ROM register = %100IULMM : I=reset interrupt counter, U/L=ROM disable
GA_MODE0        equ %10001100       ; Mode 0, upper + lower ROM off
GA_MODE1        equ %10001101       ; Mode 1, upper + lower ROM off
GA_RESET_INT    equ %00010000       ; OR into a mode value to restart the 52-line counter
GA_BORDER       equ #10             ; "select pen" value for the border

; ---- 128K RAM configurations (gate array function 3, value &C0-&C7) ---------
; &C4-&C7 page one 16K bank of the extra 64K into &4000-&7FFF and leave the
; rest of the map alone, so the screens (&8000/&C000) and the engine
; (&0040-&3FFF) stay visible while a bank is paged in.
RAM_MAIN        equ #C0             ; plain 64K map (base bank 1 at &4000)
RAM_FWSAVE      equ #C1             ; extra bank 7 at &C000 (firmware RAM copy)
RAM_SPRITES     equ #C4             ; plan "Bank 1": sprite sheets   (GFX1.BIN)
RAM_GAMES       equ #C5             ; plan "Bank 2": game cabinets (era packs)
RAM_BG          equ #C6             ; plan "Bank 3": clean playfield copy for sprite restore
RAM_TEXT        equ #C7             ; firmware RAM copy + all text (TEXT.BIN)
BANK_WINDOW     equ #4000

; ---- firmware sandwich (disk.asm) --------------------------------------------
; At boot the firmware's RAM is copied into extra bank 7; to use the disc the
; copy is put back for a moment and AMSDOS does the work.
FW_RAM          equ #A600           ; AMSDOS + firmware variables, jumpblocks, stack
FW_RAM_LEN      equ #1A00
FW_COPY         equ #C000           ; where bank 7 sits under RAM_FWSAVE
FW_VEC_COPY     equ FW_COPY+FW_RAM_LEN  ; &0000-&003F restart vectors
FW_REGS         equ FW_VEC_COPY+#40 ; BC', AF': the firmware keeps state there
FW_STACK        equ #C000
FW_BUF          equ #8000           ; 2K AMSDOS file buffer (in screen B)
FW_NAME         equ #8800           ; file name, above &4000 for the ROMs
FW_DATA         equ #8900           ; save file contents

; ---- CRTC ---------------------------------------------------------------------
CRTC_SELECT     equ #BC
CRTC_WRITE      equ #BD
CRTC_R12_C000   equ #30             ; display start &C000
CRTC_R12_8000   equ #20             ; display start &8000

; ---- PPI ----------------------------------------------------------------------
PPI_A           equ #F4
PPI_B           equ #F5             ; bit 0 = VSYNC
PPI_C           equ #F6
PPI_CTRL        equ #F7

; ---- Memory map ---------------------------------------------------------------
ENGINE_ORG      equ #0040           ; engine runs from here once relocated
STACK_TOP       equ #4000           ; stack grows down from &3FFF
SCREEN_A        equ #C0             ; high byte of screen buffer A
SCREEN_B        equ #80             ; high byte of screen buffer B

; ---- Screen layout ------------------------------------------------------------
SCR_BYTES       equ 80              ; bytes per line (R1 = 40)
PLAY_LINES      equ 160             ; Mode 0 playfield: lines 0-159
SPLASH_ADDR     equ #4000           ; title picture in bank &C6 (until the shop is drawn)
HUD_ROW         equ 20              ; Mode 1 HUD: character rows 20-24
HUD_ROWS        equ 5

; ---- Raster split -------------------------------------------------------------
; The gate array raises 6 interrupts per frame, 52 lines apart. Slot 0 is the
; one 2 lines into VSYNC; slot 4 lands ~22 lines above line 160, where the
; handler burns time (later: the music player) and then flips to Mode 1.
SPLIT_SLOT      equ 4

; ---- Room ---------------------------------------------------------------------
ROOM_W          equ 10              ; cells
ROOM_H          equ 10
TILE_BYTES_W    equ 8               ; 16 Mode 0 pixels
TILE_H          equ 16              ; lines

; =============================================================================
; Macros
; =============================================================================

; RAMCFG cfg -- page a RAM configuration in (clobbers BC)
macro RAMCFG cfg
        ld bc,#7F00+{cfg}
        out (c),c
mend
