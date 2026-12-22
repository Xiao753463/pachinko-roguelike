# Design

## Context

純文件整理，見 proposal.md。

## Decisions

- REMOVED 而不是 MODIFIED「手動丟棄」：v4.37 的決定是整個功能不做，不是延後修，所以需求本身應該消失。
- `ball-lifecycle` 的 Purpose 在封存時直接改主 spec：OpenSpec 的 delta 只能表達 Requirement，不能改 Purpose。

## Risks / Trade-offs

- 無程式風險。封存後用 `openspec validate` 確認三份主 spec 仍有效。
