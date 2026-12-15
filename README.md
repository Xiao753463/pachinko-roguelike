# Pachinko Roguelike — v1.2 CHIP-MARKET

A Godot 4 vertical pachinko built like a Taiwan night-market **倍率台**, now played with
**籌碼 (chips)**: start with 300, the run is cleared at **500**, and you go bust at **under 5**.
Each round you bet chips, draw a multiplier (×2 … ×16), optionally **跟注** (double the bet),
then pull the spring lever and fire **one** ball into the peg field.

The board bottom is **10 equal cells** spanning the full width. The cells holding the drawn
multiplier are spread evenly (never adjacent, never touching the walls); every other cell is
filled at random with **×1 / ×0.75 / ×0.5 / ×0** — so a ball always lands in *some* cell, and
the whole row pays something except on the ×0 cells.

Everything on screen is drawn procedurally with `_draw()`; physics bodies are created at
runtime. External assets: the LCD animation sprite sheet and the CJK font.

## 中文快速上手（zh-TW）

夜市打彈珠的流程，加上角色差異與籌碼下注：

1. **下注**：`[−] [＋]` 以 5 為單位決定這一投押多少籌碼（初始 300）。
2. **抽選倍率**：按「抽選スタート」→ 滾輪開始轉，**你自己按「停止！」（或點畫面任一處／空白鍵）**
   才會停。停在哪格就是 **×2 / ×4 / ×6 / ×8 / ×16**，下注當下就扣籌碼。
3. **10 格盤面**：底部固定切成 **10 格等寬**（每格 61 px）。
   抽到的倍率會佔 **平均分散** 的幾格（×2 = 2 格、×4 = 2 格、×6/×8/×16 = 各 1 格，
   1 格的高倍率會落在中央附近），**其餘空格隨機** 為 ×1 / ×0.75 / ×0.5 / ×0。
   顏色：×2 藍、×4 銅、×6 銀、×8 金、×16 彩色炫光；空格是灰藍色。
4. **跟注**（可選）：抽完倍率後按「跟」，賭注翻倍（籌碼夠才成立），賠率用翻倍後的注算。
5. **拉把發射**：右側軌道旁的大拉把，按住往下拉、放開彈回，彈回的位置就是力道。
   **力道不足時球會滑回軌道 → 空振，籌碼全退、彈珠不消耗，可以重拉。**
   綠帶＝建議的狙い目；橙線左邊是「會被退回」的區間。
6. **結算**：進格 → `下注 × 命中格倍率 × 連鎖加成` 進籌碼；×0 格 → 沒收。
7. **10 顆彈珠輪流**：彈倉固定 10 顆（每角色 2 顆專用玉 + 8 顆普通玉），打完立刻從底部
   滾回軌道排隊，所以「彈珠」不會用完，會用完的只有籌碼。
8. **過關**：籌碼到 **500** 就過關；掉到 5 以下 GAME OVER。兩者都按 R 重開。

  操作：滑鼠點卡片 / 1 2 3 選角色；`[−] [＋]` 調注；點畫面／空白鍵停滾輪；
  按住右側拉把往下拖再放開＝發射；「跟」＝跟注；R＝重開。

  三位角色各帶一款專屬鋼珠（開局 2 顆，佔彈倉前兩位）：
  小夜「静謐玉」發射抖動 −55%；鐵雄「暴走玉」發射速度 +10%、每 4 投有一次免費投注；
  阿蓮「賭博玉」抽選偏向高倍率（×8／×16 出得較多）。

## Flow (state machine)

```
select ──pick character──▶ bet ──抽選スタート──▶ draw ──停止！+0.55s──▶ add ──拉把──▶ live ──ball resolved──▶ resolve ──1.10s──▶ bet
                                                                    └─[跟注]─┘                                          ├─chips≥500─▶ clear
                                                                                                                        └─chips<5──▶ over
```

- `bet` — chips are **not** deducted yet; 鐵雄's free round is decided here.
- `draw` — the reel spins until the player stops it, then the cell row is built and the result
  holds on screen for `DRAW_HOLD = 0.75 s` before `add`.
- `add` — the only state where the lever works (or where you can 跟注).
- `live` — exactly one ball in play.
- `resolve` — payout card for 1.10 s; the ball rolls back into the hopper (`ReturnShot`).
- `sputter` — a weak shot slides back down the lane: chips refunded, ammo untouched, `add` again.
- `clear` / `over` — `_next_round()` checks the goal first.

## Numbers (`scripts/run_state.gd`)

| Item | Value |
| --- | --- |
| Start chips | 300 |
| Goal chips | 500 |
| Bet | min 5, step 5, default 10 |
| 跟注 | stake ×2 if chips allow |
| Multipliers | ×2 ×4 ×6 ×8 ×16 |
| Draw weights | 44 / 28 / 16 / 9 / 3 |
| Mult cells | 5 / 4 / 3 / 2 / 1 (of 10, inner 8 cells only) |
| Empty cells | ×1 / ×0.75 / ×0.5 / ×0, weights 6 / 10 / 24 / 60 |
| Payout rate | `PAYOUT_RATE = 0.78` (a ×2 hit pays 1.56 × stake) |
| Cell row | 10 × 61 px, x 55–665, top y=905, height 81 |
| Ammo | 10 balls = 2 專用 + 8 普通, cycled |
| Combo bonus | `1 + 0.02 × min(chain, 50)` → cap ×2.0 |

Payout = `round(stake × hit_cell × combo × PAYOUT_RATE)`. The cell counts alone are worth a
plain **137 %** return (Σ draw probability × multiplier with 5/4/3/2/1 cells on a 10-cell
board), so `PAYOUT_RATE = 0.78` is what keeps the machine near break-even instead of a printer.

