# CLAUDE.md

Night-market pachinko roguelike prototype. Godot 4.8, GDScript, GL Compatibility renderer,
720×1280 portrait, physics at 120 Hz. `README.md` (Traditional Chinese) is the detailed design log,
one section per version. Read the section for whatever system you touch.

## Project layout

- **Entry scene: `Game.tscn`** → `scripts/v4/game.gd`. Only `scripts/v4/` is live code.
- Legacy, keep untouched: `Build.tscn` + `scripts/build_main.gd` (v3.1), `Main.tscn` + `scripts/main.gd` (v1.3),
  `scripts/parts_db.gd`, `scripts/run_state.gd`.
- `scripts/v4/` modules:
  - `geom.gd`: shared geometry constants (board, grid, rail, ball, launch). The single source of truth for drawing and physics.
  - `part_db.gd`: `PARTS` (29 animals + the `stone` seed peg), `REGIONS` (sky / land / sea), `SCHOOLS` (3 starter decks: nail / split / mult).
    Use `DB.def(id)`, never raw `PARTS[id]`. Shop, codex and decks use `DB.card_ids()` (excludes `wild` entries such as `stone`).
  - `part_geom.gd`: shape → footprint / collider / outline (`circle rect poly arc badge rotor field zone`).
    Collider and drawing must use the same size source: `rotor` and `arc` use the data size (`DB.def` w/h), not the rotated footprint, so any angle matches what is drawn.
  - `board.gd`: grid occupancy, part bodies, seed pegs, frame, spotlight boost, pockets.
  - `ball_mgr.gd`: ball lifecycle, collisions, field effects, stuck rescue, settlement, trails, path recording.
  - `score_mgr.gd`, `deck_mgr.gd`: combo and multipliers; draw / discard / reshuffle.
  - `ball_db.gd`: ball types (`TYPES`, `SPECIALS`).
  - `animal_art.gd`: draws animal features from a part's `look` dict (`back` / `front` / `flock` / `pocket`), layered on the shape body.
  - `comic.gd`: palette and drawing helpers (`rrect`, `rrect_outline`, `rays`, …).
  - `game.gd` (~3900 lines): state machine, input, **all** UI and FX drawing, coins, shop, codex, boss levels.
- `tests/`: headless sims and regression scenes, screenshot scenes, `make_font.py`.
- `shots/`: verification screenshots (committed).
- `docs/`: **published GitHub Pages web build** (committed on purpose). `docs/v11`, `v12`, `v13` are old builds.
- `addons/godot_ai/`: Godot AI MCP plugin (editor plugin + `_mcp_game_helper` autoload). Not game code.

## Core rules / conventions

- **Everything is procedural.** All visuals are `_draw()` calls and all colliders are built at runtime.
  The only asset is `assets/ui_font.otf`. Don't add image or texture assets, and don't build nodes in `.tscn` for game objects.
- **Data-driven parts and balls.** Parts are animals. A new part is one entry in `part_db.gd` `PARTS` (`shape`, `w/h` in _design cells_,
  shape params, `bounce/kick`, `pts/combo/eff/...`, `cat`, `region`, `look`), plus optionally a `SCHOOLS[i].deck` entry.
  A new ball type is one entry in `ball_db.gd` `TYPES` plus its id in `SPECIALS`. Ball behavior dispatches on the type's `eff`
  (cached as meta `beff`) and reads its numbers with `BDB.param(id, key, default)`; never branch on a ball id.
  Don't special-case them in `board` or drawing code.
  All balls share `BALL_MASS` (0.70) and the default physics material (v4.41, restored in v4.78): a ball type must not change speed or bounciness, so don't add per-type `mass`/`mat_bounce`/`bounce`/`friction`.
- **Grid density:** `G.GS = 2`. Part data uses design cells; `DB.def()` multiplies `w,h` by `GS` (board is 28×38 cells,
  `CELL = 610/30`). Anything placed or scattered on the grid (pegs, coins, ban zones, arc-blocked area) must scale by `GS`.
  Tooltips still show design-cell sizes.
