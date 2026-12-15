# Pachinko Roguelike — v1.3 STAGE-RUN

A Godot 4 vertical pachinko built like a Taiwan night-market **倍率台**, now a **five-stage run**
with chips. Each stage has its own starting bankroll and goal; clearing a stage carries 25 % of
your surplus (capped at 80) into the next one.

Per round: bet chips → draw a multiplier (×2 … ×16) → optionally **跟注** (double the bet) →
pull the spring lever → **one** ball drops into the peg field.

Everything on screen is drawn procedurally with `_draw()`; physics bodies are created at
runtime. External assets: the LCD animation sprite sheet and the CJK font.

## 中文快速上手（zh-TW）

夜市打彈珠的流程，加上角色差異、籌碼下注與五關挑戰：

1. **下注**：`[−] [＋]` 以 10 為單位決定這一投押多少籌碼（預設 30，第一關起始 300）。
2. **抽選倍率**：按「開始抽選」→ 滾輪開始轉，**你自己按「停止！」（或點畫面任一處／空白鍵）**
   才會停。停在哪格就是 **×2 / ×4 / ×6 / ×8 / ×16**，下注當下就扣籌碼。
3. **10 格盤面**：底部固定切成 **10 格等寬**（每格 61 px）。抽到的倍率會佔**平均分散**的格數
   （×2 五格、×4 四格、×6 三格、×8 兩格、×16 一格），**其餘空格隨機**為 ×1 / ×0.75 / ×0.5 / ×0。
   顏色：×2 藍、×4 銅、×6 銀、×8 金、×16 彩色炫光；空格是灰藍色。
4. **跟注**（可選）：抽完倍率後按跟注，賭注翻倍（籌碼夠才成立），賠率用翻倍後的注算。
5. **拉把發射**：右側軌道旁的大拉把，按住往下拉、放開彈回，彈回的位置就是力道。
   **力道不足時球會滑回軌道 → 空振，籌碼全退、彈珠不消耗，可以重拉。**
   綠帶＝建議的落點區；橙線左邊是「會被退回」的區間。
6. **結算**：進格 → `下注 × 命中格倍率 × 配當 × 連鎖加成` 進籌碼；×0 格 → 沒收。
7. **10 顆彈珠輪流**：彈倉固定 10 顆（每角色 2 顆專用玉 + 8 顆普通玉），打完立刻從底部
   滾回軌道排隊，所以「彈珠」不會用完，會用完的只有籌碼。
8. **過關**：籌碼到該關目標就進下一關（結餘 25 %、上限 80 帶進下一關）；
   籌碼掉到 10 以下 GAME OVER。全五關破完才進「全部過關」。

  操作：滑鼠點卡片 / 1 2 3 選角色；`[−] [＋]` 調注；點畫面／空白鍵停滾輪；
  按住右側拉把往下拖再放開＝發射；跟注鈕＝加倍；R＝重開。

  三位角色各帶一款專屬鋼珠（開局 2 顆，佔彈倉前兩位）：
  小夜「靜謐珠」發射抖動 −55%；鐵雄「暴走珠」發射速度 +10%、每 4 投有一次免費投注；
  阿蓮「賭博珠」抽選偏向高倍率（×8／×16 出得較多）。

## 五關設定（實測校正）

| 關卡 | 起始籌碼 | 目標 | 配當 | 風車 | 過關率（設計／實測） |
| --- | --- | --- | --- | --- | --- |
| 第一關　夜市攤位 | 300 | 430 | 52 % | 4 | 80 % / 6 局中 5 局（83 %） |
| 第二關　霓虹橫丁 | 320 | 450 | 51 % | 4 | 68 % / 5 局中 3 局 |
| 第三關　地下賭窟 | 340 | 480 | 50.5 % | 4 | 60 % |
| 第四關　雷電塔 | 360 | 500 | 49.5 % | 6 | 42 % |
| 最終關　天井 | 380 | 530 | 49 % | 8 | 27 % |

