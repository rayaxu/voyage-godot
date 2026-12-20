# 海战棋盘船体图

R31 的本目录共有 54 张俯视船图。本页记录首批 25 张，由用户在 2026-12-09 按[待重绘清单](../../../work/asset-audit/待重绘清单.md)的 P0 规格重绘。其余 29 张的来源需另行核对，详见[素材来源与授权说明](../../../docs/RIGHTS.md)。

- 首批船图为 32×32 像素，RGBA 透明背景，船头朝上。
- 文件名与[船厂数据](../../data/native_shipyard.json)的 25 个船型 ID 一一对应。
- 海战棋盘由 [naval_battle_view.gd](../../naval_battle_view.gd) 经 [ship_art.gd](../../ship_art.gd) 的 `battle_plate()` 取图。
- [侧视大图](../ships/SOURCE.md)用于船厂与资料库展示，两套互不覆盖。

替换时保持文件名与尺寸即可，代码不用改。
