# Tasks

## 1. 還原時機

- [ ] 1.1 把 `_settle()` 裡的還原（含畫面回呼）抽成 `ball_mgr` 的共用函式，`game.gd` 判定場上沒有球、離開 `flying` 時再呼叫一次；退回拉把也走同一個函式；驗證：`verb_test` 新增檢查：吼叫後全部出界、卡住、落在封條格三種情況都歸位且 `home` 清空
- [ ] 1.2 同一幀先吼叫、後離場時，延後一幀的換位不可留到下一投；驗證：`verb_test` 新增「撞獅子後立刻離場」檢查，進入 `build` 時沒有動物帶 `home`

## 2. 回歸與文件

- [ ] 2.1 `verb_test`、`move_test`、`stuck_test`、`hazard_test`、`relic_test`（救生圈路徑）通過，或只有既有的 `chair_cap` 失敗
- [ ] 2.2 `README.md` 新增本次修正的版本章節（行為前後差異與測試數字）；驗證：章節內容與實際測試輸出一致

## Workflow follow-up

- 使用者確認後 commit，並封存本變更、把 delta 併進主 spec。
- 全部修正完成後一次匯出 web build 到 `docs/`，另開 commit。
