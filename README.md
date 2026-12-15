# Pachinko Roguelike — v1.1 NIGHT-MARKET

A Godot 4 vertical pachinko built like a Taiwan night-market **倍率台**: you stake 玉 (start 300) and the run is over when you reach **400 — that is the clear**;
otherwise you lose when you cannot cover the 5-玉 minimum. Draw a payout multiplier,
pull a spring-loaded lever and fire **one** ball
into the peg field. The board bottom only has the payout pockets that match the
multiplier you drew — ×2 gets five wide pockets, ×16 gets a single narrow one.
The pockets are spread evenly across the row and never touch each other, so the
gaps between them are real アウト lanes.

Everything on screen is drawn procedurally with `_draw()`; physics bodies are
created at runtime. External assets: the LCD animation sprite sheet and the CJK font.

## 中文快速上手（zh-TW）

夜市打彈珠的流程，加一點角色差異：

1. **投注**：`[−] [＋]` 以 5 玉為單位決定這一投押多少（初始持玉 300）。
2. **抽選倍率**：按下「抽選スタート」→ 滾輪開始轉，**你自己按「停止！」（或點畫面任一處／空白鍵）**
   才會停。停在哪一格就是 **×2 / ×4 / ×6 / ×8 / ×16**，投注當下就從持玉扣掉。
3. **入賞口**：倍率決定盤面底部出現幾格，**平均分散、彼此不相鄰**：
   ×2 = 5 格（藍）、×4 = 4 格（銅）、×6 = 3 格（銀）、×8 = 2 格（金）、×16 = **1 格（彩色炫光）**。
   格與格之間沒有地板，掉進縫隙就是アウト。左邊釘子林的最左一列已移除（球會卡在牆縫），
   所以沿左牆掉下來的球是アウト，跟右牆一樣。
4. **追加投注**（可選）：抽完還能再押，押越多中獎賠越多。
5. **拉把發射**：右側軌道旁的大拉把，按住往下拉、放開彈回，彈回的位置就是力道。
   力道 < 35% 打不上上方圓弧軌道，等於空振り。軌道裡的橙柱＝集氣量，綠帶＝狙い目。
6. **結算**：球落進入賞口 → `投注 × 倍率 × 連鎖加成` 的玉進持玉；沒進 → 押的玉吃掉。
7. **過關**：持玉到 **400 玉** 就過關（金色「過關！」畫面）；持玉低於 5 玉就 GAME OVER。
   兩者都按 R 重開。畫面上方有一條進度條，白色細線就是開局的 300 玉位置。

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
select ──pick character──▶ bet ──抽選スタート──▶ draw ──停止！+0.55s──▶ add ──拉把──▶ live ──ball resolved──▶ resolve ──1.10s──▶ bet
                                                                    └─[＋追加]─┘                                        ├─held≥400─▶ clear
                                                                                                                        └─held<5──▶ over
