; =============================================================================
; disk.asm -- disc access through a "firmware sandwich" (low RAM)
;
; The game switches the firmware off at boot, but first the boot stub copies
; the firmware's RAM (&A600-&BFFF: AMSDOS and firmware variables, jumpblocks,
; stack; the &0000-&003F restart vectors; and BC', where the firmware keeps
; the gate array state) into extra bank 7. AF' is the firmware's "inside an
; interrupt" flag (carry) and must be clear when it runs. To read or write a
; file, fw_run:
;   1. puts that copy back (screen B is overwritten - the caller shows a
;      "loading" page on screen A first),
;   2. re-enables interrupts under the firmware and runs a job that calls
;      AMSDOS through the normal jumpblock,
;   3. copies the firmware RAM away again (it has changed: AMSDOS state), and
;      takes the machine back: our interrupt handler, ROMs off, our inks.
; AMSDOS's on-screen error messages are switched off (&BE78 = &FF); a failed
; job just returns carry clear.
;
; The firmware's timers do not get going again inside the sandwich (it was
; stopped mid-flight at boot), and AMSDOS waits on one of them for the drive
; motor to spin up. So fw_run spins the motor up itself - on, one second on
; our own frame clock - tells AMSDOS it is up to speed (&BE5F), and switches
; it off again afterwards.
;
; Jobs run with the firmware alive, so they live in low RAM and only use
; buffers above &4000 for anything AMSDOS reads (it runs with the lower ROM
; paged in over &0000-&3FFF).
; =============================================================================

CAS_IN_OPEN     equ #BC77
CAS_IN_CLOSE    equ #BC7A
CAS_IN_DIRECT   equ #BC83
CAS_OUT_OPEN    equ #BC8C
CAS_OUT_CLOSE   equ #BC8F
CAS_OUT_ABANDON equ #BC92
CAS_OUT_DIRECT  equ #BC98
AMSDOS_QUIET    equ #BE78           ; &FF: no "Retry, Ignore or Cancel" on screen
AMSDOS_MOTOR    equ #BE5F           ; non-zero: drive motor up to speed
MOTOR_PORT      equ #FA7E
MOTOR_FRAMES    equ 50              ; 1 s spin-up

; -----------------------------------------------------------------------------
; fw_run -- HL = job. Returns carry set if the job succeeded.
; -----------------------------------------------------------------------------
fw_run:
        ld (fw_job),hl
        call sound_pause                ; nobody steps the player in there
        ld bc,MOTOR_PORT                ; spin the drive up on our own clock
        ld a,1
        out (c),a
        ld b,MOTOR_FRAMES
