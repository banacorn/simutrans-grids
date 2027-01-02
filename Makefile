SIMUTRANS_TAG := 125.0.1
SIMUTRANS_REPO := https://github.com/simutrans/simutrans.git
SRC := build/simutrans-src
MAKEOBJ := build/makeobj
MAKEOBJ_OSTYPE := $(if $(filter Darwin,$(shell uname -s)),mac,linux)
ICONS_PAK := build/grids-icons.pak
GAME := build/simutrans
GAME_DIR := build/game
PAKSET_URL := https://github.com/Flemmbrav/Pak192.Comic/releases/download/V0.7.2/pak192-comic.zip
PAKSET_SHA256 := eb9d0d4c0b791fc40b41b5b476bee57f4f29dd56147af869f723e18a11ed9b5b

SERVERSET := build/serverset
SERVERSET_URL := https://github.com/Flemmbrav/Pak192.Comic/releases/download/V0.7.2/pak192.comic-serverset.zip
SERVERSET_SHA256 := 0551dfc1c5cb9a89eb7db1355c99bb62f045956d16267ca53284eefafed529ed
PAKSET := build/workshop/pak192.comic-grids

.DEFAULT_GOAL := all
.PHONY: all pakset lint check test test-pakset test-steam benchmark install uninstall

all: $(MAKEOBJ) $(ICONS_PAK)

$(SRC):
	mkdir -p build
	git clone --depth 1 --branch $(SIMUTRANS_TAG) $(SIMUTRANS_REPO) $(SRC)

# makeobj's own Makefile adds the libpng include path to CFLAGS only, but the
# .cc files are compiled with CXXFLAGS.
$(MAKEOBJ): | $(SRC)
	printf '%s\n' 'OSTYPE = $(MAKEOBJ_OSTYPE)' 'OPTIMISE = 1' 'CXXFLAGS += $$(shell pkg-config --cflags libpng)' > $(SRC)/config.default
	$(MAKE) -C $(SRC)/src/makeobj
	cp $(SRC)/build/default/makeobj/makeobj $(MAKEOBJ)

# The game without graphics, for the tests. It builds next to makeobj with its own
# config and folder. OSTYPE is linux because mac needs OSX/osx.mk, which the
# source does not have. revision.h is written here because make 3.81 cannot parse
# the line in the source's Makefile that writes it. MSG_LEVEL 4 makes the game log
# every toolbar button, which the toolbar test counts. A change in this Makefile
# rebuilds the game, because the config may have changed.
$(GAME): Makefile | $(SRC)
	printf '%s\n' 'BACKEND = posix' 'OSTYPE = linux' 'OPTIMISE = 1' 'MULTI_THREAD = 1' 'MSG_LEVEL = 4' \
		'CFLAGS += $$(shell pkg-config --cflags libpng)' \
		'CXXFLAGS += $$(shell pkg-config --cflags libpng)' \
		'LDFLAGS += $$(shell pkg-config --libs-only-L libpng)' > $(SRC)/config.headless
	echo '#define REVISION' > $(SRC)/src/simutrans/revision.h
	$(MAKE) -C $(SRC) CFG=headless -j$$(getconf _NPROCESSORS_ONLN)
	cp $(SRC)/build/headless/sim $(GAME)

# The game folder for the tests: the base data from the source, and the pakset. It
# is put together under another name, so a broken download leaves no half of it.
$(GAME_DIR): | $(SRC)
	rm -rf build/game.part
	mkdir -p build/game.part
	curl -fL -o build/pak192-comic.zip $(PAKSET_URL)
	echo "$(PAKSET_SHA256)  build/pak192-comic.zip" | shasum -a 256 -c -
	cp -R $(SRC)/simutrans/. build/game.part/
	unzip -q build/pak192-comic.zip -d build/game.part
	rm build/pak192-comic.zip
	mv build/game.part $(GAME_DIR)

# The edition of pak192.comic that Steam ships. It has more in it than the one above.
$(SERVERSET):
	rm -rf build/serverset.part
	mkdir -p build/serverset.part
	curl -fL -o build/pak192.comic-serverset.zip $(SERVERSET_URL)
	echo "$(SERVERSET_SHA256)  build/pak192.comic-serverset.zip" | shasum -a 256 -c -
	unzip -q build/pak192.comic-serverset.zip -d build/serverset.part
	rm build/pak192.comic-serverset.zip
	mv build/serverset.part/pak192.comic-serverset $(SERVERSET)
	rmdir build/serverset.part

