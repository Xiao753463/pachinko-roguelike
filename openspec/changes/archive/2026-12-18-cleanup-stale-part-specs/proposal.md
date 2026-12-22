# Proposal

## Why

封存 `fix-part-inconsistencies` 後，主 spec 還留著幾段描述已經不存在的東西：v4.37 刪掉的右鍵死碼、v4.38 刪掉的路障，
以及改名前的需求名稱。這些段落不在當時的 delta 範圍內，所以同步時沒被改到。留著會讓人以為右鍵或路障還有待修。

## What Changes

- `part-deck`：移除「手動丟棄（未生效）」需求（右鍵死碼已在 v4.37 整段刪除，這個設計不再存在）。
- `part-board`：「移除」的註記改成現況（玩家沒有拆除零件的操作，`remove_idx` 只用於起始釘）；
  「起始釘」引用的需求名稱改成 `ball-lifecycle`「起始釘耐久」。
- `ball-lifecycle`：Purpose 拿掉「路障」。Purpose 不能用 delta 表達，封存同步時直接修改主 spec。
- `ui-build-controls` 的 Purpose 仍提到右鍵，那份由 `fix-ui-inconsistencies` 的 UI session 處理，不在本變更。

**只改文件，程式與行為都不變**，所以不發 v4.NN 版本、不跑 sim、不匯出 web。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `part-deck`：移除「手動丟棄（未生效）」。
- `part-board`：「移除」「起始釘」的說明更新。
- `ball-lifecycle`：Purpose 更新（直接修改，不經 delta）。

## Impact

- 只有 `openspec/specs/part-deck`、`part-board`、`ball-lifecycle` 三份主 spec。