.spin:  push bc
        call wait_frame
        pop bc
        djnz .spin
        di
        ld (fw_sp),sp
        ld bc,#7F00+RAM_FWSAVE          ; bank 7 at &C000
        out (c),c
        ld hl,FW_COPY
        ld de,FW_RAM
        ld bc,FW_RAM_LEN
        ldir
        ld hl,FW_VEC_COPY
        ld de,#0000
        ld bc,#40
        ldir
        ld bc,(FW_REGS)
        ld (fw_bc_alt),bc
        ld hl,(FW_REGS+2)
        ld (fw_af_alt),hl
        ld bc,#7F00+RAM_MAIN
        out (c),c
        ld sp,FW_STACK
        xor a                           ; AF': carry clear = "not inside an
        ex af,af'                       ; interrupt" for the firmware's handler
        ld bc,(fw_bc_alt)
        push bc
        exx
        pop bc
        exx
        ld a,#FF
        ld (AMSDOS_QUIET),a
        ld (AMSDOS_MOTOR),a             ; the motor is up to speed (see above)
        im 1
        ei
        ld hl,(fw_job)
        call .jump
        sbc a,a                         ; carry -> A = &FF
        ld (fw_ok),a
        di
        exx                             ; keep the firmware's registers
        push bc
        exx
        pop bc
        ld (fw_bc_alt),bc
        ex af,af'
        push af
        ex af,af'
        pop hl
        ld (fw_af_alt),hl
        ld bc,#7F00+GA_MODE0            ; ROMs off before reading &0000
        out (c),c
        ld bc,#7F00+RAM_FWSAVE
        out (c),c
        ld hl,FW_RAM
        ld de,FW_COPY
        ld bc,FW_RAM_LEN
        ldir
        ld hl,#0000
        ld de,FW_VEC_COPY
        ld bc,#40
        ldir
        ld bc,(fw_bc_alt)
        ld (FW_REGS),bc
        ld hl,(fw_af_alt)
        ld (FW_REGS+2),hl
        ld bc,#7F00+RAM_MAIN
        out (c),c
        ld bc,MOTOR_PORT                ; motor off
        xor a
        out (c),a
        ld sp,(fw_sp)
        ld a,#C3                        ; our interrupt handler again
        ld (#0038),a
        ld hl,irq
        ld (#0039),hl
        ld hl,ink_play
        call set_inks
        ld bc,#7F00+GA_MODE0+GA_RESET_INT
        out (c),c
        im 1
        ei
        call sound_resume
        ld a,(fw_ok)
        rla                             ; carry = success
        ret
.jump:  jp (hl)

; set_name -- HL = 0-terminated name -> FW_NAME, B = its length
set_name:
        ld de,FW_NAME
        ld b,0
.l:     ld a,(hl)
        or a
        ret z
        ld (de),a
        inc hl
        inc de
        inc b
        jr .l

; -----------------------------------------------------------------------------
; jobs (run under the firmware by fw_run)
; -----------------------------------------------------------------------------

; job_load_bank -- the named file into bank (fw_bank) at (fw_dest)
job_load_bank:
        ld a,(fw_name_len)
        ld b,a
        ld hl,FW_NAME
        ld de,FW_BUF
        call CAS_IN_OPEN
        ret nc
        ld hl,(fw_dest)
        ld a,(fw_bank)
        ld b,#7F
        ld c,a
        out (c),c
        call CAS_IN_DIRECT
        push af
        ld bc,#7F00+RAM_MAIN
        out (c),c
        call CAS_IN_CLOSE
        pop af
        ret

; job_save -- FW_DATA (save_len bytes) to UFADIKO.SAV
job_save:
        ld a,(fw_name_len)
        ld b,a
        ld hl,FW_NAME
        ld de,FW_BUF
        call CAS_OUT_OPEN
        ret nc
        ld hl,FW_DATA
        ld de,SAVE_LEN
        ld bc,0
        ld a,2                          ; binary
        call CAS_OUT_DIRECT
        jr nc,.bad
        jp CAS_OUT_CLOSE
.bad:   call CAS_OUT_ABANDON
        or a
        ret

; job_load -- UFADIKO.SAV into FW_DATA
job_load:
        ld a,(fw_name_len)
        ld b,a
        ld hl,FW_NAME
        ld de,FW_BUF
        call CAS_IN_OPEN
        ret nc
        ld hl,FW_DATA
        call CAS_IN_DIRECT
        push af
        call CAS_IN_CLOSE
        pop af
        ret

; -----------------------------------------------------------------------------
; disk_load_era -- A = era: stream its cabinets into bank &C5.
; Carry set on success.
; -----------------------------------------------------------------------------
disk_load_era:
        push af
        ld e,a                          ; 10 bytes per name
        add a,a
        add a,a
        add a,e
        add a,a
        ld e,a
        ld d,0
        ld hl,era_names
        add hl,de
        call set_name
        ld a,b
        ld (fw_name_len),a
        pop af
        ld de,ERA_PACK_SIZE             ; dest = GFX_GAME + era * ERA_PACK_SIZE
        ld hl,GFX_GAME
        or a
        jr z,.d
        ld b,a
.m:     add hl,de
        djnz .m
.d:     ld (fw_dest),hl
        ld a,RAM_GAMES
        ld (fw_bank),a
        ld hl,job_load_bank
        jp fw_run

; disk_load_splash -- the title picture back into bank &C6 (the ending)
disk_load_splash:
        ld hl,splash_name
        call set_name
        ld a,b
        ld (fw_name_len),a
        ld hl,SPLASH_ADDR
        ld (fw_dest),hl
        ld a,RAM_BG
        ld (fw_bank),a
        ld hl,job_load_bank
        jp fw_run

splash_name:
        db "SPLASH.BIN",0

era_names:
        db "ERA82.BIN",0
        db "ERA86.BIN",0
        db "ERA90.BIN",0
        db "ERA95.BIN",0
        db "ERA00.BIN",0

save_name:
        db "UFADIKO.SAV",0

; disk_save -- the save block (copied to FW_DATA by the caller) to disc
disk_save:
        ld hl,save_name
        call set_name
        ld a,b
        ld (fw_name_len),a
        ld hl,job_save
        jp fw_run

; disk_load -- the save file into FW_DATA
disk_load:
        ld hl,save_name
        call set_name
        ld a,b
        ld (fw_name_len),a
        ld hl,job_load
        jp fw_run
