# FIRING TABLE - an ENIAC artillery duel for the dual-screen Commodore 128
# Needs: ca65/ld65 (cc65), c1541 (VICE), cc, python3. macOS: brew install cc65 vice
export PATH := /opt/homebrew/bin:$(PATH)

CA65  = ca65
LD65  = ld65
C1541 = c1541
CFG   = src/linker/c128.cfg
AFLAGS = --cpu 6502 -g -I src -I build
B = build

LIBOBJ = $(B)/stub.o $(B)/vdc.o $(B)/screen.o $(B)/sys.o
GAMESRC = $(wildcard src/game/*.s)

.PHONY: all disk release test test-quick clean

all: disk

$(B):
	mkdir -p $(B)

$(B)/%.o: src/lib/%.s src/hw/*.inc src/lib/*.inc | $(B)
	$(CA65) $(AFLAGS) -o $@ $<

$(B)/chars.s $(B)/glyphs.inc: tools/mkchars.py | $(B)
	python3 tools/mkchars.py $(B)/chars.s
$(B)/tables.s tools/model/tables.c: tools/mktables.py | $(B)
	python3 tools/mktables.py $(B)/tables.s tools/model/tables.c

$(B)/chars.o: $(B)/chars.s
	$(CA65) $(AFLAGS) -o $@ $<
$(B)/tables.o: $(B)/tables.s
	$(CA65) $(AFLAGS) -o $@ $<
$(B)/main.o: $(GAMESRC) $(B)/glyphs.inc src/hw/*.inc src/lib/*.inc
	$(CA65) $(AFLAGS) -o $@ src/game/main.s

# main.o first after the stub: the ROM-copy code must sit below $4000.
# MAINTOP $7000: code + variables must end below the layer arrays.
$(B)/firing-table.prg: $(B)/stub.o $(B)/main.o $(B)/vdc.o $(B)/screen.o $(B)/sys.o $(B)/chars.o $(B)/tables.o $(CFG)
	$(LD65) -C $(CFG) -D MAINTOP=0x7000 -o $@ -m $(B)/firing-table.map -Ln $(B)/firing-table.lbl \
	  $(B)/stub.o $(B)/main.o $(B)/vdc.o $(B)/screen.o $(B)/sys.o $(B)/chars.o $(B)/tables.o

$(B)/firing-table.d64: $(B)/firing-table.prg
	rm -f $@
	$(C1541) -format "firing table,ft" d64 $@ -write $(B)/firing-table.prg "firing table" >/dev/null
$(B)/firing-table.d71: $(B)/firing-table.prg
	rm -f $@
	$(C1541) -format "firing table,ft" d71 $@ -write $(B)/firing-table.prg "firing table" >/dev/null

disk: $(B)/firing-table.d64 $(B)/firing-table.d71

$(B)/model: tools/model/cli.c tools/model/model.c tools/model/model.h tools/model/tables.c | $(B)
	cc -O2 -Wall -o $@ tools/model/cli.c tools/model/model.c tools/model/tables.c
$(B)/sweep: tools/model/sweep.c tools/model/model.c tools/model/model.h tools/model/tables.c | $(B)
	cc -O2 -Wall -o $@ tools/model/sweep.c tools/model/model.c tools/model/tables.c

# The release gate: every automated test (tests/run_release.py). A failing
# test blocks the release. Takes about an hour.
test:
	python3 tests/run_release.py
test-quick:
	python3 tests/run_release.py --quick

# Copies the images only if the last full gate passed for this exact PRG.
release: disk
	@grep -q '^Run .*, full, .*PASS' $(B)/logs/RESULTS.md || { echo "release blocked: run make test (full) first"; exit 1; }
	@grep -q "$$(shasum -a 256 $(B)/firing-table.prg | cut -c1-64)" $(B)/logs/RESULTS.md || { echo "release blocked: the PRG changed since make test"; exit 1; }
	mkdir -p release
	cp $(B)/firing-table.d64 $(B)/firing-table.d71 release/
	shasum -a 256 release/firing-table.d64 release/firing-table.d71 > release/SHA256SUMS

clean:
	rm -rf $(B)
