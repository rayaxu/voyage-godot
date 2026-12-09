# 海战棋盘船体图

25 张 `*.png`，由用户在 2026-12-09 按 [待重绘清单](../work/asset-audit/待重绘清单.md) 的 P0 规格重绘，采用经典航海策略游戏的俯视像素风。

- 规格：32×32，RGBA 透明背景，船头朝上
- 命名：与本工程 `native_shipyard.json` 的 25 个船型 id 一一对应
- 用途：海战棋盘（`naval_battle_view.gd` 经 `ship_art.battle_plate()` 取图）
- 侧视大图仍在 `art/ships/`，用于船厂与资料库展示，两套互不覆盖

替换时保持文件名与尺寸即可，代码不用改。