- **Regions (v4.39):** the board is split by rows into sky (rows 0–9), land (10–27) and sea (28–37) (`geom.gd` `REGION_*`).
  Each animal may only be placed inside its `region`; always check placement with `board.can_place(id, …)` (region + same-layer cells).
  Pockets are sea animals. Regions are spatial and independent of layers.
- **Three layers:** `L_TOP` (aux fields: eagle magnet and owl spotlight, which buff mid parts), `L_MID` (**the only colliding layer**),
  `L_BOTTOM` (pass-through fields + `zone` pockets). Occupancy is exclusive per layer, and layers may stack.
  `board.pocket_at()` only matches `shape == "zone"`.
- **Rotation:** free 0–359° in 15° steps (Q/E, wheel; R = 90°; tapping a placed animal rotates it 45° for touch screens). Footprint = ceil of the rotated AABB.
  Physics, occupancy and pocket checks use `raw_rect_of/raw_center_of`. `rect_of/center_of` include the visual knockback offset.
- **Launch rail is guided, not simulated:** the ball is frozen and moved along a precomputed polyline, then released tangentially.
  The first ball has zero spin, so its trajectory is deterministic. Don't turn the rail back into pure physics.
- **Physics callbacks:** never add or remove nodes inside `body_entered` and similar callbacks. Use `call_deferred`.
- **Anti-explosion caps:** keep them when you change scoring. They are: one effect per part per ball, ≤70 hits per ball, ≤96 hits per shot (including splits),
  ≤2 split depths, ≤6 balls, 10 s ball lifetime, stuck-nudge ×4, split balls score `0.45^depth` (`SPLIT_DECAY`).
  The landing formula lives only in `ball_mgr.ball_value()`; the in-flight HUD score calls it too.
- **Deck loop (v4.18, v4.53):** draw `DRAW_PER_BALL = 4` (if the draw pile runs short, reshuffle discard and top up at once).
  Placement is a **dispatch-point budget** per ball: `place_cap()` = school `dispatch` (`DB.dispatch_of`) + `place_extra`,
  each animal costs `DB.dp(id)` (`dp` field; `cost` is the shop price). Budget resets every ball; moving a placed animal is free;
  dragging an animal placed this ball back to the hand refunds it (`return_to_hand`). The placed card leaves the cycle; the rest go to discard on launch.
  On a new level, alive board blueprints return to the deck and discard reshuffles in. Unique parts must never duplicate.
  `tests/consume_test.tscn` and `tests/dispatch_test.tscn` guard this.
- **Determinism:** seed pegs, coins, loadouts, boss modifiers, shop shelves and the deck shuffle (`deck.reseed` at level start) use level-based RNG seeds, so the same level reproduces.
  Keep new randomness seeded the same way. In-flight randomness (splits, nudges, lucky, fuse burst, portals) and the shop
  use the unseeded global `randf()`, so `sim5` scores differ run to run; use `tests/ball_type_test.tscn` (seeded) for exact regressions.
- **Run structure:** 9 levels, and every 3rd is a boss (`BOSS_EVERY`, target ×`BOSS_TARGET_MUL`, random restrictions).
  Reaching the target ends the level immediately. Target = `TARGET_BASE × TARGET_GROW^(level-1)`.
- **Art style** (`comic.gd` palette): flat fills, thick ink outline `#17142b`, cabinet magenta `#d81b70`,
  neon cyan `#5fe3e8` **only for interactive things**, hard single-offset shadows, no gradients and no soft glow.
  Black text gets no outline.
- **UI text is Traditional Chinese.** The font is a **subset**: after adding any new CJK character to a `.gd` file,
  run `python tests/make_font.py` (needs `fontTools` and `C:\Windows\Fonts\NotoSansTC-VF.ttf`), or the glyph renders as missing.
  `tests/font_check.tscn` renders sample text so you can spot glyphs falling back to the system font.
- Code comments are written in Traditional Chinese; follow the surrounding style. Tabs for indentation, typed GDScript.

## Running / testing

`godot` below means the Godot 4.8 editor executable. It is not on PATH on this machine, so use its full path.

