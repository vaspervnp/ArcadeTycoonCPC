# Arcade Tycoon: Ufadiko -- Amstrad CPC 6128
# Needs: rasm, iDSK, python3 + Pillow. Art is made with Aseprite (make sprites).

ASM      = rasm
IDSK     = iDSK
PYTHON   = python3
DSK      = build/ufadiko.dsk

ASSET_PNG = assets/tiles.png assets/cabinets.png assets/cursor.png assets/people.png \
            assets/sign.png
ASSET_OUT = build/tiles.bin build/gfx1.bin build/gfx_equ.asm \
            build/font.bin build/strings.asm build/palette.asm
SRC       = $(wildcard src/*.asm)

# Emulators (override on the command line or in the environment)
RVM      ?= RetroVirtualMachine
WINAPE   ?= /mnt/c/WinAPE/WinAPE.exe

all: $(DSK)

# PNG + font + strings -> CPC data
$(ASSET_OUT) &: $(ASSET_PNG) tools/build_assets.py tools/font_data.py src/strings.txt
	$(PYTHON) tools/build_assets.py

# rasm writes build/engine.bin through the SAVE directive in main.asm
build/engine.bin: $(SRC) $(ASSET_OUT)
	$(ASM) src/main.asm -o build/rasmoutput -s -void

# BASIC loader as an AMSDOS ASCII file: CR+LF lines, ^Z terminated
build/ufadiko.bas: src/loader.bas
	mkdir -p build
	sed 's/$$/\r/' $< > $@
	printf '\032' >> $@

$(DSK): build/engine.bin build/ufadiko.bas
	rm -f $(DSK)
	$(IDSK) $(DSK) -n > /dev/null
	$(IDSK) $(DSK) -i build/ufadiko.bas -t 0 -f > /dev/null
	$(IDSK) $(DSK) -i build/gfx1.bin   -t 1 -c 4000 -e 4000 -f > /dev/null
	$(IDSK) $(DSK) -i build/engine.bin -t 1 -c 4000 -e 4000 -f > /dev/null
	$(IDSK) $(DSK) -l
	@echo 'Built $(DSK)  --  on the CPC: RUN"UFADIKO'

# Re-draw the art in Aseprite (batch mode). With the Aseprite MCP server, run
# tools/make_sprites.lua through run_lua_script instead (see README).
sprites:
	aseprite -b --script-param assets=assets --script tools/make_sprites.lua

# Headless boot test + screenshots (uses ~/cpcemu, see tools/test_headless.py)
test: $(DSK)
	$(PYTHON) tools/test_headless.py

# Real emulators
run-rvm: $(DSK)
	$(RVM) -b=cpc6128 -i $(DSK) -c='run"ufadiko\n'

run-winape: $(DSK)
	$(WINAPE) "$$(wslpath -w $(DSK))" /A:UFADIKO

clean:
	rm -f build/*.bin build/*.asm build/*.bas build/*.dsk build/*.sym build/*.png

.PHONY: all sprites test run-rvm run-winape clean
