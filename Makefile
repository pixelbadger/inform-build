# Inform 7 on a truecolor terminal: the toolchain, the AnsiGlk interpreter,
# and the games in projects/.
#
#   make              build the interpreter and every game (fetching and
#                     building the Inform toolchain first if it's missing)
#   make toolchain    fetch and build inweb, intest and inform at pinned tags
#   make interpreter  build ansiglk/glulxe-ansi
#   make games        build build/*.ulx
#   make test         smoke-test the games in a pseudo-terminal
#   make play         play the Amiga story (Boing, Invaders, Brass Halls)
#   make site         build the web version into build/site (needs
#                     Emscripten's emcc on PATH, and npm)
#   make serve        build the site and serve it on http://localhost:8000
#   make clean        remove build output (keeps the toolchain checkouts)

PYTHON = python3
BUILD = build
I7C = scripts/i7c.sh
INFORM7 = inform/inform7/Tangled/inform7
INFORM6 = inform/inform6/Tangled/inform6
GLULXE_SRC = inform/inform6/Tests/Assistants/dumb-glulx/glulxe
INTERP = ansiglk/glulxe-ansi
GAMES = $(BUILD)/Boing.ulx $(BUILD)/GlkProbe.ulx

# Brass Halls is an extension generated from projects/brass-halls into the
# Boing project's materials folder (the name has spaces, so make never
# names it as a target).
BRASS_SRC = projects/brass-halls/brass_halls.ni projects/brass-halls/maps.py \
  projects/brass-halls/make_extension.py
BRASS_EXT = projects/Boing.materials/Extensions/Anonymous/Brass Halls.i7x

all: interpreter games

toolchain: $(INFORM7) $(INFORM6)

$(INFORM7) $(INFORM6):
	scripts/bootstrap-toolchain.sh

$(GLULXE_SRC)/glulxe.h:
	scripts/bootstrap-toolchain.sh fetch

interpreter: | $(GLULXE_SRC)/glulxe.h
	$(MAKE) -C ansiglk

games: $(GAMES)

$(BUILD):
	mkdir -p $@

$(BUILD)/Boing.ulx: projects/Boing.inform/Source/story.ni $(BRASS_SRC) | toolchain $(BUILD)
	$(PYTHON) -I projects/brass-halls/make_extension.py "$(BRASS_EXT)"
	$(I7C) projects/Boing.inform $@

$(BUILD)/GlkProbe.ulx: projects/GlkProbe.inform/Source/story.ni | toolchain $(BUILD)
	$(I7C) projects/GlkProbe.inform $@

test: all
	scripts/smoke-test.sh

# ---- The web version ----

SITE = $(BUILD)/site
XTERM = web/node_modules/@xterm

web/node_modules/.package-lock.json: web/package.json
	cd web && npm install --no-audit --no-fund
	touch $@

site: games web/node_modules/.package-lock.json | $(GLULXE_SRC)/glulxe.h
	$(MAKE) -C ansiglk web
	rm -rf $(SITE)
	mkdir -p $(SITE)/vendor $(SITE)/stories
	cp web/index.html web/style.css web/app.js $(SITE)/
	cp ansiglk/glulxe-ansi.mjs ansiglk/glulxe-ansi.wasm $(SITE)/
	cp $(GAMES) $(SITE)/stories/
	cp $(XTERM)/xterm/lib/xterm.js $(XTERM)/xterm/css/xterm.css \
	  $(XTERM)/addon-fit/lib/addon-fit.js $(XTERM)/addon-webgl/lib/addon-webgl.js \
	  $(SITE)/vendor/
	touch $(SITE)/.nojekyll
	@echo "Site ready in $(SITE)"

serve: site
	cd $(SITE) && $(PYTHON) -m http.server 8000

play: all
	$(INTERP) $(BUILD)/Boing.ulx

clean:
	rm -rf $(BUILD)
	rm -rf projects/*.inform/Build projects/*.inform/Index projects/*.materials
	rm -f projects/*.inform/manifest.plist projects/*.inform/Metadata.iFiction \
	  projects/*.inform/Release.blurb
	$(MAKE) -C ansiglk clean

.PHONY: all toolchain interpreter games test play site serve clean
