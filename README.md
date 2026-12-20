# 大航海时代 II · 长风与断羽

**Windows 64 位简中同人改版 · R33 测试版 · Godot 4.5.2 · GDScript**

**[下载 Windows 64 位测试包 · R33](https://github.com/rayaxu/voyage-godot/releases/download/v1.0.1-rc.2/Voyage-R33-Win64.zip)**　[发布说明与校验值](https://github.com/rayaxu/voyage-godot/releases/tag/v1.0.1-rc.2)

[接手开发](CONTRIBUTING.md) · [手柄操作](手柄操作.md) · [R33 更新与实测](voyage-catalog/PC更新与实测.md) · [个人非商业许可](LICENSE.md) · [素材来源](docs/RIGHTS.md)

泉州的李光缙替人掌了六年舵，终于有了自己的长风号。博多的浦野新八郎典当父亲的铠甲，和妹妹阿澄各出七贯，买下了片羽丸。两船在福州海口相遇时，李光缙要拦船查验赈粮，新八郎要护住舱里的十七个人。**换一位船长，同一场海战就有了另一道命令。**

《长风与断羽》以光荣的 MD 版《大航海时代 II》为原作，在《意志之路》加强版 MOD 的基础上延伸制作。项目对照 MD 日版，选取部分改版内容，用 Godot 重新实现游戏逻辑、简中界面和剧情演出。游戏在 PC 上原生运行，无需模拟器。仓库已包含运行所需的数据与资源，开发时无需另备 ROM。

**仅限个人非商业使用。** 你可以在[许可范围](LICENSE.md)内改代码、自己编译和游玩。请勿商用。站外分享含受许可内容的改版或整包，即使免费也需另行取得授权。原作、其他 MOD 和第三方资源的权利[分别说明](docs/RIGHTS.md)。

## R33 东亚港口与柜台

- 应天北面的皇宫、堺港北面的奉行所各有独立入口，找王冠招牌。办证、领差、交差进这里，商会委托仍在公会。
- 应天和长崎增设银行，泉州和堺原有银行照常营业。柜台可以直接用手柄存取和借还。
- 修复芥浦酒馆退出、船厂改造跳菜单、福州交易所头像和新增港口的无门房屋。补上长崎相识的经过，调整发现港口和取消时的声音。
- 包含 R32 的海战修正。需要回退时可以单独下载 [R32](https://github.com/rayaxu/voyage-godot/releases/tag/v1.0.1-rc.1)，请保留升级前的手记。

## R32 海战测试版

- 按 L1/R1、LB/RB 或 Tab 切换舰船。普通战先操作僚舰，旗舰完成行动后，未受令的战斗舰自动支援。
- 在海图上选攻击目标。相邻敌舰默认接舷，肩键或 Tab 可切换同一目标的其他可用攻击。普通战可以逐格规划折线航路，取消时回退一格。
- 逐舰播放航行、开炮和战损。东亚剧情战保留自有僚舰和剧情友军，运输船按指定路线驶离。

[早期版本 R31](https://github.com/rayaxu/voyage-godot/releases/tag/v1.0.0) 仍可单独下载。

## R33 能玩到什么

| 内容 | 这一版的玩法 |
| --- | --- |
| 八位主角 | 保留原作六位主角，新增大明的李光缙与日本的浦野新八郎。两条新主线会彼此交会，也会遇到老朋友。 |
| 港口与贸易 | 在原有 100 座商港之外新增 16 座，另有 30 个补给港。沿途可以停靠宁波、马尼拉、桑给巴尔和普利茅斯。 |
| 商会与外交 | 8 国、20 家商会在 14 个经营区竞争。进港翻阅商报，了解区域争夺、商会扩张、开战与和谈。 |
| 常驻分舰队 | 把旧船交给航海士，留在当地自主选港、跑商、维护和添船。航线、行情和遇袭都会影响收益。 |
| 海战 | 常规主舰队最多 10 艘。外海和礁峡的大型战场算上增援，双方各可投入最多 20 艘。 |
| PC 体验 | 键盘与手柄、航海图志、即时存档、自动存档和多档位。可选像素显示与扫描线，默认高音质原声，可在「游戏设置 → 配乐版本」切回 MD 配乐。 |

## 第一次运行

**想直接玩**　下载 `Voyage-R33-Win64.zip`，完整解压后双击 `Voyage.exe`。请保留同目录下的 `Voyage.pck`，无需安装 Godot。GitHub 自动生成的 `Source code` 压缩包供开发使用。

**想自己改**　可以直接从[项目仓库](https://github.com/rayaxu/voyage-godot)克隆源码。

1. 安装 **Godot 4.5.2 标准版**。
2. 在 Godot 项目管理器中导入 [`voyage-catalog/project.godot`](voyage-catalog/project.godot)，等待首次资源导入完成。
3. 按 **F5** 运行主场景 [`opening.tscn`](voyage-catalog/opening.tscn)。想看新剧情，可在选人画面选择李光缙或浦野新八郎。

本次发布面向 Windows。项目里的 Android 预设是早期记录。宣传片中剪入的同人 OP《乘风》尚未内置。

**存档提醒**　R33 沿用本项目此前 PC 版的存档目录 `%APPDATA%\Godot\app_userdata\大航海时代 II`。编辑器运行和正式版可能共用该目录，新游戏会更新自动档。跑测试前请先[隔离存档](CONTRIBUTING.md#本地验证)。

## 从哪里开始改

| 想做的事 | 第一个入口 |
| --- | --- |
| 看懂启动、指令和存档 | [接手指南](CONTRIBUTING.md) · [界面入口](voyage-catalog/opening_view.gd) · [各主角共用的游戏状态](voyage-catalog/joao_opening.gd) |
| 改东亚主线或对白 | [章节与台词](voyage-catalog/data/east_voyages.json) · [触发条件](voyage-catalog/east_voyages.gd) · [场景演出](voyage-catalog/east_stage.gd) |
| 调港口、商会或分舰队 | [新港与商品](voyage-catalog/data/overseas.json) · [经营区与人员](voyage-catalog/data/merchant_companies.json) · [分舰队](voyage-catalog/trade_convoys.gd) |
| 验证改动、打包 | [按模块选测试](CONTRIBUTING.md#本地验证) · [导出 Windows 版](CONTRIBUTING.md#导出-windows-版) |

想对照过去的改动，可查阅[双主线实装记录](work/扩展-意志之路/长风与断羽-实装.md)、[八人流程与存读记录](work/扩展-意志之路/精修版运行复核.md)、[两篇新剧情的选择与后文](work/扩展-意志之路/双主角选择与后文核对.md)、[演出与对白修订](work/扩展-意志之路/五处精修与演出.md)和[扩展验收记录](work/扩展-意志之路/PC扩展验收清单.md)。[早期计划](voyage-catalog/制作计划.md)与[历次进度](项目进度.md)保留了不同阶段的结论，核对当前行为请以对应版本的代码、测试与实机为准。

## 制作与致谢

- **rayaxu** 负责改版方向、玩法取舍、剧情构思与试玩反馈。
- **Astra、Gemini** 承担主要开发工作，包括 Godot 工程实现、玩法系统、剧情接入与测试。**Neon** 参与两位新主角的对白润色。
- 感谢光荣原作团队、《意志之路》MOD 制作者和汉化同好。部分船体图和 DOS 版研究资料来自 [coldshineb/koukai2](https://github.com/coldshineb/koukai2)，详见[船型对应表](voyage-catalog/art/ships/SOURCE.md)。

本项目为非官方同人创作，与原作发行方无隶属关系。
