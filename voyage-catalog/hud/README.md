# 大航海时代2 重制版 · 纸质航海图风航行 HUD（Godot 4 / 21:9 S23U）

一套面向 **Godot 4（4.2 / 4.3 / 4.4+）** 的 16-bit MD 原版风格 + 16 世纪波托兰纸质航海图（Portolan Chart）航行 UI 模板，专为 **21:9 超宽屏与三星 Galaxy S23 Ultra（19.3:9 挖孔屏）全触屏操作** 设计。

## 快速运行
1. 打开 Godot 4，点击「导入」并选择本目录中的 `project.godot`。
2. 直接按 **F5** 运行演示场景 `scenes/SailingDemo.tscn`：
   - **轻点海面**：落下金色像素十字航标与虚线航路，船只自动转舵启航。
   - **按住海面任意处拖拽**：原地浮现像素风玫瑰导引圈，实时拉动转舵，松手消失。
   - **轻点船体 / 左下角帆条**：快捷切换 `停锚 / 半帆 / 全帆`。
   - **右下角指令键**：`瞭望 / 测量 / 海图 / 船务` + 朱砂火漆强调键 `靠港`。

## 目录结构
- `assets/ui/`：全套自绘 16-bit 纸质航海图像素素材（9-Slice 古旧羊皮纸框、朱砂火漆强调框、64×64 波托兰风玫瑰罗盘、独立风向指针、24×24 船长肖像、13 枚 16×16 透明底像素图标、32×32 卡拉克三桅帆船）以及 `nautical_chart_theme.tres` 主题文件。
- `scenes/SailingHUD.tscn` + `scripts/sailing_hud.gd`：可独立拖入你现有项目的航行 HUD 模块，自动读取 `DisplayServer.get_display_safe_area()` 避开 S23 Ultra 前置挖孔与曲面边缘。
- `scenes/SailingDemo.tscn` + `scripts/sailing_touch_controller.gd`：演示主场景与全触屏 `_unhandled_input` 手势控制器（天然被 HUD 按钮拦截，零误触）。

## 强烈建议：安卓实机字体替换（保持时代感！）
桌面 Windows 上 `nautical_chart_theme.tres` 默认调用系统宋体（`SimSun`）并关闭抗锯齿，能立刻呈现 90 年代光荣点阵宋体书简感。但导出到 **三星 S23 Ultra（Android）** 时，系统一般不含桌面宋体，建议下载一款免费开源的**中文像素宋体 / 复古明体**放进 `assets/fonts/` 并替换 `nautical_chart_theme.tres` 中的 `default_font`：
- **Fusion Pixel（缝合怪像素字体 12px 简体）** —— 最贴近 MD/SFC 原版清晰点阵质感（SIL OFL 开源免费）
- **寒蝉点阵体 / 霞鹜文楷 / 思源宋体（Noto Serif CJK SC）** —— 更偏向 16 世纪古籍航海图印刷字体