```
# Balance sim: greedy bot plays N levels, prints LEVEL / CLEAR / OVER / LAND (school 0/1/2)
godot --headless --fixed-fps 120 --path . "res://tests/sim5.tscn" -- school=0 levels=6

# Deck-cycle regression (expect CHECK1..6 OK)
godot --headless --fixed-fps 120 --path . "res://tests/consume_test.tscn"

# Ball-type regression (expect RESULT OK; seeded fingerprints must stay identical across refactors)
godot --headless --fixed-fps 120 --path . "res://tests/ball_type_test.tscn"

# Screenshot scenes (need a display; write to shots/)
godot --path . "res://tests/shots5.tscn"      # main UI set
godot --path . "res://tests/showcase.tscn"    # every part, scale/shape check
# others: boss_test, rot_test, grid_test, hitfx_test, tray_test, zoom_test, shop_shot

# Web export → docs/
godot --headless --path . --export-release "Web" docs/index.html
```

The Godot AI MCP (`godot-ai` server, editor plugin enabled) can also run the project, read logs and take screenshots
while the editor is open.

## Subagents

Project agents live in `.claude/agents/`. When a task touches one of these systems, **delegate it to the matching agent
without waiting to be asked** (this section is the user's standing request to do so):

| Agent | Use for |
|---|---|
| `ball-system` | balls: types, physics, launch rail, splits, stuck rescue, combo / multiplier / settlement scoring |
| `part-system` | animals and board: effects, colliders, footprint, regions, layers, hazards, pegs, deck, dispatch points |
| `relic-system` | 道具 = relics (抗爭道具): passive effects, hooks, relic shelf, prices, rarity, boss loot |
| `ui-ux` | every screen, input, HUD, tooltip, FX, UI copy, font |

Dispatching (main session):
- For any feature, behavior change or bug fix in the table, calling the agent is the **first step**: do not read the code or
  plan the change yourself first, the agent does that.
- Quick lookups, trivial edits (a typo, one constant) and work outside these systems (level targets, boss modifiers, export) stay in the main session.
- Cross-system work: split it by owner. Do the rules / data first, then hand the result to `ui-ux` for the screen.
- Never let two agents edit files at the same time if they share one. `game.gd` and `ball_mgr.gd` are shared by several agents,
  so run those one after another. Read-only questions may run in parallel.
- Agents start without this conversation: give them the goal, the user's constraints and any decision already made.
- The main session owns the version bump, `README.md` section, web export and commits.

Rules for every agent:
- When documents disagree: code > newest `README.md` section > this file > design docs / `openspec/specs`. Report stale docs you find.
- Stay in your own area. If the fix belongs to another system, report what is needed instead of changing it.
- Do not commit, push, bump the version, export to `docs/`, or stash / reset the working tree.
- Do not change balance numbers beyond what was asked; propose them instead.
- Run tests with the Godot console build, `D:\Desktop\程式\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe`
  (the first `.exe` is a folder). Run independent tests and the three `sim5` schools in parallel, at most about 4 at a time.
- Judge a test by its printed `RESULT` / `CHECK` lines, not the exit code (failing tests can exit 0).
  Known failures at v4.78: `hazard_test` `fence_break_free`, `relic_test` `hoof_speed`, `verb_test` `charge_any`,
  `move_test` 440/554. Anything beyond these is a regression. Update this list when they are fixed.
- Report back: files changed, behavior before / after, test results with numbers, new CJK characters or font rebuild,
  and anything left for another agent or for the README section.

## Version / commit workflow

Each feature ships as a version bump `v4.NN`. Follow the existing pattern:

1. Code change, plus a new `## v4.NN …` section appended to `README.md` (Chinese) describing the behavior,
   plus sim / regression numbers. Add or adjust a `tests/*_test` scene and `shots/` screenshot when visual.
   Regenerate the font if new characters were added.
   Commit: `v4.NN short english description`.
2. Re-export the web build into `docs/` and commit separately: `docs: export v4.NN web build`.

After balance-affecting changes, run `sim5` for all three schools (at least 3 levels) and report the scores.

**對話請用繁體中文回應我**
