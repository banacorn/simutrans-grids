# simutrans-grids

A private Simutrans mod made of scripted tools, for Simutrans 125.0.1 from Steam on macOS, with the pak192.comic pakset. Each tool is a Squirrel script with its own toolbar button.

[grids.md](grids.md) describes the grid block. [notes.md](notes.md) holds what we learned about the game, the measurements, and what is still open.

## Layout

```
tool/shared.nut               the helpers that all tools share
tool/grid_block.nut           the logic of the road tool of a block
tool/stop_block.nut           the logic of the stop tool
tool/station_block.nut        the logic of the train station tool
tool/station_upgrade.nut      the logic of the station upgrade tool
tool/grid_map.nut             the facts about the map that the border post and bus line tools share
tool/post_places.nut          the places of border posts, which the two border post tools share
tool/post_ring.nut            how border posts change the land, what they cost, and how they are built
tool/block_posts.nut          the logic of the border post tool of a block
tool/clear_posts.nut          the logic of the tool that removes border posts
tool/city_line.nut            the logic of the bus line tool of a city
tool/<name>/tool.nut          a tool's script
tool/<name>/description.tab   a tool's settings: title, tooltip, type, menu, icon
icons/                        icon images and their makeobj definition (*.dat)
scripts/                      install, build and test scripts
workshop/                     files for the pakset on the Steam Workshop, and the npm packages of its release
tests/<name>/scenario.nut     an in-game test scenario, with its own map
tests/helpers.nut             the helpers that the scenarios share
benchmark/                    scenarios that measure the tools, and their results
build/                        generated files (Simutrans source, makeobj, paks); not tracked
```

## How a tool gets a button

- Its `description.tab` sets `menu=grids`. Every tool with that menu shows up in the Grids toolbar, which the Grids button in the main toolbar opens.
- Its `description.tab` sets `icon=<name>`, naming a cursor object in the repo's icon pak. Image 0 is the cursor and image 1 is the toolbar icon, 32×32 each. Image 2 is the marker that `mark_tile` puts on the map, as large as a tile. A tool with no icon gets no button.

## Build, install and test

Requirements: a C++ compiler (Apple clang, or g++ on Linux), `make`, `pkg-config`, libpng and bzip2 to build `makeobj` and, for `make test`, the game itself from source. `make install` and `make test-steam` also need Simutrans and pak192.comic from Steam (app 434520) on a Mac.

| Command | What it does |
|---|---|
| `make` | Fetches the Simutrans 125.0.1 source into `build/` if missing, builds `makeobj`, and compiles the icon pak. |
| `make pakset` | Builds `build/workshop/pak192.comic-grids`: pak192.comic 0.7.2 as Steam ships it, with the tools and the Grids toolbar in it. The first run downloads the pakset (173 MB). |
| `make lint` | Checks the shell scripts with `shellcheck` and the GitHub workflows with `actionlint`. It needs both programs: `brew install shellcheck actionlint`. |
| `make check` | Checks the build output, the toolbar script, the installer, the test runner, the pakset script, the checksums of the pakset downloads and the pinned versions in the GitHub workflows by exact comparison. The scripts run on a temporary folder. |
| `make install` | Links the tools and the icon pak into the user addons folder and adds the Grids toolbar. Safe to run again. |
| `make uninstall` | Removes the links and restores `menuconf.tab` from its backup. |
| `make test` | Installs the mod into a test copy of the game and checks the toolbars that the game builds. Then runs the scenarios in `tests/`, four at a time, each in a game of its own with a separate user folder in `build/test-user`. This takes about 10 seconds. It runs all scenarios even if some fail, and lists the failed ones at the end. It uses a build of Simutrans 125.0.1 without graphics, so no window opens, and its own game folder, `build/game`, so it does not need Steam. The first run builds the game and downloads pak192.comic 0.7.2 (162 MB). |
| `make test-pakset` | Builds the pakset of `make pakset`, starts the game of `make test` with it, and checks the toolbars that the game builds. |
| `make benchmark` | Measures credits and script operations per click on 18 blocks for the grid tool, 27 for the stop tool, 36 for the station tool, 18 clicks of the two border post tools for a block, 7 clicks of the bus line tool, and 7 clicks of the station upgrade tool. Grid results go to `benchmark/grid-results.txt`, stop results to `benchmark/results.txt`, station results to `benchmark/station-results.txt`, border post results to `benchmark/post-results.txt`, bus line results to `benchmark/line-results.txt` and station upgrade results to `benchmark/upgrade-results.txt`. Run it after a change to one of these tools so `git diff` shows what got cheaper or dearer. It uses the same game as `make test`, and takes a few seconds. |
| `make test-steam` | Runs the same scenarios in the Steam game, one at a time. A game window opens for a few seconds per scenario. |

