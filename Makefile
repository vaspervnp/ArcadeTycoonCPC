# Arcade Tycoon: Ufadiko -- Amstrad CPC 6128
# Needs: rasm, iDSK, python3 + Pillow. Art is made with Aseprite (make sprites).

ASM      = rasm
IDSK     = iDSK
PYTHON   = python3
DSK      = build/ufadiko.dsk

ASSET_PNG = assets/tiles.png assets/games.png assets/items.png assets/pinballs.png \
            assets/cursor.png assets/people.png \
            assets/sign.png assets/splash.png
ERA_PACKS = build/era82.bin build/era86.bin build/era90.bin build/era95.bin build/era00.bin
ASSET_OUT = build/tiles.bin build/gfx1.bin build/gfx_equ.asm $(ERA_PACKS) \
            build/font.bin build/strings_equ.asm build/text.bin build/palette.asm \
            build/splash.bin
MUSIC_OUT = build/music.asm build/music_cfg.asm
SRC       = $(wildcard src/*.asm)

# Emulators (override on the command line or in the environment)
RVM      ?= RetroVirtualMachine
WINAPE   ?= /mnt/c/WinAPE/WinAPE.exe

all: $(DSK)

# PNG + font + strings -> CPC data
$(ASSET_OUT) &: $(ASSET_PNG) tools/build_assets.py tools/font_data.py src/strings.txt
	$(PYTHON) tools/build_assets.py

# rasm writes build/engine.bin through the SAVE directive in main.asm
# the tunes (AKG song data for the Arkos player)
$(MUSIC_OUT) &: tools/music.py
	$(PYTHON) tools/music.py

build/engine.bin: $(SRC) $(ASSET_OUT) $(MUSIC_OUT)
	$(ASM) src/main.asm -o build/rasmoutput -s -void

# BASIC loader (AMSDOS ASCII): REVIVE8BIT's screen in its own inks while the
# game loads, held 10 s or until SPACE
build/ufadiko.bas: tools/make_loader.py assets/revive8b.txt assets/revive8b.scr
	$(PYTHON) tools/make_loader.py

$(DSK): build/engine.bin build/ufadiko.bas assets/revive8b.scr
	rm -f $(DSK)
	$(IDSK) $(DSK) -n > /dev/null
	$(IDSK) $(DSK) -i build/ufadiko.bas -t 0 -f > /dev/null
	cp assets/revive8b.scr build/REVIVE8B.SCR
	$(IDSK) $(DSK) -i build/REVIVE8B.SCR -t 1 -c C000 -e C000 -f > /dev/null
	$(IDSK) $(DSK) -i build/gfx1.bin   -t 1 -c 4000 -e 4000 -f > /dev/null
	$(IDSK) $(DSK) -i build/text.bin   -t 1 -c 5C00 -f > /dev/null
	$(IDSK) $(DSK) -i build/splash.bin -t 1 -c 4000 -f > /dev/null
	$(IDSK) $(DSK) -i build/engine.bin -t 1 -c 4000 -e 4000 -f > /dev/null
	for f in $(ERA_PACKS); do $(IDSK) $(DSK) -i $$f -t 1 -c 4000 -f > /dev/null; done
	$(IDSK) $(DSK) -l
	@echo 'Built $(DSK)  --  on the CPC: RUN"UFADIKO'

# Re-draw the art in Aseprite (batch mode). With the Aseprite MCP server, run
# tools/make_sprites.lua through run_lua_script instead (see README).
sprites:
	aseprite -b --script-param assets=assets --script tools/make_sprites.lua
	aseprite -b --script-param assets=assets --script tools/make_skyline.lua

# Headless boot test + screenshots (uses ~/cpcemu, see tools/test_headless.py)
test: $(DSK)
	$(PYTHON) tools/test_headless.py

# CPCEC on all five CRTC types (needs ~/tools/cpcec, see tools/cpcectest.py)
cpcec: $(DSK)
	$(PYTHON) tools/cpcectest.py

# The manuals: screenshots in both languages (headless emulator), then
# docs/manual_en.md and manual_gr.md printed to PDF by a headless Chrome/Edge.
# `make manuals` only re-prints the PDFs.
docs: $(DSK)
	$(PYTHON) tools/manual_shots.py
	$(PYTHON) tools/make_manuals.py

manuals:
	$(PYTHON) tools/make_manuals.py

# A ten-minute captioned video of the game in English (build/video/)
video: $(DSK)
	$(PYTHON) tools/make_video.py

# Real emulators
run-cpcec: $(DSK)
	$(HOME)/tools/cpcec/cpcec -m2 $(DSK)

run-rvm: $(DSK)
	$(RVM) -b=cpc6128 -i $(DSK) -c='run"ufadiko\n'

run-winape: $(DSK)
	$(WINAPE) "$$(wslpath -w $(DSK))" /A:UFADIKO

clean:
	rm -f build/*.bin build/*.asm build/*.bas build/*.dsk build/*.sym build/*.png

.PHONY: all sprites test cpcec docs manuals video run-cpcec run-rvm run-winape clean