```

- `bet` — stake is **not** deducted yet; 鐵雄's free round is decided here.
- `draw` — the reel spins until the player stops it (`reel_pos` keeps scrolling, clicking
  anywhere / Space / 停止！ starts a 0.55 s ease-out into the decided result), then the
  pocket row is built and the result holds on screen for `DRAW_HOLD = 0.75 s` before `add`.
- `add` — the only state where the lever works (or where you can add +5 to the stake).
- `live` — exactly one ball in play. No auto-fire.
- `resolve` — payout card for 1.10s, then back to `bet`.
- `clear` / `over` — `_next_round()` checks the goal first: 持玉 ≥ `GOAL_TRAY` (400) sets
  `clear` (gold 過關 panel with the same stats), otherwise a 持玉 under the 5-玉 minimum
  sets `over`. R restarts either way. `goal_tray` is a `var` so the sim can raise it.

## Numbers (`scripts/run_state.gd`)

| Item | Value |
| --- | --- |
| Start 玉 | 300 |
| Bet | min 5, step 5, default 10 |
| Multipliers | ×2 ×4 ×6 ×8 ×16 |
| Draw weights | 44 / 28 / 16 / 9 / 3 |
| Pockets | 5 / 4 / 3 / 2 / 1 |
| Pocket width (px) | 93 / 51 / 44 / 47 / 54 |
| Pocket row | span 560 centered at x=330, top y=905, height 81 |
| Combo bonus | `1 + 0.02 × min(chain, 50)` → cap ×2.0 |

Payout = `round(stake × multiplier × combo bonus)`. The row is centered at **330**
rather than 360 on purpose: balls launched off the arc land in a double-peaked
distribution (≈110–480 and ≈600–660), so a visually centered row would make
×6/×8/×16 almost unreachable. A single ×16 pocket additionally shifts +48 px
(`JACKPOT_OFFSET`) because x=330 is a measured trough (≈6% hit rate at 378 vs ~2%).

Pockets are **independent boxes** (their own floor + two walls each, `SLOT_SPAN=560`
split evenly), not one shared tray: anything that lands between two pockets falls
straight through into the アウト lane. With the 1.5× mouths the ×2 row is the only
case where the gap (19 px) is narrower than a ball, so those dividers get a pointed
「Λ」 roof — a flat rib let balls sit on top and jam the round. `BALL_MAX_LIFE=22 s`
is the final backstop: any ball still alive is collected as an アウト.

## Machine layout (720×1280)

- Board glass `Rect2(55, 75, 610, 1119)`, launch chute on the right at `(699, 1139)`.
- Arc rail: center `(636, 218)`, **70°**, radii 40/72, chute length 46 — the ball
  leaves horizontally at y≈164 and flies across the top before dropping.
- Peg field: 12 columns from x=70 but **the leftmost column is skipped** (`PEG_COL_SKIP=1`, balls got trapped in the 9.5 px wall gap); gap 50; **15 rows from y=240**, row limit 850.
  (Rows used to start at y=165 — the ball would skid along the top peg heads.)
- 4 windmills at (215/505, 300/470), 中央役物 LCD `Rect2(265, 352, 190, 143)`.
- Dead zone: Area2D 600×40 centered `(360, 1000)`, x 60–660 — it does **not**
  cover the launch lane, so a ball that falls back down the lane is not a アウト.
- Lever: **right of the chute**, `LEVER_X=690`, track top 1102, rest y=1146,
  travel 74, knob r=23, hit zone `Rect2(658, 1084, 62, 196)`.
- Console panel `Rect2(26, 1140, 628, 128)`: bet −/＋, main button, power gauge.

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

Reference run (`limit=900 rich nogoal`, 持玉 held at 300 and the clear disabled so a long
arc can be sampled — **n=104 balls**): overall return **97.7%** (1,016 paid on 1,040 staked),
longest chain 15. Per-multiplier hit rate: ×2 72% (36/50), ×4 14% (4/28), ×6 0/16, ×8 0/9,
×16 0/1 (the 2- and 1-pocket rows are rare draws, so those samples are thin).

The machine is deliberately near break-even: the goal is +100 玉 (300 → 400), so the run is
a grind you can lose. Two アウト hoses feed that: the right wall lane (x≈610–665, ~34% of
balls) and, since the left peg column was removed, a left wall lane (x≈55–78).

History of the balance knobs, so nobody re-learns it the hard way:

- Removing the left peg column (ball trapped in the 9.5 px wall gap) fixed every stall —
  forced recycles went 7/123 → 0/104 and max flight time 22 s → 9.7 s — but it also turned
  the left wall into a hose, and return fell 93.5% → 58% at 4/3/2/2/1.
- Making the leftmost pocket flush with the wall to catch that hose overshot badly
  (**213%**, ×2 82%). The wall lane is meant to be an アウト lane, like the real thing, so
  the row stays evenly spaced and the counts went back up to **5/4/3/2/1** instead → 97.7%.
- The mouths are still the 1.5× ones (93/51/44/47/54 px, 81 px tall, span 560).

`tests/shots.tscn` (needs a real window, no `--headless`) dumps
`rl_select/rl_draw/rl_stop/rl_16/rl_play/rl_heat/rl_result/rl_over/rl_clear.png` at 1080×1920.

## Multiplier colours

`_mult_color()` is the single source: ×2 keeps the original `#7fd4ff`, ×4 copper
`#c8814a`, ×6 silver `#c9d6e2`, ×8 gold `#ffd166`, ×16 a hue that cycles with time
(rainbow). The ×16 pocket also draws an 8-segment rainbow frame plus a 4-ring halo.
The HUD `×N`, the deck readout, the payout card, and the reel frame all read from it.

## Asset note

`assets/ui_font.otf` is a **subset** of Noto Sans CJK TC containing only the glyphs used
by `main.gd` + `run_state.gd`. Any new Chinese string must be followed by
`python tests/make_font.py` and a `--import`, or the web build shows tofu boxes.
`assets/lcd_sheet.png` is the LCD sprite sheet (see `NOTICE.md` for its origin).

## License

MIT — see `LICENSE`. Do not redistribute third-party art as your own.