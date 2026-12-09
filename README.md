# Godot 工程接续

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
