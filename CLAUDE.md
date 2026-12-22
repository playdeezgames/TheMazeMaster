# CLAUDE.md

## Project

**The Maze Master** is TheGrumpyGameDev's 2023 dungeon crawl (Visual Basic, console), ported to Odin / `js_wasm32` on December 22, 2026. The original is in the git history up to `3bec263`. `QUIRKS.md` lists what was kept and what changed.

## Layout

- `game/` (package `game`, no JS): `world.odin` (maze, rooms, town, what is in them, all from one seed), `maps.odin` (the 2023 room maps as text), `game.odin` (`move` and `choose` fill a `View`), `screen.odin` (the map as characters and colors), `save.odin`. `game_test.odin` is `#+build !js`; a bot in it wins whole games.
- `src/web/main.odin` (`#+build js`): hands the view and the map to the page. Imports `maze:game` through `-collection:maze=.`.
- `web/index.html`: canvas map (font sheet `assets/dinobyte/`, lines drawn by the page), text and buttons, touch pad, square wave tunes, `localStorage` (`the-maze-master:save`, `:sound`), footer credits and back links, and a hidden LootLocker feedback link (`LL_KEY` empty: no LootLocker game yet, the author's call). `__BUILD__` is stamped by `tools/build.sh`.

## Commands

```bash
tools/test.sh               # native tests, wasm type check
tools/build.sh [--size]     # build/web
tools/make_shots.sh         # screenshots and cover from the real build (headless Chrome + tools/shot.html)
tools/pages.sh              # shipping build to docs/ for GitHub Pages; never commits or pushes
tools/ship.sh [--push]      # test, size build, zip; pushes to itch ONLY with --push. shippit.sh wraps it
```

## Rules (from the vault, `/home/yermom/git/bok-of-splorr/splorr`, `Home.md` first; note `Games/The Maze Master.md`)

- Never `git push` or ship unless the user says so ("push" is `git push`; "ship" is itch.io). One ship a day through Coxswain (`ship_today` first).
- The rats' number, the locks, the herrings that look like the MacGuffin and the one-in-six fights are the design: do not describe or "fix" them as problems.
- Graham Weldon (music) and mby (DINOBYTE) stay credited on the page and in the itch copy.
- Changing how the world is made or a saved field: raise `SAVE_VERSION`.
