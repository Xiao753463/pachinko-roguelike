# Tasks

## 1. 文件

- [x] 1.1 寫 delta：`part-deck` 移除「手動丟棄（未生效）」；`part-board` 修改「移除」「起始釘」
- [x] 1.2 封存並同步到主 spec，同時把 `ball-lifecycle` Purpose 的「零件／路障／起始釘」改成「零件／起始釘」
- [x] 1.3 `grep -n "路障\|右鍵\|起始釘與路障" openspec/specs/part-* openspec/specs/ball-*` 無結果；三份主 spec `openspec validate` 通過
