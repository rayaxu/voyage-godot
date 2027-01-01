# 接手《长风与断羽》PC 版

[项目介绍](README.md) · [个人非商业许可](LICENSE.md) · [素材来源](docs/RIGHTS.md) · [本地验证](#本地验证) · [导出 Windows 版](#导出-windows-版)

这份指南对应 **高清 R17.2b、Godot 4.5.2 标准版、Windows x64**。可在许可范围内为自己改玩法、调试和编译。若要参与仓库维护，请通过已获授权的私有协作渠道提交改动。

## 先跑起来

本版使用 Godot 4.5.2 标准版、Python 3.11 或更新版本。先下载并解压[两个 Windows 分卷](https://github.com/rayaxu/voyage-godot/releases/tag/R17.2b)。已下载的玩家可直接复用解压目录内的 `Voyage.pck`。

```powershell
git clone https://github.com/rayaxu/voyage-godot.git
Set-Location .\voyage-godot
python .\work\hd-r172b\restore_hd.py "D:\Games\Voyage-R17.2b-Win64\Voyage.pck"
python .\work\hd-r172b\restore_hd.py --check
```

将命令中的游戏路径换成实际解压位置。脚本只补齐项目清单中的 2,020 份高清图集与 18 份海面及动效数据。同名文件内容有变动时，会停止并列出冲突。完整说明见[高清版资源与复测](work/hd-r172b/README.md)。

下文从仓库根目录操作。**Godot 的 `res://` 对应 [voyage-catalog/](voyage-catalog/)**。确认数据齐备后，在项目管理器导入 [project.godot](voyage-catalog/project.godot)，等首次导入完成后按 F5。[高清版入口](voyage-catalog/hd/visits.tscn)在普通启动时进入原来的选人流程。旧版资料和研究工具位于 [work/](work/)，部分旧工具依赖原开发机路径。

运行前请备份 `%APPDATA%\Voyage-Folk-Preview`。编辑器与已发布的高清版可能使用同一份进度。验证修改时请用下方的[隔离测试](#本地验证)。

## 从画面追到规则

打开 [opening.tscn](voyage-catalog/opening.tscn)，从 [opening_view.gd](voyage-catalog/opening_view.gd) 的 `_start_game()` 看角色如何进入游戏。处理操作时，先查视图的 `_act()` 和各菜单的确认回调，再查 [joao_opening.gd](voyage-catalog/joao_opening.gd) 的 `act()` 或对应业务方法。后者的文件名沿用了约翰开篇的旧名，八位主角都使用它。最后检查 `_render()` 和相关面板读取的状态。

### 例一　买完货后金币不对

1. 在 [md_market_counter.gd](voyage-catalog/md_market_counter.gd) 的 `_buy()` 核对商品、选船、数量、出价和预期单价。
2. 在 [joao_opening.gd](voyage-catalog/joao_opening.gd) 追踪 `trade_quote()` 与 `settle_purchase_bid()`。行情见 [market_rates.gd](voyage-catalog/market_rates.gd)。确认成交后查现金与各船货单，取消或失败时检查二者是否保持原值。
3. 若账目正确、显示有误，再查 [md_purse.gd](voyage-catalog/md_purse.gd) 的 `present_amounts()` 与 `_show_cash()`。携带金 `balance` 按每 10,000 金折成一个金块，余数显示为金币。宝箱显示独立的银行存款 `bank_account`，不应加进随身现金。
4. 跑 `pc_market_quantity` 与 `pc_payments`。改动跨船结算时再跑 `trade_atomicity`，手动确认最大数量、取消、成交和重新打开菜单后的数值。

### 例二　改福州海口的交战条件

- [east_voyages.json](voyage-catalog/data/east_voyages.json) 中，`ming` 有 13 章，`urano` 有 14 章。福州海口分别在 `ming[2]` 和 `urano[2]`，战斗标识为 `ming_fuzhou_clash` 与 `urano_fuzhou_clash`。先分清 `before` 战前对白、`battle` 战斗标识和 `lines` 战后对白。
- 在 [east_voyages.gd](voyage-catalog/east_voyages.gd) 看 `current()`、`ready()`、`finish()`。具体战斗目标与说明见 [east_conflict.gd](voyage-catalog/east_conflict.gd) 的 `SCENES`，走位、入场和演出见 [east_stage.gd](voyage-catalog/east_stage.gd)。修改一方时，记得从另一方视角再验一遍。
- 若移动章节顺序或改变选项含义，复核 `EDITION`、`save_state()` 与 `restore()`，检查旧存档中的章节和选择能否正确恢复。跑 `east_voyages`、`east_conflict`、`east_bonds` 与 `east_save_edition`。

## 其他常改的位置

下表中的路径相对于 `voyage-catalog/`。

| 改动 | 入口与关联文件 |
| --- | --- |
| 原作六线 | [story_zh.gd](voyage-catalog/story_zh.gd)、[story_zh.json](voyage-catalog/data/story_zh.json) 与 `story_player.gd`。再查 `joao_dialogue.gd`、`ali_story.gd`、`catalina_story.gd`、`ernst_story.gd`、`otto_story.gd`、`pietro_story.gd` 及 `data/*_story_map.json`。奥托开篇另见 [otto_opening_map.json](voyage-catalog/data/otto_opening_map.json)。消息编号顺序不能当作剧情触发顺序。 |
| 东亚篇人物关系 | [east_bonds.gd](voyage-catalog/east_bonds.gd) 与 `data/east_bonds.json`。一起检查选项、后续对白和结局条件。 |
| 港口与街道 | [overseas_registry.gd](voyage-catalog/overseas_registry.gd) 与 `data/overseas.json` 管新增港口和区域货物。以宁波为例，同时核对 [门](voyage-catalog/data/port_135_doors.json)、[街道](voyage-catalog/data/port_135_streets.json)、[图块](voyage-catalog/data/port_135_tiles.json)，再看 `md_harbors.gd`、`md_town_map.gd` 与 `harbor_residents.gd`。 |
| 航行、消耗与风暴 | [lisbon_sea.gd](voyage-catalog/lisbon_sea.gd)、`jp_sea_motion.gd`、`sea_rations.gd` 和 `sailing_weather.gd`。核对计时、位移、消耗和事件触发各自的时间单位。 |
| 船型与船厂 | [shipyard.gd](voyage-catalog/shipyard.gd)、`regional_ships.gd`、`data/native_shipyard.json`、`data/regional_hulls.json`。`ship_art.gd` 按用途读取[船体侧视图](voyage-catalog/art/ships/SOURCE.md)和[海战俯视图](voyage-catalog/art/ships_battle/SOURCE.md)。 |
| 商会与战争 | [merchant_companies.json](voyage-catalog/data/merchant_companies.json) 定义商会、人员、经营区和航线。查 `merchant_board.gd`、`merchant_world.gd` 和 `merchant_wars.gd`。 |
| 常驻分舰队 | [trade_convoy_view.gd](voyage-catalog/trade_convoy_view.gd) 的 `_send()`、[trade_convoys.gd](voyage-catalog/trade_convoys.gd) 的 `station()`。`joao_opening.gd` 在 `_advance_bank_calendar()` 中调用 `advance_day()`，常驻经营逻辑见 `resident_trade.gd`。 |
| 海战 | [naval_battle.gd](voyage-catalog/naval_battle.gd) 管战斗状态和行动，`naval_battle_view.gd` 与 `md_battle_orders.gd` 管棋盘和指令。敌方决策见 `jp_battle_ai.gd`。 |
| 手柄、显示与声音 | [voyage_gamepad.gd](voyage-catalog/voyage_gamepad.gd)、`md_interface.gd`、`pc_options.gd`。配乐从 [voyage_music.gd](voyage-catalog/voyage_music.gd) 的 `set_soundtrack()` 追踪，音频分为 `music/hd/`、`music/md/` 和 `music/sfx/`。 |
| 存读档 | `joao_opening.gd` 的 `to_save()` 和 `restore()` 处理游戏状态。[opening_slots.gd](voyage-catalog/opening_slots.gd) 的 `write()` 和 `candidates()` 负责档位写入与恢复候选。另查 `captain_archive.gd`。设置保存在 `user://pc_options.cfg`。 |

## 本地验证

针对 R17.2b，请先阅读[日志、分舰队和改键复测](work/hd-r172b/README.md)。下方的早期用例保留作专项参考，部分界面文字及入口在高清版已经变动。

把第一行替换为本机 Godot 控制台程序的完整路径。以下示例在临时目录里为每个用例单独设置 `APPDATA` 和 `LOCALAPPDATA`，退出后恢复当前终端的原值。Godot 的资源导入缓存仍写入工程自己的 `.godot/`。临时目录保留，便于回查日志和测试存档。

```powershell
$Godot = 'C:\Tools\Godot\Godot_v4.5.2-stable_win64_console.exe'
$checks = @('east_pc', 'pc_market_quantity', 'resident_trade', 'allied_armada', 'east_save_edition', 'pc_soundtrack')
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('voyage-' + [guid]::NewGuid().ToString('N'))
$savedRoaming = $env:APPDATA
$savedLocal = $env:LOCALAPPDATA
Write-Output "Test data: $testRoot"
try {
    foreach ($caseName in (@('import', 'boot') + $checks)) {
        $caseDir = Join-Path $testRoot $caseName
        $env:APPDATA = Join-Path $caseDir 'Roaming'
        $env:LOCALAPPDATA = Join-Path $caseDir 'Local'
        New-Item -ItemType Directory -Force -Path $env:APPDATA, $env:LOCALAPPDATA -ErrorAction Stop | Out-Null
        $runArgs = @('--headless', '--path', '.\voyage-catalog', '--log-file', (Join-Path $caseDir 'run.log'))
        if ($caseName -eq 'import') {
            $runArgs += @('--editor', '--import')
        } elseif ($caseName -eq 'boot') {
            $runArgs += @('--quit-after', '18')
        } else {
            $runArgs += @('--script', ('res://tests/{0}_qa.gd' -f $caseName))
        }
        & $Godot @runArgs
        if ($LASTEXITCODE -ne 0) { throw "Godot failed: $caseName ($LASTEXITCODE)" }
    }
} finally {
    $env:APPDATA = $savedRoaming
    $env:LOCALAPPDATA = $savedLocal
}
```

可按改动替换 `$checks` 中的名称。脚本位于 [tests/](voyage-catalog/tests/)，文件名为用例名加 `_qa.gd`。请同时检查退出码、日志里的 `SCRIPT ERROR` 和各用例的结束标记。

| 验证内容 | 用例 | 正常结束时可见 |
| --- | --- | --- |
| 东亚选人、剧情、战斗 | `east_pc`、`east_voyages`、`east_conflict` | `EAST_MD_KEYBOARD_OK`、`EAST_OK`、`EAST_CONFLICT_PASS` |
| 人物关系与存档兼容 | `east_bonds`、`east_save_edition` | `EAST_BONDS_OK`、`EDITION_GUARD_OK` |
| 交易数量、支付与港内人物 | `pc_market_quantity`、`pc_payments`、`pc_port_people` | 各用例显示 `FAILURES: 0` |
| 商会、派遣与常驻贸易 | `merchant_board`、`trade_convoy`、`resident_trade` | `PANELS_OK`、`TRADE_CONVOY_QA_OK`、`RESIDENT_OK` |
| 大型海战 | `allied_armada` | `OPEN_SEA_20_V_20`、`ALLIED_ARMADA_FAILURES 0` |
| 选项与配乐 | `pc_options`、`pc_soundtrack` | `PC_OPTIONS_OK`、`PC_SOUNDTRACK` 且 `failures 0` |

两项早期回归在工程目录外，运行时将上方 `--script` 后面的参数分别替换为 [../work/godot-4.5.2/fleet_tracking_qa.gd](work/godot-4.5.2/fleet_tracking_qa.gd) 和 [../work/godot-4.5.2/trade_atomicity_qa.gd](work/godot-4.5.2/trade_atomicity_qa.gd)。这些路径由 Godot 相对 `voyage-catalog/` 解析。

脚本只覆盖各自的场景。改动菜单还要实际走一遍键盘和手柄的打开、移动、确认、取消、重进。改动剧情要从触发前的存档进入，观察走位、对白、选择与后续状态，存档后退出重开再验证。请区分单项回归、分段剧情和连续通关记录。

## 导出 Windows 版

仓库中的 [export_presets.cfg](voyage-catalog/export_presets.cfg) 已配置 `Windows`，对应 Windows Desktop、x86_64、独立 PCK。安装与 **4.5.2 stable** 匹配的导出模板。便携版 Godot 使用程序目录下的 `editor_data/export_templates/4.5.2.stable`。命令行导出前，先按上文导入资源。

请保留预设中的 `*.json`、`hd/gpu/*.hbt` 和 `hd/media/hydro_*.bin` 等包含规则，以及旧美术试稿和测试脚本的排除规则。导出预设不依赖维护者电脑上的绝对路径。

沿用上方的 `$Godot`，在仓库根目录执行以下命令。

```powershell
$dest = Join-Path (Get-Location).Path 'outputs\Voyage-local-Win64'
New-Item -ItemType Directory -Force -Path $dest | Out-Null
& $Godot --headless --path .\voyage-catalog --export-release Windows (Join-Path $dest 'Voyage.exe')
if ($LASTEXITCODE -ne 0) { throw "Export failed ($LASTEXITCODE)" }
```

将同次生成的 `Voyage.exe` 和 `Voyage.pck` 放在同一目录。如模板另有生成依赖文件，也一起保留。启动后核对选人、读取备份存档及「游戏设置 → 配乐版本」。导出只供个人验证，不能据此发布整包。

## 提交前

- 先用 `git status --short` 和 `git diff` 检查变动。首次导入可能生成许多 `.uid` 文件。只提交相关修改、必要的资源关联文件和测试，避免把个人存档、凭据、工作目录、构建包或本机绝对路径带入仓库。
- 说明改动目的、涉及的角色或港口、复现按键、预期与实测结果、存档影响，以及仍未测试的情况。提供新增材料时，请同时记录[来源和授权依据](docs/RIGHTS.md)。
