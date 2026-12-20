# Godot 工程接续

## PC 简中 R31 · 2026 年 12 月 20 日

默认播放高音质原声。进入「游戏设置 → 配乐版本」即可切换 MD 原声，八位船长共用同一设置。PC 版沿用既有存档目录，早期旧泊位的存档会在读取时兼容转换。本次更新涵盖两位东亚主角、地区商会与分舰队、港口细节、海战操作、界面和音效。

- [R31 变更、操作与测试](voyage-catalog/PC更新与实测.md) · [手柄操作](手柄操作.md)
- 首次在本机打开工程时，等待 Godot 导入资源。发布包与 OP 审片视频另存于本地。

使用 Godot 4.5.2 导入 `voyage-catalog/project.godot`。当前 PC 版包含八位主角和商会扩展，支持手柄、即时存档与自动存档。试玩包解压后启动 `Voyage.exe`，保留同目录下的 `Voyage.pck`。新游戏会更新自动档，换周目前请备份 `%APPDATA%\Godot\app_userdata\大航海时代 II`。

- [PC 扩展验收清单](work/扩展-意志之路/PC扩展验收清单.md) · [八人流程与存读复核](work/扩展-意志之路/精修版运行复核.md) · [手柄操作](手柄操作.md)
- [两篇新剧情](work/扩展-意志之路/五处精修与演出.md) · [选择与后文](work/扩展-意志之路/双主角选择与后文核对.md)。录像和逐句核对页请在本地浏览器打开。

## 较早的六线与安卓开发记录

当前六线进度、尚未完成的项目和换机复测入口见[项目进度与未完成清单](项目进度.md)。
使用 Godot 4.5.2 导入 voyage-catalog/project.godot。首次打开请等待编辑器导入完成。
在 Codex 中打开仓库根目录。制作进度见 voyage-catalog/制作计划.md。
工程快照含存档恢复、跨船交易与舰队追踪修复；已发布的本地 APK 版本是 0.57.0。
在仓库根目录可执行下列独立回归。

```sh
godot --headless --editor --import --path voyage-catalog
godot --headless --path voyage-catalog --script ../work/godot-4.5.2/fleet_tracking_qa.gd
godot --headless --path voyage-catalog --script ../work/godot-4.5.2/trade_atomicity_qa.gd
```

完整历史测试资料保存在另行提供的 PC 接续 ZIP 中。
