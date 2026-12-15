# Pachinko Roguelike — v1.0 NIGHT-MARKET

A Godot 4 vertical pachinko built like a Taiwan night-market **倍率台**: you stake
玉, draw a payout multiplier, then pull a spring-loaded lever and fire **one** ball
into the peg field. The board bottom only has the payout pockets that match the
multiplier you drew — ×2 gets five wide pockets, ×16 gets a single narrow one.

Everything on screen is drawn procedurally with `_draw()`; physics bodies are
created at runtime. External assets: the LCD animation sprite sheet and the CJK font.

## 中文快速上手（zh-TW）

夜市打彈珠的流程，加一點角色差異：

1. **投注**：`[−] [＋]` 以 5 玉為單位決定這一投押多少（初始持玉 300）。
2. **抽選倍率**：按下「抽選スタート」→ 滾輪抽出 **×2 / ×4 / ×6 / ×8 / ×16**，
   投注當下就從持玉扣掉。倍率決定盤面底部會出現幾個入賞口：
   ×2 = 5 格（很寬、很好中）、×4 = 4 格、×6 = 3 格、×8 = 2 格、×16 = **1 格**。
3. **追加投注**（可選）：抽完還能再押，押越多中獎賠越多。
4. **拉把發射**：按住左下角拉把往下拉、放開彈回，彈回的位置就是力道。
   力道 < 35% 打不上上方圓弧軌道，等於空振り。放開後 **1 顆球** 從軌道推出。
5. **結算**：球落進入賞口 → `投注 × 倍率 × 連鎖加成` 的玉進持玉；沒進 → 押的玉吃掉。
6. 持玉低於 5 玉就結束（按 R 重開）。

三位角色各帶一款專屬鋼珠（静謐玉／暴走玉／賭博玉），差異只在數值：
小夜發射抖動 −55%、鐵雄發射速度快 10% 且每 4 投有 1 投免費、阿蓮抽選偏向高倍率。

**直接玩（免安裝）**：`docs/` 就是匯出好的 Web 版。
GitHub Pages → Branch `main`、Folder `/docs`（`dev` 分支的改動不會自動上線）。

> `docs/index.html` **不能雙擊開**（`file://` 會被 CORS 擋掉），一定要透過 http(s)。

