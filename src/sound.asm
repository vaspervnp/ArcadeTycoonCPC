; =============================================================================
; sound.asm -- music and sound effects (low RAM: the interrupt runs them)
;
; Music: the Arkos Tracker AKG player (playerakg.asm, unmodified) plays the
; songs in build/music.asm (written by tools/music.py). It is stepped from the
; VSYNC interrupt, fifty times a second, so it keeps time through slow frames
; and the disc pages alike, and it can never be re-entered: the player moves
; SP into the song while it reads.
;
; Effects: a tracker replay writes every PSG register on every tick, so an
; effect is written *after* it on the same interrupt and simply has the last
; word. Effects only use channel C (the drums in the shop tune) and keep the
; tones of A and B switched on in the mixer, so the melody and bass go on.
; The game only asks: sfx_play fills in the effect and writes its length
; last, and the length is what arms it, so the interrupt never sees half an
; effect. A police alert plays a two-tone siren on C for as long as it lasts.
;
; Everything here lives below &4000 and touches nothing above it: the
; interrupt can land while any bank is paged in.
; =============================================================================

; mixer (R7): 0 = on. Tones A and B always on; bit 6 (PSG port A = keyboard
; input) always 0.
MIX_TONE_C      equ %00111000
MIX_NOISE_C     equ %00011100
MIX_BOTH_C      equ %00011000

; effects (index into sfx_tab)
SFX_COIN        equ 0
SFX_BUY         equ 2
SFX_SELL        equ 5
SFX_ERROR       equ 6
SFX_REPAIR      equ 7
SFX_BREAK       equ 9
SFX_DIG         equ 10
SFX_BELL        equ 11
SFX_HIDE        equ 13
SFX_RAID        equ 14
SFX_BLEEP       equ 16
SFX_KICK        equ 17
SFX_NONE        equ #FF

SIREN_HI        equ 150                 ; periods of the two siren tones
SIREN_LO        equ 200

; -----------------------------------------------------------------------------
; psg_set -- A = register, E = value. Destroys AF, BC.
; -----------------------------------------------------------------------------
psg_set:
        ld bc,#F400
        out (c),a                       ; PPI A = register number
        ld bc,#F6C0
        out (c),c                       ; latch it
        ld bc,#F600
        out (c),c
        ld b,#F4
        out (c),e                       ; PPI A = value
        ld bc,#F680
        out (c),c                       ; write it
        ld bc,#F600
        out (c),c
        ret

; psg_silence -- all three volumes to 0
psg_silence:
        ld e,0
        ld a,8
        call psg_set
        ld a,9
        call psg_set
        ld a,10
        jp psg_set

; -----------------------------------------------------------------------------
; music_play -- A = song (SONG_*): start it, if the radio is on
; music_stop -- silence (the song is remembered for music_toggle)
; music_toggle -- M: radio on / off
; -----------------------------------------------------------------------------
music_play:
        ld (music_song),a
        ld a,(radio_off)
        or a
        jr nz,music_stop
        di
        ld a,(music_song)
        ld hl,music_data
        call PLY_AKG_Init
        ld a,1
        ld (music_on),a
        ei
        ret

music_stop:
        di
        xor a
        ld (music_on),a
        call PLY_AKG_Stop
        ei
        ret

music_toggle:
        ld a,(radio_off)
        xor 1
        ld (radio_off),a
        ld a,(music_song)
        jr music_play

; sound_pause / sound_resume -- around the firmware sandwich (disk.asm): the
; firmware's interrupt does not step the player, so hold the chip silent
sound_pause:
        di
        ld a,(music_on)
        ld (music_held),a
        xor a
        ld (music_on),a
        ld (sfx_len),a
        ld (siren_on),a
        call psg_silence
        ei
        ret

sound_resume:
        ld a,(music_held)
        ld (music_on),a
        ret

; -----------------------------------------------------------------------------
; music_tick -- one 50 Hz step, from the VSYNC interrupt. Destroys everything.
; -----------------------------------------------------------------------------
music_tick:
        ld a,(music_on)
        or a
        call nz,PLY_AKG_Play
        ; fall through: the effect (or the siren) has the last word

; -----------------------------------------------------------------------------
; sfx_update -- step the running effect on channel C
; -----------------------------------------------------------------------------
sfx_update:
        ld a,(sfx_len)
        or a
        jr z,.siren
        dec a
        ld (sfx_len),a
        jr nz,.on
        ld a,(sfx_next)                 ; chained to another part?
        cp SFX_NONE
        jr z,.off
        call sfx_load
        jr .on
.off:   ld e,0                          ; channel C silent; the player takes
        ld a,10                         ; the chip back on its next tick
        jp psg_set