# The pakset for the Steam Workshop.
pakset: all | $(SERVERSET)
	scripts/pakset.sh $(SERVERSET) $(ICONS_PAK) $(PAKSET)

$(ICONS_PAK): icons/grids-icons.dat icons/grids.png $(MAKEOBJ)
	$(MAKEOBJ) pak192 $@ icons/grids-icons.dat

# actionlint also runs shellcheck on the scripts inside the workflows.
lint:
	shellcheck scripts/*.sh
	actionlint

check: all
	@expected="Makeobj version $$(sed -n 's/^#define MAKEOBJ_VERSION "\(.*\)"$$/\1/p' $(SRC)/src/simutrans/simversion.h) for Simutrans $(SIMUTRANS_TAG) and higher"; \
	actual="$$($(MAKEOBJ) | head -n 1)"; \
	if [ "$$actual" = "$$expected" ]; then echo "ok: makeobj version"; \
	else echo "FAIL: makeobj version"; echo "  expected: $$expected"; echo "  actual:   $$actual"; exit 1; fi
	@cursor() { printf '%s\n' '   CURS' "      TEXT '$$1'" "      TEXT ''" '      IMG1' '         IMG' '         IMG' '         IMG'; }; \
	expected="$$(echo ' ROOT'; cursor GridsRoads; cursor GridsStops; cursor GridsStation; cursor GridsBlockPosts; cursor GridsClearPosts; cursor GridsBusLine; cursor GridsUpgrade; \
		printf '%s\n' '   MENU' "      TEXT 'GridsMenu'" "      TEXT ''" '      IMG1' '         IMG')"; \
	actual="$$($(MAKEOBJ) dump $(ICONS_PAK) | sed -n 's/^\( *\)[0-9]* *\([A-Z0-9]*\)-node ([a-z]*) *[0-9]* bytes\(.*\)$$/\1\2\3/p')"; \
	if [ "$$actual" = "$$expected" ]; then echo "ok: $(ICONS_PAK) holds the seven tool icons with their marker and the menu icon"; \
	else echo "FAIL: $(ICONS_PAK)"; echo "expected:"; echo "$$expected"; echo "actual:"; echo "$$actual"; exit 1; fi
	@python3 -B scripts/test_menuconf.py
	@python3 -B scripts/test_install.py
	@python3 -B scripts/test_runner.py
	@python3 -B scripts/test_pakset.py
	@python3 -B scripts/test_downloads.py
	@python3 -B scripts/test_workshop_item.py
	@python3 -B scripts/test_workflows.py

test: all $(GAME) | $(GAME_DIR)
	scripts/test.sh $(GAME) $(GAME_DIR)

# The toolbars of the pakset for the Steam Workshop.
test-pakset: pakset $(GAME) | $(GAME_DIR)
	scripts/test.sh --pakset $(GAME) $(GAME_DIR) $(PAKSET)

test-steam: all
	scripts/test.sh

# What a click of each tool costs. The results are in git, so git diff shows what a
# change of the tool does to them.
benchmark: all $(GAME) | $(GAME_DIR)
	scripts/test.sh $(GAME) $(GAME_DIR) benchmark
	sed -n 's/^.*benchmark: //p' build/test-stop_cost_flat.log build/test-stop_cost_hills.log \
		build/test-stop_cost_tracks.log > benchmark/results.txt
	cat benchmark/results.txt
	sed -n 's/^.*benchmark: //p' build/test-grid_cost_flat.log build/test-grid_cost_hills.log > benchmark/grid-results.txt
	cat benchmark/grid-results.txt
	sed -n 's/^.*benchmark: //p' build/test-station_cost_flat.log build/test-station_cost_hills.log \
		build/test-station_cost_turned.log build/test-station_cost_rough.log > benchmark/station-results.txt
	cat benchmark/station-results.txt
	sed -n 's/^.*benchmark: //p' build/test-post_cost_flat.log build/test-post_cost_hills.log \
		build/test-post_cost_rough.log > benchmark/post-results.txt
	cat benchmark/post-results.txt
	sed -n 's/^.*benchmark: //p' build/test-line_cost_flat.log > benchmark/line-results.txt
	cat benchmark/line-results.txt
	sed -n 's/^.*benchmark: //p' build/test-upgrade_cost_flat.log > benchmark/upgrade-results.txt
	cat benchmark/upgrade-results.txt

install: all
	scripts/install.sh install

uninstall:
	scripts/install.sh uninstall
