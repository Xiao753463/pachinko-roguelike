# Pachinko Roguelike — Prototype 0.9.2

A small Godot 4 prototype of the core pachinko loop, laid out like a real machine:
a return lane and 天レール, a 中央役物 with an LCD, 風車, 寄り rails, a ヘソ, a
大入賞口 that opens for 大当たり rounds, and a 持玉 / 出玉 ball economy. On top of
that sits a **run structure**: pick a character, clear six stages, and take
one upgrade card after each.

## 中文快速上手（zh-TW）

玩家只負責發射鋼珠；誇張的連鎖反應來自**角色 / 鋼珠 / 道具 / 機台改造**四軸的組合。
整個盤面用 `_draw()` 程序化繪製，物理體也是即時生成，唯一的外部素材是 LCD 動畫雪碧圖與中文字型。

- 畫面 **720×1280（9:16）**，場上最多 30 顆球，每 0.1 秒可發射一顆
- 一輪 **6 關**，目標是**手上的持玉**（65→280），達標就過關、過關三選一強化
- 三位角色各帶一款專屬鋼珠（静謐玉／暴走玉／賭博玉），開局持玉 50 顆
- 鋼珠會隨自身連鎖數由白轉紅，連鎖 10 會發火並推開周圍的球

**直接玩（免安裝）**：`docs/` 就是匯出好的 Web 版。
GitHub repo 的 Settings → Pages → Source 選 **Deploy from a branch**，
Branch `main`、Folder `/docs`，存檔後網址是 `https://<帳號>.github.io/<repo>/`。
第一次載入要抓 32 MB 的 `index.wasm`，慢一點是正常的。

> `docs/index.html` **不能雙擊開**（`file://` 會被 CORS 擋掉），一定要透過 http(s)。