**本機執行**：安裝 [Godot 4.8](https://godotengine.org/download)（標準版，不需 .NET），
匯入 `project.godot` 後按 F5。

**重新匯出 Web 版**（先安裝 4.8 匯出模板到 `%APPDATA%\Godot\export_templates\4.8.stable\`）：

```powershell
godot --headless --path . --import
godot --headless --path . --export-release "Web" docs/index.html
```

## Flow (state machine)

```
select ──pick character──▶ bet ──抽選スタート──▶ draw ──1.10s──▶ add ──拉把──▶ live ──ball resolved──▶ resolve ──1.10s──▶ bet
                                                                   └─[＋追加]─┘                                        └─held<5─▶ over
```

- `bet` — stake is **not** deducted yet; 鐵雄's free round is decided here.
- `draw` — reel spins, multiplier is decided by weighted draw, then the pocket row is built.
- `add` — the only state where the lever works (or where you can add +5 to the stake).
- `live` — exactly one ball in play. No auto-fire.
- `resolve` — payout card for 1.10s, then back to `bet`.

## Numbers (`scripts/run_state.gd`)

| Item | Value |
| --- | --- |
| Start 玉 | 300 |
| Bet | min 5, step 5, default 10 |
| Multipliers | ×2 ×4 ×6 ×8 ×16 |
| Draw weights | 44 / 28 / 16 / 9 / 3 |
| Pockets | 5 / 4 / 3 / 2 / 1 |
| Pocket width (px) | 52 / 28 / 24 / 26 / 30 |
| Pocket row | centered at x=330, y=905, height 46 |
| Combo bonus | `1 + 0.02 × min(chain, 50)` → cap ×2.0 |

Payout = `round(stake × multiplier × combo bonus)`. The row is centered at **330**
rather than 360 on purpose: balls launched off the arc land in a double-peaked
distribution (≈110–480 and ≈600–660), so a visually centered row would make
×6/×8/×16 almost unreachable.

## Machine layout (720×1280)

- Board glass `Rect2(55, 75, 610, 1119)`, launch chute on the right at `(699, 1139)`.
- Arc rail: center `(636, 218)`, **70°**, radii 40/72, chute length 46 — the ball
  leaves horizontally at y≈164 and flies across the top before dropping.
- Peg field: 12 columns from x=70, gap 50; **15 rows from y=240**, row limit 850.
  (Rows used to start at y=165 — the ball would skid along the top peg heads.)
- 4 windmills at (215/505, 300/470), 中央役物 LCD `Rect2(265, 352, 190, 143)`.
- Dead zone: Area2D 600×40 centered `(360, 1000)`, x 60–660 — it does **not**
  cover the launch lane, so a ball that falls back down the lane is not a アウト.
- Lever: x=78, rest y=1208, travel 46, power range 0.24–1.0.
- Console panel `Rect2(26, 1140, 640, 128)`: bet −/＋, main button, power gauge.

## Physics tuning

- `LAUNCH_SPEED_MIN=1130`, `MAX=1860` px/s; `ARC_CLEAR_POWER=0.35`.
- `PEG_BOUNCE=0.60` — one ball per round needs a lively board, but 0.72 made it crawl.
- Anti-stall nudge: a ball idle >1.2s gets ±55/±30 random velocity every 0.45s;
  recycled only after 5s idle. Before this, ~17/45 balls parked on peg heads and got eaten.
- 120 Hz physics is required (60 Hz tunnels through walls). All collision shapes are
  `CapsuleShape2D`; zero-thickness segments eat kinetic energy.

## Effects

- **Screen shake** via `Camera2D.offset` (never the root node — balls are RigidBody2D
  children). Fire 0.8, peg 2.0, windmill 2.4, pocket 2.6, multiplier ≥×8 +3.8, cap 6.5,
  decay 13.0/s, peg hits throttled to 0.20s.
- **Chain heat**: the ball tints white → red as its peg chain grows, ignites at 10
  hits, sparks + shake amplitude grow to 2 px. Chain resets when the ball dies.
- Particles: peg hits (`FX_MIN_IMPACT=140`), pocket bursts, LCD payoff flash, MAX 460 items.
- LCD: 12×12 sprite sheet, 122 frames, 12 fps, looped; flashes gold when a ball scores.

## Verification

`tests/sim.tscn` plays the game headless and prints landing distribution, per-multiplier
hit rate, and end-of-run stats:

```powershell
godot --headless --fixed-fps 120 --path . "res://tests/sim.tscn" -- "char=0" "power=0.68" "limit=300"
# flags: noslot (landing only) / trace (first 3 balls) / add=N (add stake every N rounds)
```

Reference run (char=0, power 0.68, 300s): 34 throws, 10 hits / 23 アウト,
return 154.4%, longest chain 14, mean flight 6.37s. Per-multiplier hit rate:
×2 31%, ×4 22%, ×6 33%, ×8 40%, ×16 0/1 (sample too small).

`tests/shots.tscn` (needs a real window, no `--headless`) dumps
`rl_select/rl_draw/rl_play/rl_heat/rl_result/rl_over.png` at 1080×1920.

## Asset note

`assets/ui_font.otf` is a **subset** of Noto Sans CJK TC containing only the glyphs used
by `main.gd` + `run_state.gd`. Any new Chinese string must be followed by
`python tests/make_font.py` and a `--import`, or the web build shows tofu boxes.
`assets/lcd_sheet.png` is the LCD sprite sheet (see `NOTICE.md` for its origin).

## License

MIT — see `LICENSE`. Do not redistribute third-party art as your own.