配當是「入賞倍率的配當係數」：整台實測回収率 ≈ **1.96 × 配當**（第一關約 102 %，最終關約 96 %）。
過關率不是猜的：先跑 3 支 900 秒實戰長局（`PAY` 逐投輸出）量到真實落點分布與命中率，
再用蒙地卡羅（bet = 30、角色平均）掃描「起始籌碼 × 目標 × 配當」得到。第一關 83 % 也用
6 支機器人實戰局回驗過。

## Flow (state machine)

```
select ──pick character──▶ bet ──開始抽選──▶ draw ──停止！+0.75s──▶ add ──拉把──▶ live ──ball resolved──▶ resolve ──1.10s──▶ bet
                                                              └─[跟注]─┘                                     ├─chips≥goal─▶ levelup ─2.2s─▶ bet(下一關)
                                                                                                             ├─chips<10──▶ over
                                                                                                             └─五關全破──▶ clear
```

- `bet` — chips are **not** deducted yet; 鐵雄's free round is decided here.
- `draw` — the reel spins until the player stops it, then the cell row is built and the result
  holds on screen for `DRAW_HOLD = 0.75 s` before `add`.
- `add` — the only state where the lever works (or where you can 跟注).
- `live` — exactly one ball in play.
- `resolve` — payout card for 1.10 s; the ball rolls back into the hopper (`ReturnShot`).
- `sputter` — a weak shot slides back down the lane: chips refunded, ammo untouched, `add` again.
- `levelup` — stage cleared: board is torn down and rebuilt with the next stage's windmills and
  rail colour; bankroll becomes `level.start + carry`.
- `clear` / `over` — `_next_round()` checks the goal first, then the bankroll floor.

## Numbers (`scripts/run_state.gd`)

| Item | Value |
| --- | --- |
| Stage bankroll | 300 / 320 / 340 / 360 / 380 |
| Stage goal | 430 / 450 / 480 / 500 / 530 |
| Carry-over | 25 % of surplus, cap 80 |
| Bet | min 10, step 10, default 30 |
| 跟注 | stake ×2 if chips allow |
| Multipliers | ×2 ×4 ×6 ×8 ×16 |
| Draw weights | 44 / 28 / 16 / 9 / 3 |
| Mult cells | 5 / 4 / 3 / 2 / 1 (of 10) |
| Empty cells | ×1 / ×0.75 / ×0.5 / ×0, weights 6 / 10 / 24 / 60 |
| Payout coefficient | per-stage 0.52 → 0.49 (`level_def()["payout"]`) |
| Cell row | 10 × 61 px, x 55–665, top y=905, height 81 |
| Ammo | 10 balls = 2 專用 + 8 普通, cycled |
| Combo bonus | `1 + 0.02 × min(chain, 50)` → cap ×2.0 |
| Ball radius | 12 px (24 px ball; guide channel widened to 44 px) |

Payout = `round(stake × hit_cell × combo × level.payout)`.

## Machine layout (720×1280)

- Board glass `Rect2(55, 75, 610, 1119)`, launch chute on the right at `(693, 1139)`.
- Arc rail: center `(636, 218)`, **70°**, radii **36 / 80**, chute length 46.
- Peg field: **10 columns from x=99, gap 58** (odd rows offset by 29 → 9 pegs), 15 rows from
  y=240, row limit 850. Pegs are kept **34 px away from both wall lines** so a 24 px ball can
  always pass the wall lane — flush-to-wall columns used to jam the ball at x=649.
- Windmills: 4 base + per-stage extras (up to 8 in 天井), LCD `Rect2(265, 352, 190, 143)`.
- Cell row `y=905`, 10 equal 61 px cells with pointed `Λ` dividers between them.
- Dead zone: Area2D 600×40 centered `(360, 1000)`.
- Lever: `LEVER_X=690`, track top 1102, rest y=1146, travel 74, knob r=23.
- Console panel `Rect2(26, 1140, 628, 128)`: bet −/＋, 跟注, main button, power gauge.
- Hopper row: right-aligned to x=640 (left of the lever), spacing 30, r=13; the rightmost disc
  is the next ball (highlighted, gold arrow).

## Physics tuning