With the combo bonus back at **2 %/chain** (cap ×2.0), twelve 900-second reference runs —
**884 rounds, 9,780 staked / 10,584 paid = 108 %** — put the machine slightly *above*
break-even, so the difficulty is carried by the goal instead of the payout rate:
**goal 500 chips** (was 400). Monte Carlo over the 884 measured payouts gives a **46 %** clear
rate at 500, versus **48 %** for the old build at 400 — same difficulty, just a longer grind
(median 86 rounds instead of ~40).

Character note: 暴走・鐵雄's free bet every 4th round alone is worth ~130 % return, so he clears
at any goal. The other two sit near 89 %, which means their runs are usually decided by an early
losing streak. Balance that separately if it bothers you.

## Machine layout (720×1280)

- Board glass `Rect2(55, 75, 610, 1119)`, launch chute on the right at `(699, 1139)`.
- Arc rail: center `(636, 218)`, **70°**, radii 40/72, chute length 46.
- Peg field: 11 columns from x=55 (flush against both walls — a wide wall lane used to eat
  40 % of all balls), gap 58; **15 rows from y=240**, row limit 850.
- 4 windmills at (215/505, 300/470), 中央役物 LCD `Rect2(265, 352, 190, 143)`.
- Cell row `y=905`, 10 equal 61 px cells with pointed `Λ` dividers between them.
- Dead zone: Area2D 600×40 centered `(360, 1000)`.
- Lever: `LEVER_X=690`, track top 1102, rest y=1146, travel 74, knob r=23.
- Console panel `Rect2(26, 1140, 628, 128)`: bet −/跟, main button, power gauge.

## Physics tuning

- `LAUNCH_SPEED_MIN=1130`, `MAX=1860` px/s; `ARC_CLEAR_POWER=0.35`.
- `ENTRY_SPEED_MUL=0.5` — the "half power" feel: the ball still needs full speed to climb the
  arc, but the moment it drops out of the guide its velocity is halved, so the descent is slow
  and readable. Halving the launch speed itself makes the arc unreachable (needs ~1343 px/s).
- `PEG_BOUNCE=0.60`; 120 Hz physics is required (60 Hz tunnels through walls). All collision
  shapes are `CapsuleShape2D`; zero-thickness segments eat kinetic energy.

## Effects

- **Screen shake** via `Camera2D.offset`. Fire 0.8, peg 2.0, windmill 2.4, pocket 2.6,
  multiplier ≥×8 +3.8, cap 6.5, decay 13.0/s, peg hits throttled to 0.20 s.
- **Chain heat**: the ball tints white → red as its peg chain grows, ignites at 10 hits,
  sparks + shake amplitude grow to 2 px.
- Particles: peg hits, pocket bursts, LCD payoff flash, MAX 460 items.
- LCD: 12×12 sprite sheet, 122 frames, 12 fps, looped (the user's GIF, converted).

## Verification

`tests/sim.tscn` plays the game headless and prints the landing distribution, per-multiplier
hit rate and end-of-run stats:

```powershell
godot --headless --fixed-fps 120 --path . "res://tests/sim.tscn" -- "char=0" "power=0.68" "limit=300"
# flags: noslot (landing only) / trace (first 3 balls) / add=N (跟注 every N rounds)
#        rich (chips topped back to 300 every frame) / nogoal (goal disabled)
#        randpow (random 45–95 % power per shot — the realistic landing spread)
```

Reference runs on v1.2:

| Run | Return | Landing x 分布 (10 bins) | Flight max |
| --- | --- | --- | --- |
| `limit=420 randpow rich nogoal` (before wall fix) | 173 % | `[20,1,4,0,1,5,1,2,0,11]` — 44 % in cell 0 | 8.2 s |
| `limit=420 randpow rich nogoal` (pegs flush to walls) | 107 % | `[9,3,2,5,4,2,6,2,0,12]` | 8.2 s |

The second row is the shipped geometry: the peg field now starts and ends on the wall line, so
balls can no longer free-fall down a 73 px wall lane. `レーン落下 0 / 3秒停止回収 0` in every
run — nothing stalls.

Earlier history, so nobody re-learns it the hard way:

- A 9.5 px gap between the left wall and the first peg column trapped balls (7/123 forced
  recycles, 22 s flights). Skipping that column fixed the stalls but turned the wall into an
  アウト hose (return 93.5 % → 58 %).
- Making the leftmost pocket flush with the wall to catch that hose overshot (213 %).
  The current fix attacks the cause instead: fill the lane with pegs.

`tests/shots.tscn` (needs a real window, no `--headless`) dumps
`rl_select/rl_draw/rl_reveal/rl_stop/rl_16/rl_play/rl_heat/rl_result/rl_over/rl_clear.png`
at 1080×1920.

## Multiplier colours

`_mult_color()` is the single source: ×2 `#7fd4ff`, ×4 copper `#c8814a`, ×6 silver `#c9d6e2`,
×8 gold `#ffd166`, ×16 a hue that cycles with time (rainbow). The ×16 cell also draws an
8-segment rainbow frame plus a 4-ring halo.

## Asset note

`assets/ui_font.otf` is a **subset** of Noto Sans CJK TC containing only the glyphs used by
`main.gd` + `run_state.gd`. Any new Chinese string must be followed by
`python tests/make_font.py` and a `--import`, or the web build shows tofu boxes.
`assets/lcd_sheet.png` is the LCD sprite sheet (see `NOTICE.md` for its origin).

## License

MIT for the code; the LCD sheet is a personal asset — see `NOTICE.md` before redistributing it.