# 素材来源与授权说明

[项目首页](../README.md) · [个人非商业使用与修改许可](../LICENSE.md) · [接手开发](../CONTRIBUTING.md)

本项目允许个人在许可范围内改代码、编译和自用，不提供商业授权。这里列出已查到的来源，方便协作者判断哪些内容需要另行核对。**来源记录只说明材料从哪里来。能否复制、改编或发布，还取决于具体授权。**

## 按内容核对

| 内容 | 可追溯的入口 | 使用时注意 |
| --- | --- | --- |
| 项目自编代码、工具及开发文档 | [项目目录](../voyage-catalog/) 和 [开发记录](../work/) | 仅其中维护者有权授权的原创部分适用[个人许可](../LICENSE.md)。脚本也可能内嵌对白、图块或外部数据，不能单凭扩展名判断。 |
| 本作高清版 | [画面脚本与索引](../voyage-catalog/hd/) · [高清图集清单](../work/hd-r172b/hd_files.tsv) | 港口、人物、船型及界面图像由项目组结合原有素材、设定和试绘反馈制作与整理，Astra、Gemini 参与。程序许可不包含对图像、原始参考或配乐的另行授权。 |
| MD 原作及简中资料 | [素材与对白索引](../voyage-catalog/素材与对白索引.md)、[剧情文本](../voyage-catalog/data/story_zh.json)、[美术目录](../voyage-catalog/art/) | 涉及原作图像、角色、地图、文字及其转换或翻译成果。索引是阶段性盘点，数量以具体提交为准。 |
| 《意志之路》及东亚篇 | [对照与取舍记录](../work/扩展-意志之路/范围与待办.md)、[东亚剧情](../voyage-catalog/data/east_voyages.json)、[新增港口与商品](../voyage-catalog/data/overseas.json) | 改版参考资料、重新编排的情节与新增数据分别核对。个人许可不代替原作或其他 MOD 的授权。 |
| DOS 版资料和船只美术 | [coldshineb/koukai2](https://github.com/coldshineb/koukai2)、[船体来源表](../voyage-catalog/art/ships/SOURCE.md)、[海战棋盘图说明](../voyage-catalog/art/ships_battle/SOURCE.md)、[DOS 对照资料](../work/dos-reference/) | 来源表列出 25 张侧视船图的对应关系。表外新增船型及俯视棋盘图需分开核对。当前未据此确认可对外再分发。 |
| 音乐与音效 | [高音质配乐](../voyage-catalog/music/hd/)、[MD 音源](../voyage-catalog/music/md/)、[音效](../voyage-catalog/music/sfx/)、[切换逻辑](../voyage-catalog/voyage_music.gd) | 播放逻辑与音频本身分开处理。没有通过本项目授予曲目、录音或音效的复制和发行权。 |
| 字体 | [Noto Sans SC 随附声明](../voyage-catalog/fonts/OFL.txt)、[寒蝉点阵 OFL](../voyage-catalog/fonts/ChillBitmap-OFL.txt)、[寒蝉发行说明与许可](../voyage-catalog/fonts/ChillBitmap16-LICENSE.txt) | 寒蝉使用 [ChillBitmap 16px v2.502](https://github.com/Warren2060/ChillBitmap/releases/tag/v2.502)。上游对字体文件和构建源文件有分别说明，保留对应声明。 |
| Godot 引擎 | [Godot 官方许可说明](https://godotengine.org/license/) | 引擎采用 MIT 许可。分发包含引擎的程序时需保留其版权和许可声明，并按实际组件检查附带的第三方声明。项目的个人许可不改变引擎许可。 |
| 研究、测试与演出记录 | [原版对照](../work/rom-reference/)、[扩展测试记录](../work/扩展-意志之路/) | 部分压缩包、截图、脚本输出和测试记录含游戏内容或本机信息。不要把整个 `work/` 当成发布资源。 |

## 公开仓库与个人使用

在 GitHub 上，任何人都能浏览公开仓库，也能按 [GitHub 服务条款 D.5](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service#5-license-grant-to-other-users) 在站内创建分叉（Fork）。这不授予将本项目用于营利产品、收费代改或在站外分发整包的权利。若要推荐给朋友，可直接分享[仓库首页](https://github.com/rayaxu/voyage-godot)或[发行页](https://github.com/rayaxu/voyage-godot/releases/latest)。

## 交给下一位开发者

- 如果只改自己的副本，请使用合法取得的资源，保留原有来源和许可文件。
- 如果向本仓库提交自己制作的材料，请写明作者、文件路径、来源、许可依据、改动内容和可用范围。若来源是另一项目，请附对应版本或提交号。
- 如需另行发布工具或补丁，先区分自己的独立成果、引入的代码和资源，逐项核对权限。分享链接或反馈问题前，请检查截图、压缩包和日志是否露出自己的存档、账户或电脑路径。
- “非商业”“免费”“已注明来源”本身都不能替第三方给予授权。判断改编、翻译或许可范围时，可参阅[《中华人民共和国著作权法》](https://www.ncac.gov.cn/xxfb/flfg/flfg_532/202103/t20210309_50530.html)第十三条、第二十六条及第二十九条。

## 为什么没有采用通用开源协议

本项目保留个人修改空间，同时排除商业用途。按[开放源代码促进会的定义](https://opensource.org/osd)，开源许可证不能排除商业领域的使用。本仓库因此采用个人非商业许可，不声称符合该开源定义。