**本機執行**：安裝 [Godot 4.8](https://godotengine.org/download)（標準版，不需 .NET），
匯入 `project.godot` 後按 F5。

**重新匯出 Web 版**（先安裝 4.8 匯出模板到 `%APPDATA%\Godot\export_templates\4.8.stable\`）：

```powershell
godot --headless --path . --import
godot --headless --path . --export-release "Web" docs/index.html
```

`export_presets.cfg` 的輸出路徑已指向 `docs/index.html`，匯出完 commit 就會更新 Pages。

以下為英文開發文件，內含所有調參與量測紀錄。

## Requirements
- Godot 4.8 (project is configured for the GL Compatibility renderer)
- Physics runs at **120 Hz**. At the default 60 Hz the ball can tunnel through the
  return lane. Do not lower `[physics] common/physics_ticks_per_second`.

## Run
1. Open `project.godot` in Godot.
2. Press F5 to run the project.

## Controls
- **Click a character card** (or press 1 / 2 / 3) on the title screen to start.
- **Click / tap anywhere on the machine to fire one ball** (the phone-style input);
  the power bar itself is the exception - clicking it drags the power slider.
- Drag/click the power bar at the bottom to adjust launch power.
- Press Space to fire one ball. Shots are paced at **0.1 s** and up to **30**
  balls can be on the table at once.
- After each stage clear, **click one of the three cards** (or press 1 / 2 / 3).
- Press R to restart the whole run at any time.

## Machine layout (top to bottom)
- **天レール / 戻り球**: the ball is launched up the right-hand lane, rides a
  short **70°** arc in the top-right corner and leaves the chute **20° nose-up**
  (70° in this code base means 20° above horizontal: 90° = flat, >90° = nose-down,
  <90° = nose-up). So it is genuinely *lobbed*: it rises another 30-40 px, then
  falls in a parabola that carries it 300-450 px across the board and onto the
  nail field somewhere in the left half. Getting that arc meant three things:
  the rail had to come **down** (arc centre y=218, mouth y≈149) because a nose-up
  exit needs 40-75 px of clear air and it used to sit 8 px under the ceiling;
  the arc had to be **shortened 30%** (100°→70°, 97.7→68.4 px) plus the straight
  chute trimmed (66→46 px) so the whole rail is 114 px instead of 164 px; and the
  old **end lip is gone** - with a nose-up exit its round lower end sat exactly in
  the ball's climb path and ate the vertical velocity (measured (594,136):
  v=(-903,-270) → (-897,5)). To stop ricochets falling back into the now upward-
  facing mouth, the bottom rail of the chute is extended 8 px along the tangent:
  a ball leaving normally rides over it, a ball coming back lands on it and rolls
  off to the left.
- **中央役物**: a raised block with a sloped roof (nothing can perch on it). Its
  LCD shows the 大当たり round counter.
- **風車** x4: freely spinning bumpers that scatter the descending ball. The two
  lower ones sit clear of the 寄り rails: parked right on top of a rail they
  formed a V-shaped pocket that pinned balls forever.
- **一般入賞口** x4: 3 balls each.
- **ヘソ (始動口)**: 3 balls each and one lottery spin per entry.
- **寄り**: two rails that gather the lower field toward the ヘソ.
- **大入賞口 (アタッカー)**: 15 balls per ball caught. Closed outside a
  jackpot ("CLOSED"), where it is pure pass-through: no score, no consumption.
- **アウト口**: everything else drains and is lost.

## Rules
- You start with **50 持玉** (flat, every character). 出玉 counts every ball paid
  out, 持玉 is what you can still fire; 入賞 pays **2** (3 with 払い出し強化).
- ヘソ entry triggers a lottery at **1/25** (**1/10** as 阿蓮 with 賭博玉).
  A win starts a 大当たり: **4 rounds**, each open for 12 s or until 10 balls are
  caught, with a 1.2 s pause between rounds.
- The run is **6 stages**, and the goal is the **持玉 tray itself**: clear the
  moment 持玉 reaches 65 / 95 / 130 / 170 / 220 / 280. No clock (v0.9.1).
- The run ends only when you run out of 持玉 with no ball in play and no round
  running (`GAME OVER`, 持玉が尽きた).
- The HUD shows 持玉, 出玉, the stage target, 場上 (balls in play), the live 連鎖
  and its multiplier, 大当り count, ベース (the share of fired balls returned
  by 一般入賞口 + ヘソ) and a neutral 経過 elapsed-time readout.

## Roguelike run (four axes)
Content and numbers live in **`scripts/run_state.gd`**; `main.gd` keeps owning the
physics and just asks that object for the current values. Nothing here touches
the cabinet geometry except the 機台 cards, which really do rebuild the board.

| Axis | What it changes | Content |
| --- | --- | --- |
| 角色 | jitter / launch speed / lottery odds / free shots | 3 |
| 鋼珠 | the ball you fire (bounce, split, recycle, +1 signature ball per character) | 4 + 3 |
| 道具 | stackable passives, most keyed to 連鎖 | 12 (2-3 stack cap each) |
| 機台 | physically rebuilds pegs / 風車 / 入賞口 / 寄り | 4 |

- **玉職人・小夜** — jitter ×0.45, 50 持玉, signature **静謐玉** (a further ×0.4
  spread, and 4 % of nail hits hand back 1 玉). The readable, repeatable pick.
- **暴走・鐵雄** — launch speed +10 %, every 4th shot is free, 50 持玉, signature
  **暴走玉** (one nail counts as *two* chain links, so 発火 arrives twice as fast).
- **賭徒・阿蓮** — ヘソ lottery 1/25 → 1/15, 50 持玉, signature **賭博玉**
  (a further ×0.7 ⇒ **1/10**). Fewer balls returned, more 大当たり.

Signature balls carry `"exclusive": true`, which keeps them out of the draft pool:
they belong to the character, not to the pickup list.

Draft cards are drawn from one weighted pool (`RunState.weighted_pick`), three at
a time: balls you do not own yet, relics still under their stack cap, cabinets not
yet installed. Owning a relic already scales its weight to 0.55 so the offers keep
producing new shapes instead of one stacked stat.

**連鎖 (chain) is per ball.** Each ball carries its own `chain` counter in its
meta and the HUD shows the best chain still alive on the board, so the number dies
with the ball that earned it. An entry pays `3 × combo_mult` where
`combo_mult = 1 + 0.2 × 連鎖共鳴 + 0.02 × min(chain, 50)`, i.e. at most 2.0× base,
2.6× fully stacked. The first version used one global 1.6 s combo window instead:
with ten balls on the table it never broke, `best_combo` hit 375-564 and the run
paid 2170 玉 in 297 shots (ベース 103%). Per-ball chains measure 7-16.

**Chain shockwave**: every 10th link in one ball's chain pushes every other ball
within 58 px by +130 px/s and pops a cyan ring. This is what makes a deep chain one
ball's business become the whole board's - balls start chains for each other
instead of each one grinding its own.

Physically it is deliberately cheap: a chain counter in `set_meta`, a distance
check in `body_entered`, and the existing fx array for the ring.

### Stage curve (current, v0.9.2: the goal is 持玉, not 出玉)
| Stage | 1 | 2 | 3 | 4 | 5 | 6 |
| --- | --- | --- | --- | --- | --- | --- |
| 持玉 target | 65 | 95 | 130 | 170 | 220 | 280 |

`STAGE_TARGETS` now means **held balls**, so the number you chase and the number
you can lose are the same one. Start is a flat 50 for every character, the clear
bonus is 15, and 入賞 pays 2 (`pay_general()` / `pay_start()`), which puts ベース
at 42-97 % depending on character and power.

v0.9.1 removed the per-stage countdown (`STAGE_TIMES` / `stage_time()` are gone).
A stage ends the moment 持玉 reaches its target, and the **only** way to lose is
running out of balls with the table empty and no 大当たり running.

**Measured (headless auto-play, power 0.55, always card 1)**: all three
characters clear all six stages - 阿蓮 92.8 s, 小夜 108.4 s, 鐵雄 141.6 s. At
power 0.42 鐵雄 still clears (137 s) and at 0.70 he clears in 216 s, so the run
is winnable but no longer a free walk: the slower, higher-power route really does
take longer. Earlier version for contrast (v0.9.1, 出玉 targets, pay 3): cleared
in 146.7 s while *gaining* balls the whole way, 持玉 279 → 1358.

Balance history worth keeping, because each step was measured:
- Original 720×900 board, timers live: auto-play died on stage 4-5, ベース 35-40 %.
- Targets halved for the 9:16 board (see *Display scale*): died on stage 4 after
  ~130-165 s, ベース ~100 %.
- Timers removed (v0.9.1): cleared all six in 147 s, ベース 96-135 %, 持玉 279→1358.
- Pay 3 → 2 and the goal moved to 持玉 with a 50-ball start (v0.9.2): ベース
  42-97 %, every character clears in 93-142 s at power 0.55.
  The global combo multiplier was doing all the work.
- `[120,200,300,420,560,750]` + timers `[40…70]`: died on stage 6 with 219/750.
  The ramp was steeper than the draft could keep up with.
- Timers alone were not enough: 弾性玉 at bounce 0.96 left ten balls orbiting
  forever, so the field hit its cap and the shot rate collapsed (出玉 174 → 280
  over 45 s). Bounce 0.9 restores the rate without killing the bounce.

## Tuning (top of `scripts/main.gd`)
| Constant | Value | Meaning |
| --- | --- | --- |
| `LAUNCH_SPEED_MIN` / `MAX` | 1546 / 1820 | Launch speed range (px/s) - includes the 9:16 energy compensation |
| `LAUNCH_JITTER_SPEED` | 0.012 | ±1.2% speed spread per shot |
| `LAUNCH_JITTER_X` / `_Y` | 1.5 / 1.0 | Muzzle position spread (px) |
| `FIRE_COOLDOWN` | 0.10 | Minimum time between shots (s) |
| `MAX_ACTIVE_BALLS` | 30 | Balls allowed on the table at once |
| `ARC_CENTER` | (636, 218) | Centre of the 天レール arc; exit height = y−56 |
| `ARC_DEGREES` | 70 | 天レール sweep (90 = flat exit, 70 = 20° nose-up) |
| `ARC_RADII` | 40 / 72 | Inner/outer rail radius (32 px channel) |
| `CHUTE_LENGTH` | 46 | Straight exit chute after the arc |
| `FEED_BOUNCE` | 0.02 | Rail restitution (low = the ball slides, not ricochets) |
| `START_BALLS` | 250 | 持玉 at start |
| `TARGET_WON` | 600 | 出玉 needed to win |
| `PAY_GENERAL` / `PAY_START` / `PAY_ATTACK` | 3 / 3 / 15 | Payout per pocket |
| `START_ODDS` | 25 | Lottery odds per ヘソ entry |
| `JACKPOT_ROUNDS` / `ROUND_BALL_LIMIT` | 4 / 10 | 大当たり structure |
| `ROUND_OPEN_SECONDS` | 12 | Open time per round |

`START_ODDS` is far friendlier than a real machine (1/319) so a session lasts a
few minutes instead of an evening; the rest of the economy follows the real
structure rather than real payout ratios.

## Verification notes
Measured over the last full runs (headless, 120 Hz, auto-fire):

- Launch range 1280-1600 px/s gets the ball round the 70° arc, and the top of
  that range is what changed: with a 20° nose-up mouth, 2050 px/s leaves the mouth
  at ~1300 px/s and the parabola simply flies over the whole board into the left
  wall (53/17/30 became 67/10/22 and 一般 fell to 9%). The ceiling speed was
  therefore cut to 1600 (mouth ~700-900 px/s), which is the fastest that still
  lands the ball on the nail field. The rail is built from 18 straight pieces on
  purpose: with 40 pieces the seams produced dead spots (1900 px/s failed every
  time) even though the channel geometry was identical.
- 戻り玉 (a shot that ricochets off a nail, re-enters the chute mouth and comes
  back down the lane) is **~4-6%** of shots. A nose-up mouth faces the playfield,
  so it invites returns much more than the old nose-down one (1.2%); the 8 px
  bottom-rail overhang is what keeps it there - 14 px ballooned wedged balls to
  7 per run, no overhang gave 6.5%.
- Balls inside the guide (lane → arc → chute) switch to their own collision
  layer, so they pass through each other there. Without that, firing every 0.1 s
  into one 32 px channel meant the follower punted the leader back down the lane:
  14% of shots "missed" for no visible reason.
- The arc eats speed: the ball reaches the top of the lane at ~1100-1300 px/s but
  leaves the mouth at roughly 700-1000 px/s depending on how it clips the outer
  rail at the lane/arc elbow. That scatter, plus the shallow angle at which the
  ball meets the nails, is why the same power still cannot aim a shot.
- At full power the lob rises **~60 px** above the mouth (apex y≈87, 12 px clear
  of the ceiling at y=75) before gravity brings it down onto the nail field - that
  is the visible parabola. Weaker shots rise 20-30 px.
- The column along the right wall (x 622-665) is nail-free by construction, so a
  ball flicked up there falls straight to the drain: about 7-16% of shots. A ramp
  from the wall back into the field fixes that but hands the right 一般入賞口 a
  stream of balls (一般 jumped from ~13% to ~28%), so it is deliberately not
  installed.
- Because the mouth now points up at 20°, the drop point is far more sensitive to
  power than before - that is the one new thing the player can actually use. Over
  one 300 s run the balls reached y=400 in three roughly equal bands:
  left third **46%**, centre **19%**, right third **35%**.
- **The 20° lob is a geometric trade, not a tuning miss.** On a 610 px board with
  the mouth at y≈149, a 700-900 px/s exit at 20° up travels 300-450 px before it
  comes back down to nail height, so the ball always crosses most of the board and
  lands left of centre. To drop it in the middle the exit speed has to fall to
  ~450-500 px/s, but below ~1100 px/s at the lane the ball no longer has enough
  energy to get round the arc at all. Faster = further left is the whole aiming
  model now.
- 一般入賞口 ~13-19%, ヘソ ~21-25% of shots (ベース ~35-40%). Measured economy
  run at this geometry: 600 出玉 reached in **122 s / 290 shots**, 持玉 grew
  250 → 563. Still over 1 ball returned per shot, so 持玉 only ever grows; lower
  `PAY_GENERAL` / `PAY_START` to 2 if the machine should be able to beat the
  player.
- Wedged balls: 0-2 per run (≤1%).
- Tried and rejected: raising the nail field to `PEG_TOP` 148 so it catches the
  lob earlier - 戻り jumped to 12.9% and 一般 fell to 7.4%.

## 中央役物 LCD animation
The centre unit's screen plays a looping animation of a girl holding a ball. It is
baked from a 5.2 s portrait clip into a single spritesheet, so the game needs no
video decoder and no addon:

1. ffmpeg pulls the clip at **12 fps** and crops the 1176×1584 frame to a
   1176×826 band (y 30-856: head to the hand holding the ball) so the aspect
   matches the LCD, then scales to **200×141** (the screen itself is 158×111, so
   there is a little headroom against upscaling blur at the 1.5-1.8× display).
2. The frame list is played **forward then reversed** (122 frames, no duplicated
   turn-around) because the original clip is a slow push-in: its last frame is
   nothing like its first, and a straight loop snapped very visibly. The
   palindrome reads as zoom-in / zoom-out and joins seamlessly.
3. The frames are tiled 12 across into `assets/lcd_sheet.png` (2400×1551). The
   game draws one region per frame with `draw_texture_rect_region`.

Constants at the top of `main.gd` (`LCD_SHEET`, `LCD_COLS`, `LCD_FPS`,
`LCD_FRAMES`, `LCD_FRAME_SIZE`) describe the sheet; `_load_lcd_sheet()` prefers
`load()` on the imported texture and falls back to `Image.load_from_file()` so the
scene also runs when the editor has never imported the PNG. The frame index
advances in `_process()`, and the whole board is redrawn every frame anyway, so no
extra node or timer is involved. During a 大当たり the video stays visible and a
compact `大当たり ROUND n/4  x/10球` strip plus a pulsing gold bezel is layered on
top; outside a round the screen is pure video.

## Collision & pocket particles
Sparks fly on every meaningful contact and every pocket entry. They are a flat
array of dictionaries in `main.gd` (`fx`, capped at `FX_MAX` 460), not
`GPUParticles2D`: a hit needs no node, no emitter and no allocation beyond one
dictionary, which matters when ten balls are drumming the nail field.

- **Hits**: each ball's `body_entered` (the same `contact_monitor` the stuck
  detector already uses) reports what it touched. Nails get white sparks and a
  three-layer glow flash, 風車 get a blue-white burst plus a ring, the centre unit
  a violet puff. Rails and walls are deliberately silent - they are touched
  constantly while climbing, and sparking there just looked like noise.
  Only contacts faster than `FX_MIN_IMPACT` (140 px/s) spark, and each ball is
  throttled to one burst per `FX_BALL_INTERVAL_MS` (45 ms) so a ball rolling over
  a nail cannot machine-gun the effect.
- **Pockets**: a radial burst + six star streaks + an expanding ring, coloured per
  pocket (一般 blue, ヘソ gold, 大入賞口 amber, and the 大当たり start fires a
  34-particle fanfare at the centre unit).
- **Drawing**: sparks live on a child `FxLayer` with `z_index = 2`, so they render
  *above* the balls. Drawing them inside `Main._draw()` put them under the balls and
  the hit flash was completely hidden behind an 8 px ball. The layer shares the same
  array (Array is a reference) and only redraws because `_process()` calls
  `queue_redraw()` on it each frame.
- **Tuning note**: damping is written as `exp(-1.2 * delta)`. A flat `v *= 0.96`
  per tick is rate-dependent - at 120 Hz it wiped out all motion in 0.1 s, which
  made the first version look like faint scratches.

## Screen shake (打擊感)
Impact feedback is a **Camera2D offset**, not a node transform: `_add_shake(amount)`
raises `shake_amp`, and `_update_shake()` writes room for it into `cam.offset` every
frame with two incommensurate sines (`sin(p*1.31)`, `cos(p*1.77) * 0.82`), so the
jolt never repeats exactly and reads as a knock instead of a metronome.

| Event | Amplitude (720×900 px) |
| --- | --- |
| 発射 | 0.8 |
| 釘 | 2.0 (globally gated to one tick per 0.20 s) |
| 風車 | 2.4 |
| 一般入賞口 | 2.6 |
| ヘソ | 3.2 |
| 大入賞口 | 3.8 |
| 大当たり発生 / 発火 | 6.0 / 2.2 |

Decay is `amp *= exp(-13 * delta)`, i.e. ~27% left after 100 ms, so a jackpot slam
is over in about 0.4 s. `_add_shake` takes `max(existing, amount)` rather than
summing: with ten balls drumming the nail field, an additive version held the board
at full amplitude permanently. The nail tick is also gated by `SHAKE_PEG_GAP`
because 5-10 contacts per frame is normal in this game.

Two things this cost, both measured:
- **Shaking the root node instead of the camera kills the game.** The balls are
  `RigidBody2D` children, so moving the parent translates every body in world
  space every frame. Physics never sees a real overlap: 176 shots produced
  **0 nail hits, 0 出玉, best_combo 0** - the machine was silently dead while
  looking fine. Camera offset moves only the view.
- **The camera shake uncovers the viewport clear colour.** With the board exactly
  720×900, a few px of offset exposes a black band at the edges; `_draw()` now
  bleeds the background rect 24 px past the canvas so the offset is invisible.

If you add HUD text, nothing changes - the whole canvas shakes, which is what a
real cabinet does.

## Chain heat (連鎖の発火)
A ball's own chain also drives its colour, so the state of the board is readable
without looking at the HUD:

- **heat = chain / 10**, clamped. `BallVisual` lerps its type colour toward
  `#ff2f1f` (`連鎖 3` ≈ pale pink, `連鎖 6` ≈ orange red, `10` = full fire red) and
  the glow halo grows with it.
- **At chain 10 the ball ignites.** The visual switches to a burning state: three
  flame tongues above the sphere (phase-shifted sines, redrawn every frame while
  lit), a white-hot core over the ball, and one ember every 55 ms via the shared fx
  array (`_burn_embers`). Ignition itself fires a 12-particle fire burst and a
  2.2 px kick, so the 10th link is a moment, not a colour change.
- Heat is **per ball**, exactly like the chain: it never cools and never spreads,
  so a white ball next to a burning one is the honest picture - the white one has
  not been anywhere yet.

Cost is two `queue_redraw()` per frame while lit (only burning balls need it, and
there are at most 10 balls); the embers reuse the existing fx budget rather than
adding emitters.

## Display scale (9:16, v0.9)
The playfield is authored in a fixed **720×1280** box (9:16) and the window
override is **810×1440** (same aspect, fits a 1080p desktop).

The taller window is *not* letterboxed and not a zoom: the extra 380 px is real
board. `DROP = 384` shifts everything below the nail field down (寄り rails,
ヘソ, 大入賞口, アウト口, launcher lane, launcher bar), and the field itself grows
from 12 to **17 nail rows** (`PEG_ROWS`, last row y=837, `PEG_ROW_LIMIT` 850).
The top of the machine - top rail, 150°/70° arc, chute, 中央役物, upper windmills
and 一般入賞口 - is untouched, so the tuned parabola still holds.

Moving the launch point 384 px down would starve the arc, so `LAUNCH_SPEED_MIN/MAX`
are re-derived from energy conservation, g = 980 px/s²:

```
v' = sqrt(v² + 2·g·DROP)   →   1280 → 1546   1600 → 1820
```

The ball therefore ARRIVES at the top rail with the old speed and the exit
trajectory is unchanged; only the lane trip got longer. Verified with
`tests/sim.tscn` at power 0.30 / 0.55 / 0.80 (all playable) and in the browser.

Side effect that had to be retuned: a taller field means each ball hangs ~5.7 s
(was ~1.8 s), so shots/sec drops from ~5 to ~1.7 at the 10-ball field cap and
stage pace drops ~2.3×. `STAGE_TARGETS` went `[75,140,220,320,440,580]` →
**`[40,75,120,175,235,305]`** (times unchanged) so char0 still dies around
stage 4-5 as before. The two prototype 一般入賞口 that were briefly placed at
y=800 were removed again: they pushed ベース to ~100 % (free balls forever).

## Tap to fire
Any left click / touch on the machine fires a ball (`_unhandled_input`), except
on the power bar itself, which still drags the power slider. One tap = one ball,
gated by the same 0.1 s interval and the on-field cap.

## Web (HTML5) export
`export_presets.cfg` ships a `Web` preset (`variant/thread_support=false`, so the
build runs on any static host without COOP/COEP headers;
`vram_texture_compression` off to keep the build portable).

```
Godot_v4.8-stable_win64_console.exe --headless --path . --import
Godot_v4.8-stable_win64_console.exe --headless --path . \
    --export-release "Web" <output>/index.html
```

Export templates must be installed at `%APPDATA%\Godot\export_templates\4.8.stable\`
(`web_nothreads_release.zip` etc. from `Godot_v4.8-stable_export_templates.tpz`).

Output is ~35 MB (wasm 32 MB + pck 4 MB). It must be served over http(s) -
opening `index.html` via `file://` fails on CORS. `python -m http.server` is enough.

### Bundled CJK font
All text goes through `_get_ui_font()`, which loads `assets/ui_font.otf` and only
falls back to `ThemeDB.fallback_font`. The desktop build could rely on the OS font
fallback; in a browser there is none, so every 持玉 / ベース / 大入賞口 label came out
as tofu boxes. `ui_font.otf` is a **glyph subset** of Noto Sans TC (OFL 1.1),
built with `pyftsubset` from the characters actually present in `main.gd` +
this README (386 chars, 195 KB). If you add new labels, regenerate it:

```
python -m fontTools.subset NotoSansCJKtc-Regular.otf ^
  --text-file=chars.txt --output-file=assets/ui_font.otf ^
  --layout-features=* --name-IDs=* --notdef-glyph --notdef-outline ^
  --recommended-glyphs --glyph-names --symbol-cmap --legacy-cmap
```

`tests/make_font.py` does exactly that: it collects every character in
`scripts/main.gd` + `scripts/run_state.gd` (plus printable ASCII and the symbols
the UI draws), writes them to `%TEMP%\pachinko_chars.txt` and runs the subset.
Current subset: **457 glyphs, 235 KB**. **Re-run it whenever you add a label** -
a missing glyph is invisible on desktop (OS fallback) but shows as tofu in the
browser, which is exactly how the whole roguelike card text broke the first time.
