#!/usr/bin/env python3
"""Record the game's tunes as WAV files (the headless emulator has no audio).

    python3 tools/render_music.py [seconds]   -> build/music_title.wav, _shop, _ending

Boots build/ufadiko.dsk in the headless emulator, reads the AY-3-8912's
registers once a frame while a song plays, and synthesises what the chip
would put out: three square-wave tones at 1 MHz / (16 * period), the noise
generator, the mixer and the logarithmic volume steps. (No envelopes: the
songs don't use the hardware envelope.)
"""
import os
import sys
import wave

import array

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_headless as t  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RATE = 22050
FRAME = RATE // 50
CLOCK = 1_000_000
# AY volume levels (log steps), 0-15
VOL = [0, .0137, .0205, .0291, .0423, .0618, .0847, .1369, .1691, .2647,
       .3527, .4499, .5704, .6873, .8482, 1.0]


def lfsr(n):
    """The AY noise generator's 17-bit LFSR output bits."""
    out = bytearray(n)
    r = 1
    for i in range(n):
        out[i] = r & 1
        bit = (r ^ (r >> 3)) & 1
        r = (r >> 1) | (bit << 16)
    return out


NOISE = lfsr(1 << 17)


def synth(frames):
    """frames: list of 16-register snapshots, one per 1/50 s -> int16 samples."""
    out = []
    phase = [0.0, 0.0, 0.0]
    npos = 0.0
    for r in frames:
        mix = r[7]
        nstep = CLOCK / (16 * max(1, r[6] & 31)) / RATE
        chans = []
        for ch in range(3):
            per = r[2 * ch] | ((r[2 * ch + 1] & 15) << 8)
            step = CLOCK / (16 * max(1, per)) / RATE if per >= 5 else 0.0
            chans.append((step, not (mix >> ch) & 1, not (mix >> (ch + 3)) & 1,
                          VOL[r[8 + ch] & 15]))
        for _ in range(FRAME):
            n = NOISE[int(npos) & 0x1FFFF]
            npos += nstep
            acc = 0.0
            for ch, (step, tone_on, noise_on, vol) in enumerate(chans):
                if vol == 0:
                    continue
                level = True
                if tone_on and step:
                    phase[ch] = (phase[ch] + step) % 1.0
                    level = phase[ch] < 0.5
                if noise_on:
                    level = level and n
                if level:
                    acc += vol
            out.append(acc)
    mean = sum(out) / len(out)
    peak = max(abs(v - mean) for v in out) or 1
    return array.array("h", (int((v - mean) / peak * 0.9 * 32767) for v in out))


def record(c, seconds):
    frames = []
    for _ in range(seconds * 50):
        c.run_frames(1)
        frames.append(c.psg_regs())
    return frames


def write(name, samples):
    path = os.path.join(ROOT, "build", f"music_{name}.wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(samples.tobytes())
    print("wrote", os.path.relpath(path, ROOT))


def main():
    seconds = int(sys.argv[1]) if len(sys.argv) > 1 else 30
    sym = t.symbols()
    songs = {}
    for line in open(os.path.join(ROOT, "build", "music.asm")):
        if line.startswith("SONG_"):
            name, _, value = line.split()
            songs[name] = int(value)

    c = t.boot(sym, choice=None)                       # title page: title tune
    write("title", synth(record(c, seconds)))
    # the other songs: start each from a scrap of code while the title waits
    for name in ("SHOP", "ENDING"):
        code = bytes([0x3E, songs["SONG_" + name],     # ld a,song
                      0xCD, sym["music_play"] & 255, sym["music_play"] >> 8,
                      0x18, 0xFE])                     # jr $
        c.run_code(0x3E00, code, frames=1)
        write(name.lower(), synth(record(c, seconds)))


if __name__ == "__main__":
    main()
