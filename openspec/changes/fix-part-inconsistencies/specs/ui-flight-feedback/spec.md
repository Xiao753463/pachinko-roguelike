# Spec Delta

## MODIFIED Requirements

### Requirement: 其他事件浮字
系統 SHALL 為下列事件顯示浮字：倍率「×N」、分裂「分裂！」、場觸發 `tag`、
釘子「釘 N」／「釘碎 +45」、油痕「油滑」、火痕「+2 連擊 火痕」、引信「炸！」＋BOOM!、好運「好運 …」、
蜘蛛絲「蜘蛛絲！」、力道不足「力道不足」、落地「+N」或「洞口 ×M  +N」。

#### Scenario: 進洞落地
- **WHEN** 球落入 `zone` 洞口
- **THEN** 在 `LAND_Y - 40` 以洞口零件色顯示「洞口 ×M  +N」，並加環形特效與大震動