.on:    ld a,(sfx_mix)                  ; the player wrote its own mixer and
        ld e,a                          ; noise pitch a moment ago
        ld a,7
        call psg_set
        ld a,(sfx_per)                  ; noise pitch = the period's low bits
        and 31
        ld e,a
        ld a,6
        call psg_set
        ld hl,(sfx_per)
        ld de,(sfx_step)
        add hl,de
        ld (sfx_per),hl
        ld e,l
        ld a,4
        call psg_set
        ld a,(sfx_per+1)
        and #0F
        ld e,a
        ld a,5
        call psg_set
        ld a,(sfx_len)                  ; fade out over the last few ticks
        ld b,a
        add a,a
        add a,b
        ld b,a
        ld a,(sfx_vol)
        cp b
        jr c,.v
        ld a,b
.v:     ld e,a
        ld a,10
        jp psg_set

.siren: ld a,(alarm)                    ; police on the way: hi-lo on C
        or a
        jr z,.nosiren
        ld (siren_on),a
        ld e,MIX_TONE_C
        ld a,7
        call psg_set
        ld a,(frame_count)
        and 16
        ld e,SIREN_HI
        jr z,.hi
        ld e,SIREN_LO
.hi:    ld a,4
        call psg_set
        ld e,0
        ld a,5
        call psg_set
        ld e,11
        ld a,10
        jp psg_set
.nosiren:
        ld a,(siren_on)                 ; just stopped: let go of channel C
        or a
        ret z
        xor a
        ld (siren_on),a
        jp .off

; sfx_load -- A = effect: its fields into sfx_*, the length last
sfx_load:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl                       ; 8 bytes per effect
        ld de,sfx_tab
        add hl,de
        ld de,sfx_mix
        ld bc,6
        ldir                            ; mixer, volume, period, step
        ld a,(hl)
        inc hl
        ld b,(hl)
        ld (sfx_len),a                  ; length (arms it)
        ld a,b
        ld (sfx_next),a
        ret

; -----------------------------------------------------------------------------
; sfx_play -- A = effect: start it, cutting off whatever was playing
; arcade_bleep -- an arcade bleep at a random pitch, unless something is playing
; -----------------------------------------------------------------------------
sfx_play:
        push bc
        push de
        push hl
        push af
        xor a
        ld (sfx_len),a                  ; disarm while the fields change
        pop af
        call sfx_load
        pop hl
        pop de
        pop bc
        ret

arcade_bleep:
        ld a,(sfx_len)
        or a
        ret nz
        ld a,SFX_BLEEP
        call sfx_play
        call rand
        and 63
        add a,40
        ld (sfx_per),a
        ret

; mixer, volume, period, step, length, next part
sfx_tab:
        db MIX_TONE_C, 13 : dw 100, -2 : db 5, SFX_COIN+1          ; coin: ding-
        db MIX_TONE_C, 13 : dw 75, 0 : db 9, SFX_NONE              ;       -ding
        db MIX_NOISE_C, 14 : dw 3, 0 : db 3, SFX_BUY+1             ; ka-
        db MIX_TONE_C, 14 : dw 50, 0 : db 4, SFX_BUY+2             ;   -chi-
        db MIX_TONE_C, 14 : dw 40, 0 : db 12, SFX_NONE             ;      -ing
        db MIX_TONE_C, 12 : dw 90, 6 : db 12, SFX_NONE             ; sell: falling
        db MIX_TONE_C, 13 : dw 650, 10 : db 12, SFX_NONE           ; error: buzz
        db MIX_NOISE_C, 12 : dw 2, 1 : db 8, SFX_REPAIR+1          ; repair: ratchet
        db MIX_TONE_C, 12 : dw 120, -10 : db 6, SFX_NONE           ;   and a chirp
        db MIX_TONE_C, 14 : dw 200, 25 : db 20, SFX_NONE           ; break: bwoop
        db MIX_NOISE_C, 15 : dw 31, 0 : db 25, SFX_NONE            ; dig: rumble
        db MIX_TONE_C, 12 : dw 80, 0 : db 6, SFX_BELL+1            ; bell: ding-
        db MIX_TONE_C, 12 : dw 100, 0 : db 10, SFX_NONE            ;       -dong
        db MIX_NOISE_C, 12 : dw 4, 2 : db 14, SFX_NONE             ; hide: whoosh
        db MIX_NOISE_C, 15 : dw 10, 0 : db 6, SFX_RAID+1           ; raid: crash
        db MIX_TONE_C, 15 : dw 300, 30 : db 20, SFX_NONE           ;   and a groan
        db MIX_TONE_C, 8 : dw 60, -4 : db 5, SFX_NONE              ; arcade bleep
        db MIX_BOTH_C, 15 : dw 900, 60 : db 5, SFX_NONE            ; a kick: thud

; ---- the player and the songs -------------------------------------------------
        include "../build/music_cfg.asm"
        include "playerakg.asm"
        include "../build/music.asm"