- `LAUNCH_SPEED_MIN=1130`, `MAX=1860` px/s; `ARC_CLEAR_POWER=0.35`.
- `ENTRY_SPEED_MUL=0.5` — half power on dropping out of the guide: the ball still needs full
  speed to climb the arc, but the descent is slow and readable.
- `PEG_BOUNCE=0.60`; 120 Hz physics is required (60 Hz tunnels through walls). All collision
  shapes are `CapsuleShape2D`; zero-thickness segments eat kinetic energy.
- `BALL_MAX_LIFE=9.0` — anything still moving after 9 s is recycled as a miss, so a ball
  perched on a windmill hub can never stall a round.

## Effects

- **Screen shake** via `Camera2D.offset`. Fire 0.8, peg 2.0, windmill 2.4, pocket 2.6,
  multiplier ≥×8 +3.8, cap 6.5, decay 13.0/s, peg hits throttled to 0.20 s.
- **Chain heat**: the ball tints white → red as its peg chain grows, ignites at 10 hits,
  sparks + shake amplitude grow to 2 px.
- **Combo badge** top-right: grows with the chain (`22 + 32 × chain/30` pt), white → orange at
  10 → red at 25, rising embers from 10 hits, sub-line shows the ×combo bonus.
- Particles: peg hits, pocket bursts, LCD payoff flash, MAX 460 items.
- LCD: 12×12 sprite sheet, 122 frames, 12 fps, looped (the user's GIF, converted).

## Verification

`tests/sim.tscn` plays the game headless and prints the landing distribution, per-multiplier
hit rate, per-bet payout and end-of-run stats:

```powershell
godot --headless --fixed-fps 120 --path . "res://tests/sim.tscn" -- "char=0" "bet=30" "limit=900" "randpow"
# flags: noslot (landing only) / trace (first 3 balls) / add=N (跟注 every N rounds)
#        rich (chips topped back to 300 every frame) / nogoal (goal disabled)
#        randpow (random 45–95 % power per shot — the realistic landing spread)
```

Without `nogoal` the bot plays the real five-stage run and prints `LEVELUP -> 第N關 ... bets=`
per stage, so stage pass rates are measured in-game, not estimated:

| Run set (v1.3) | Result |
| --- | --- |
| 6 × 900 s, bet 30, randpow | 第一關 5/6（83 %）、第二關 3/5、四關內 2/6 |
| 3 × 900 s, `rich nogoal` (payout 1.00) | 回収率 198 / 225 / 174 % → 係數換算基準 1.96 |

Historical traps, so nobody re-learns them the hard way:

- A 9.5 px gap between the left wall and the first peg column trapped balls (7/123 forced
  recycles). Skipping the column fixed the stalls but turned the wall into an アウト hose.
- Making pockets flush with the wall overshot (213 %). Fill the wall lane with pegs instead —
  and after the ball grew to 24 px, keep at least 34 px of clearance or the ball wedges at
  `x=649` (measured: 5 balls / 220 s before the fix, 0 after).

`tests/shots.tscn` (needs a real window, no `--headless`) dumps
`rl_select/rl_draw/rl_reveal/rl_stop/rl_16/rl_play/rl_heat/rl_result/rl_over/rl_levelup/rl_clear.png`
at 1080×1920.

## Multiplier colours

`_mult_color()` is the single source: ×2 `#7fd4ff`, ×4 copper `#c8814a`, ×6 silver `#c9d6e2`,
×8 gold `#ffd166`, ×16 a hue that cycles with time (rainbow). The ×16 cell also draws an
8-segment rainbow frame plus a 4-ring halo.

## Asset note

`assets/ui_font.otf` is a **subset** of Noto Sans CJK TC containing only the glyphs used by
`main.gd` + `run_state.gd` (755 glyphs, 409 KB). Any new Chinese string must be followed by
`python tests/make_font.py` and a `--import`, or the web build shows tofu boxes.
`assets/lcd_sheet.png` is the LCD sprite sheet (see `NOTICE.md` for its origin).

## License

MIT for the code; the LCD sheet is a personal asset — see `NOTICE.md` before redistributing it.