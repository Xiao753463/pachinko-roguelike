# Proposal

## Why

獅吼會讓全盤動物換位，結算時應該歸位。但目前只有小豬落進沒貼封條的終點站才會還原；整投都出界、卡住或落在封條格時，動物會留在亂掉的位置進入下一投，跟畫面文字「結算時回原位」不符。

## What Changes

- 一投的最後一隻小豬消失時，若動物還沒歸位就全部歸位
- 第一隻小豬進站就歸位的現有行為不變

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `ball-lifecycle`: 一投結束時保證還原
- `part-board`: 還原的觸發時機

## Impact

`scripts/v4/ball_mgr.gd`、`scripts/v4/game.gd`（一投結束的判斷）、`tests/verb_test.gd`。
