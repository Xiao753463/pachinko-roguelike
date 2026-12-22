# Design

## Context

動機見 proposal.md。目前狀態：

- `ball_mgr.gd` 有 13 處用 `btype == BDB.XXX` 判斷行為，`game.gd` 的金幣收集也用 `BDB.COIN` 判斷；行為數值全寫在程式裡。
  `ball_db.gd` 的 `eff` 與 `chip` 欄位沒有被讀。
- 落地公式在 `ball_mgr._settle()`，即時分數在 `game._live_shot()`，兩邊各寫一份而且已經分岔。
- `machine_mult` 出現在 `score_mgr`（宣告、重設）、`_settle`、`_live_shot`、全破畫面，沒有任何寫入點。
- `_copy_from_pocket()` 呼叫 `spawn()` 時沒傳球種，所以預設為 `basic`。
- `sim5` 只發基本珠，無法驗證球種行為；目前沒有任何球種測試。

## Goals / Non-Goals

**Goals:**
- 11 種特殊球的行為數值完全不變；只有複製洞分身的球種改變。
- 落地與即時分數共用同一個函式，以後只需要改一處。

**Non-Goals:**
- 不把行為本身寫成可插拔的腳本或策略物件；新行為種類仍在 `ball_mgr` 加一個 `match` 分支。
- 不調整任何平衡數值，也不改飛行中隨機性的種子化（仍用全域 `randf()`）。
- 不動零件（`part_db`）的 `eff` 分派。

## Decisions

### 1. 參數放在球種資料表，讀取走 `BDB.param(id, key, default)`
在 `ball_db.gd` 加一個 `param()` 靜態函式，預設值寫在呼叫端，讓基本珠不用填一長串零。新增欄位：

| eff | 欄位（現值） |
|---|---|
| （全部） | `chip`（路障，預設 1）、`peg_chip`（起始釘，預設 1）、`coin_mul`（撿金幣倍率，預設 1） |
| `blade` | `chip 3`、`peg_chip 2` |
| `hive` | `split_p 0.45`（已存在） |
| `rubber` | `hit_push 195` |
| `mult` | `hit_mult 1.06` |
| `lucky` | `luck_p 0.10`、`luck_pts 60`、`luck_combo 3`、`luck_mult 1.05`、`luck_w [0.40, 0.35, 0.25]` |
| `oil` | `mark_gap 46`、`mark_life 26`、`mark_speed 1.08`、`mark_combo 0`、`swerve_p 0.22`、`swerve_deg [18, 52]` |
| `ember` | `mark_gap 42`、`mark_life 8`、`mark_speed 1.12`、`mark_combo 2` |
| `fuse` | `fuse_t 1.6`、`burst_vx 360`、`burst_vy [-900, -560]`、`burst_combo 2` |
| `spider` | `web_speed 820`、`web_keep 0.9` |
| `coin` | `coin_mul 2` |

替代方案：把預設值寫進 `TYPES["basic"]` 再 fallback。缺點是基本珠變成一堆與它無關的欄位，被否決。

### 2. 行為以 `eff` 分派，球上快取 `eff`
`spawn()` 時把 `BDB.eff(btype)` 存成 meta `beff`，碰撞與每幀用 `match beff` 分派，不再比對 id。
`live_spider()` 改找 `beff == "spider"`；`game._collect_coins()` 改用 `BDB.param(btype, "coin_mul", 1)`。

### 3. 痕跡（油／火）用同一套程式，痕跡帶著自己的效果
`_drop_oil/_drop_ember` 合併為 `_drop_mark(b)`：只有 `eff` 為 `oil` 或 `ember` 的球留痕，間距與壽命讀資料。
`host.add_mark(kind, pos, life, fx)` 把效果參數（速度倍率、連擊、偏轉機率與角度）存進痕跡本身，
`_apply_marks(b)` 吃痕跡時照痕跡上的參數生效，所以效果跟著留痕的球種走。
`game.gd` 仍保留 `oil_marks`／`ember_marks` 兩個陣列（外觀不同），`add_oil/add_ember` 由 `add_mark` 取代。
免疫規則不變：球不受「與自己 `eff` 相同」的痕跡影響（油膩珠不吃油、火焰珠不吃火，但油膩珠仍吃火痕）。
每顆球每幀仍是「每種痕跡最多吃一個」，先油後火，順序與現在相同。

### 4. 共用的分數函式 `BallManager.ball_value(ball, extra, pmul)`
回傳 `(raw + 70×(1+0.06×hits) + extra) × ball_mult × pmul × settle_mul × 0.45^splits`。
`_settle()` 傳入洞口值，`_live_shot()` 傳 `0, 1`。常數 `SPLIT_DECAY := 0.45`、`LAND_BASE := 70.0`、`LAND_PER_HIT := 0.06`
放在 `ball_mgr.gd` 頂端。

### 5. 移除機台倍率
刪除 `score_mgr` 的 `machine_mult`／`MACHINE_CAP`，全破畫面那一行改成只顯示牌庫張數。`score_mgr.gd` 檔頭公式改寫成現行公式，
並指向 `ball_mgr.ball_value()` 為唯一來源。

### 6. 複製洞分身傳入球種
`_copy_from_pocket(pos, splits, used, btype)`，`spawn()` 帶入來源球種，顏色維持分身色 `#8ee6c8`（與分裂一致）。

## Risks / Trade-offs

- [重構意外改到數值或觸發順序] → 新增 `tests/ball_type_test.tscn`：對每種特殊球在固定條件下呼叫碰撞／每幀邏輯，
  比對速度變化、`ball_mult`、連擊、耐久與落地分數的期望值（由現行程式算出）；改動前先在舊程式跑一次確認期望值正確。
- [隨機行為難以斷言] → 測試裡先 `seed()` 全域亂數，並對機率型行為（蜂巢、幸運、油偏轉）以 `p = 1`／`p = 0` 的臨時資料覆寫做確定性斷言。
- [複製洞繼承球種改變平衡] → 蜂巢珠分身仍受分裂 ≤2 層與 ≤6 顆球上限；金幣珠分身仍有 ×0.45 折扣。跑 `sim5` 三流派確認基本珠分數完全不變
  （基本珠進複製洞本來就是基本珠）。特殊球的影響在 README 記錄。
- [刪除 `machine_mult` 之後若想做機台強化] → 屆時以新的變更重新加入，並一併接上 HUD 與 spec。