GitHub runs `make lint`, `make check`, `make test`, `make benchmark` and `make test-pakset` on every push to a branch other than `master` (`.github/workflows/test.yml`). On `master` it only builds, to fill the cache of the game and the paksets that all branches use. The run fails if the benchmark results in git do not match, so commit the new results with the change to the tool. A failed run keeps the logs of the games as the artifact `test-logs`.

### Releasing

The Steam Workshop has our own copy of pak192.comic, because a Workshop addon cannot add a toolbar. To release a commit, push a version tag:

```sh
git tag v0.1.0
git push origin v0.1.0
```

GitHub then runs the tests, uploads the pakset of `make pakset` with `steamcmd`, and uses the tag as the change note (`.github/workflows/release.yml`).

The first release is different:

- It makes a new, hidden item. Make it public on its Steam page.
- It sets the `pakset` tag, without which the game does not install the item. Approve the sign-in in the Steam app on your phone.
- The summary of the run shows the item's ID. Commit it to `workshop/item_id` before the next release, or that release makes a second item.
- If only the tag job failed, use "Re-run failed jobs". "Re-run all jobs" would make a second item.

The workflow needs three secrets: `STEAM_USERNAME`, `STEAM_PASSWORD`, and `STEAM_CONFIG_VDF`. The last one is the content of `config.vdf` after a login with `steamcmd`. The file is in `~/Library/Application Support/Steam/config` on a Mac, and in `~/Steam/config` on Linux. If Steam no longer accepts it, log in again and replace the secret.

### How the install works

- Tools and the icon pak are **symlinked** into `~/Library/Simutrans/addons/pak192.comic/`. Edits in the repo take effect after a game restart, with no reinstall.
- The game reads that folder only when you start pak192.comic with **"load with addons"**.
- The Grids toolbar is added to the Steam copy of `pak192.comic/config/menuconf.tab`, because the game reads that file only from the pakset folder. It has to be toolbar 16, so the pakset's own toolbars 16 and up are renumbered. The original is kept as `menuconf.tab.grids-backup`. A Steam update can reset the file: run `make install` again.
- The game writes some files (logs, `squirrel_types_ai.awk`) into each tool folder, which means into the repo.

### Starting the game outside Steam

`make test-steam` starts the game binary directly, which needs two things Steam normally provides:

- `DYLD_LIBRARY_PATH` pointing at `~/Library/Application Support/Steam/Steam.AppBundle/Steam/Contents/MacOS`. The game's SDL2 is `sdl2-compat`, which loads Steam's `libSDL3.dylib`.
- `SteamAppId=434520` and `SteamGameId=434520`, or the game crashes when it unlocks an achievement.

## Workflow

- `master` holds the shared setup. Each feature is built on its own branch.
- Each branch's plan is in `.git/plans/<branch>.md`. Git doesn't track that file, so it stays on this machine.

## Paths

- Game: `~/Library/Application Support/Steam/steamapps/common/Simutrans`
- User folder (settings, saves, `simu.log`, addons): `~/Library/Simutrans`
