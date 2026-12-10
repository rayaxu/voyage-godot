# MD原版逻辑对账与重构蓝图

审计基线为日文 MD ROM `Daikoukai Jidai II (Japan).md`（2,097,152 字节，重算 CRC32 为 `E040F0DA`）、DOS 逆向参考 `coldshineb/koukai2@b83a94b`、Godot `edffe38` 基线及本次读取时的工作树，包括 R1-A、R1-C 资产。Godot 缺陷由实际入口和调用链定位。ROM 使用 Genesis Plus GX 1.7.6 在内存重放，另读取原始表和 68000 指令。对账引用的 `D/` 指 `F:/dsh/tools/ref-koukai2/`，`G/` 指 `F:/dsh/voyage-godot/voyage-catalog/`，`W/` 指 `F:/dsh/voyage-godot/work/`。`ROM $…` 为文件偏移，`RAM $FF…` 为 68000 地址，`:L…` 为引用行号。取证入口为 `W/uw2-translation-qa/play.py:L23–71,L93–136`、`W/rom-reference/md_text/extract_scenarios.py:L28–61,L81–123`、`W/asset-audit/extract_md_rooms.py:L97–153`。

下文用 **MD 回放** 表示观察过 RAM 或画面，用 **MD 静态** 表示从 ROM 指令、表或消息地址得出，用 **DOS 参考** 表示 DOS 规则或重制实现，用 **R2** 表示本工程拟定的接口与行为。边界探针会在内存设置时刻或门前位置，剧本分镜另使用正常开局输入。带具体取证任务的条目应在对应功能合入前补齐。Godot 端审计未启动工程。

## 一、港口进门逻辑与门格映射对账

### 坐标与设施身份

**DOS vs MD 差异，以 MD 为准。** DOS `ZA_DAT.DAT` 入口表配 96×96 街图、双格脚底碰撞，走路后 `doorAt()` 检查位置。参考库高清模式额外用 `doorEntryY()` 平移一格，开门后预先 `hy++`，关门退一步只在高清分支执行。MD 按 32×32 街图读门表，`$090F4C + 24*port_id + 2*slot` 为两字节门格 `(x,y)`，`FF FF` 缺门。`ROM $02B960–$02B9C0` 装表至 `RAM $FFA8F8`，`$02AA6C–$02AAB8` 以相机与角色格坐标之和查门。里斯本、塞维利亚均由 `(x,y+1)` 向上推入门槛。关门提示出现时可暂占门格，确认后回南侧站位。普通房间退出也回该站位。`D/docs/RE_NOTES.md:L320–332`，`D/web/src/scenes/port.ts:L1050–1090,L1130–1247,L1409–1429`，`W/uw2-translation-qa/seville_door_rules.py:L13–33,L46–62`，`W/uw2-translation-qa/probe_seville_walk.py:L31–39,L95–134,L135–164`。

用 ROM 对比 `G/data/*_doors.json` 和塞维利亚常量，100 个普通港 **853/853** 条门前格均与 ROM 门格向南一格一致。MD 的普通港布局目录为 `ROM $142FF4`，普通港与补给港共有 130 条港登记。当前 bug 集中在门表的消费、开门授权和回城锚点。`W/uw2-translation-qa/extract_md_towns.py:L14–15,L45–59`，`G/md_harbors.gd:L14–48`，`G/data/lisbon_doors.json:L1–45`，`G/seville_facilities.gd:L3–9`，`G/joao_opening.gd:L694–711`。

| ROM 槽 / R2 `facility_kind` | 里斯本 0 门格 → 门前格 | 塞维利亚 1 门格 → 门前格 |
|---|---|---|
| 0 `market` 交易所 | (11,21) → (11,22) | (22,16) → (22,17) |
| 1 `tavern` 酒馆 | (27,18) → (27,19) | (6,18) → (6,19) |
| 2 `shipyard` 造船厂 | (27,24) → (27,25) | (28,24) → (28,25) |
| 3 `port_office` 出港所 | (19,24) → (19,25) | (13,22) → (13,23) |
| 4 `inn` 旅馆 | (11,15) → (11,16) | (10,16) → (10,17) |
| 5 `palace` 王宫 | (16,4) → (16,5) | (16,4) → (16,5) |
| 6 `guild` 公会 | (11,9) → (11,10) | (27,10) → (27,11) |
| 7 `residence` 宅邸／专家设施 | (25,12) → (25,13) | (27,4) → (27,5) |
| 8 `bank` 银行 | (22,18) → (22,19) | (22,10) → (22,11) |
| 9 `item_shop` 道具店 | (5,9) → (5,10) | (28,16) → (28,17) |
| 10 `worship` 教堂／清真寺 | (3,21) → (3,22) | (10,11) → (10,12) |
| 11 `fortune_teller` 占卜馆 | 缺门 | (3,9) → (3,10) |

上表可按 `seville_door_rules.doors(rom, port)` 逐行重算，里面还检查门砖 `0x89..0x8B` 及上方招牌。Godot 数据保存的是右列箭头后的站位。R2 导入时一次性建立 `DoorRef{port_id, door_id, rom_slot, door_cell, approach_cell, exit_cell, facing, room_variant, tags}`，保留原始槽和三种坐标。世界格从左上零起算，`+x` 向右、`+y` 向下。`approach_cell = door_cell + DOWN`，默认 `exit_cell = approach_cell`，由剧情显式覆写。16 像素 ROM 格与 PortUI 的 32 显示像素只在渲染换算，`world_px = (cell + 0.5) * tile_size`。同屏点击优先识别实际门砖，屋顶导览使用单独的点击区和显式 `door_id`。`W/uw2-translation-qa/seville_door_rules.py:L23–33,L87–94`，`G/md_town_map.gd:L3–21,L25–33`，`G/port_ui/scripts/port_ui.gd:L165–195,L248–276,L558–589`。

### 运行链的缺陷与修法

| 实机症状／根因 | 原版证据 | Godot 定位与精确修复 |
|---|---|---|
| **红鲸亭、旅馆混名，占卜门在地图上消失。** 特殊约翰线把 `inn` 当槽 1，里斯本 `ENTRANCES` 漏 4，外港桥接仍只遍历约翰十个设施名。模型有 `door_4` 和 `door_11`，按钮与地图可见设施因此不一致。 | `D/docs/RE_NOTES.md:L328–332,L409–420`。`W/uw2-translation-qa/seville_door_rules.py:L17–33`。MD 回放塞维利亚占卜馆 15:30 闭、16:00 进槽 11。 | `G/joao_opening.gd:L47–57,L701–720,L1018–1031`，`G/lisbon_street.gd:L6–12`，`G/port_ui_bridge.gd:L8–28,L94–105`，`G/port_ui/scripts/port_ui.gd:L20–22,L248–278`。按房门逐条生成地图、目录和交互卡。旧里斯本 `inn/inn_intro` 迁移为 `tavern`，外港 `door_4` 解读为 `inn`，槽 11 保留自身 ID。`home` 只作为旧存档别名。 |
| **门前一格之外也可能触发，拖着向上走却不进。** `door_ty` 存的是站位，`_door_ahead()` 又拿它当门格，命中时玩家仍在门前两格。`try_enter_ahead()` 再以脚下补判，`_process()` 对拖拽跳过入口检查。靠近 44 px 和 `E/Enter/Space` 又是第三套判定。 | `D/web/src/scenes/port.ts:L1130–1145,L1409–1415`。MD `ROM $02AA6C–$02AAB8`，`W/uw2-translation-qa/seville_door_rules.py:L36–62`。 | `G/port_ui/scripts/port_ui.gd:L433–471,L496–538,L570–589,L1695–1727,L1758–1770`。所有行走输入提交同一格步。只有 `from==approach_cell && to==door_cell && dir==UP` 才发出 `TryEnterDoor`。平滑运动在格边界确认，长按只发一次，放开或退出本次交互才能重触发。普通上下左右、虚拟十字键、拖动和手柄共享末步判定。 |
| **点建筑、直达、底栏和侧栏可绕路进门。** 建筑矩形是 `5×3` 推算，寻路到最近可走点就 `open_facility`，速行直改 `player_pos`，快捷键、侧栏 `_act`、设施间底栏也可从远处直接进。 | `D/web/src/scenes/portmove.ts:L1,L20–76,L107–120`，BFS 约束卫兵及途中营业门户，瞬移是参考库扩充。MD `W/uw2-translation-qa/probe_seville_walk.py:L95–134`。 | `G/port_ui/scripts/port_ui.gd:L630–663,L1082–1125,L1421–1447,L1512–1518,L1914–1964`，`G/opening_view.gd:L994–1022,L1748–1767,L1777–1820`，`G/lisbon_street.gd:L64–92,L144–163`。点门走到精确 `approach_cell` 后合成一次 ↑。点屋顶和侧栏走同一导览命令。门前不可达则取消，途中穿门触发与 NPC 堵路按同一规则处理。可选瞬移必须先验连通、卫兵与目标，落站位后仍提交该命令。 |
| **闭市仍变成室内，银行尤其显眼。** UI 标记读 `facility_open`，已绑定的 `open_facility` 先发信号。`actions()` 为可见门生成动作，`act()` 校验字符串之后先改变 `location/seville_slot`，各柜台才用开门函数拦服务。银行闭市页甚至用街景充当室内图。 | MD 回放里斯本银行 03:30 和 20:00 被拒，04:00 与 19:30 可进。`ROM $02A0EA–$02A15A,$02A330`。`D/web/src/scenes/port.ts:L1147–1193,L1304–1323`。 | `G/port_ui_bridge.gd:L240–250`，`G/port_ui/scripts/port_ui.gd:L1598–1626,L1974–1999`，`G/joao_opening.gd:L885–915,L963–1053,L1633–1636,L2015–2042,L2174–2180,L3851–3853`，`G/opening_view.gd:L1296–1307`。模型先执行 `DoorGate.evaluate(attempt, snapshot)`。`ClosedHours` 在街上播拒绝、回站位、零耗时。银行交易以已接纳的 `FacilityVisit` 授权。可选等开门生成 `WaitUntil` 并在回到原门前后重推门。 |
| **宅邸牌总亮、剧情锁和王宫两层门禁混用。** 桥接把所有 `home` 标真。里斯本旧宅邸可进定帧页，外港 `facility_open(7)` 另有主角和章分支。王宫当前在切地点后检查卫兵，普通准入又在 `_court_status` 与菜单判断。 | `D/docs/RE_NOTES.md:L330–331,L417–425`，`D/web/src/scenes/palace.ts:L117–140`。MD 塞维利亚约翰在 08:00 推槽 7，`building=7, inside=0`。普通宅邸时钟分支全天，外观及剧情另判。`ROM $02A100–$02A15C,$02A198–$02A22E,$02E892–$02EA38`，`W/uw2-translation-qa/probe_seville_walk.py:L182–198`。 | `G/port_ui_bridge.gd:L242–250`，`G/joao_opening.gd:L736–750,L963–1009,L1112–1138,L2047–2106,L2214–2230`，`G/data/md_harbors.json:L26–37,L965–975,L1266–1291`。门模型分别返回 `ExteriorOnly`、`StoryLocked`、`StoryOnly`、`EnterRoom`。场景层另用 `RequestAudience` 判召见、爵位、外宾资格和守卫反应，区分宫门拒绝与内厅拒见。四个外观宅邸（2、74、97、98）按主角、旗标、触发点分别覆状态。约翰奉命出海后禁入，露琪亚捎信后才开放母亲的 `22:00–23:30` 四格约见。 |
| **出港确认混合进出港所、补给与真正启航。** `Q`/底栏的演示确认写死里斯本和 30 桶提示，确认信号接到 `pier`。外港街上另外提供离港动作。约翰返里斯本直接置 `pier`，其他主角用街道。 | `D/docs/RE_NOTES.md:L321,L398–405`，`D/web/src/scenes/wharf.ts:L8–25`。MD 门槽 3 与海路到港分开，塞维利亚由海进入的回放入口见 `W/uw2-translation-qa/probe_seville_walk.py:L63–85`，全船启航约束探针见 `W/uw2-translation-qa/departure_watch.py:L7–53`。 | `G/port_ui/scripts/port_ui.gd:L652–663,L2237–2273`，`G/opening_view.gd:L1748–1767,L1806–1808,L2316–2335`，`G/joao_opening.gd:L1018–1021,L1051–1053,L1619–1630,L2109–2134,L2847–2886`。采用 `HarborArrived → Street@port_office.approach`，特殊补给港进入其独立柜台，普通港需推槽 3。`SailRequested` 在出港所验证资格、驾驶水手及补给，确认后一次性结算并切海图。 |
| **回城偶尔跳到猜测的出生点。** 回落依赖 `before` 字符串和 `before_slot`，剧本换幕、同港房间切换及读旧档会丢失双向门锚。特别是从 `manor` 到 `square` 用默认 `MANOR`，非门栈。桥接无站位时曾默认外港码头或里斯本宅邸，若绑定站位格不可走则沿用 UI 的出生点。 | MD 回放 `slot 8` 从 (22,19) 入、出到 (22,19)，`slot 9` 出到 (5,10)，旅馆从 `step_from` 复位。`W/uw2-translation-qa/probe_seville_walk.py:L135–164`。DOS `D/web/src/scenes/port.ts:L1192–1218,L1241–1247`。 | `G/opening_view.gd:L2282–2303,L2361–2377,L2417–2421`，`G/port_ui_bridge.gd:L309–324`，`G/port_ui/scripts/port_ui.gd:L349–355,L378–399`。进门保存 `EntranceToken{visit_id,port_id,door_id,approach_cell,return_facing}`，楼内切舞台继承同一 token。拒绝、退出、住宿、剧情强制退场统一用归返命令，地图迁移时验证 walkable，失效按同门站位、可达邻格、该港码头顺序恢复。 |

**入口顺序。** 用当前格与方向确认尝试 → 查门存在性、街道碰撞与现行时间窗 → 处理确定的外观/剧情锁 → 建立待结算的 visit，调度共通与主角入场事件 → 按 MD 路径处理声望、守卫及资格 → 演出或进入柜台 → 走室内出口并一次性结算。时钟与脚本读取同一个 `entry_tick`。返回值区分门槛拒绝、已入场但拒接待、已入场后剧情强制退出，只有后两类需要落入实际 ROM 入场耗时分支。MD 普通低声望分支排除槽 3、5、7、10，另排除海盗港，`standing<80` 时 `rand(3)==0 && rand(100)>standing+20` 可触发，已存在的室内场景有分支保护。王宫使用自己的守卫链。`ROM $02A15C–$02A22E,$02A23A–$02A31E`，`D/web/src/scenes/port.ts:L1192–1247`，`G/joao_opening.gd:L2030–2106,L2214–2230`。

**验收样例。** 里斯本 08:00 在 (22,20) 向上一步只到银行门前，再推才进。03:30 同门只显示街上拒绝，确认后落 (22,19)。点红鲸亭和旅馆走到两条不同路线。塞维利亚 16:00 占卜馆可正常进出，宅邸在约翰开局正确拒绝。键盘、十字键、拖拽、点门、目录及快捷键在相同输入状态得到同一门 ID、同一结果、同一回落格。


## 二、游戏内时钟与进出门时间流逝对账

### 时钟单位、耗时归属及营业表

**DOS vs MD 差异，以 MD 为准。** DOS 72 刻/日、20 分钟/刻，入场成本 `rng(3)+2`，即 40/60/80 分钟。MD 48 刻/日、30 分钟/刻，`ROM $018E00–$018E30` 按 `tick/2` 和奇偶换算显示。`$02A162–$02A172` 调 `$00766E(3)` 后加 1，成本为 **30、60 或 90 分钟**。成功入场选出 `door_ticks=1+rng(3)` 并准备到 `RAM $FF8FBA`，场内开场和菜单仍读 `entry_tick`。`$02841C–$028470` 从港口动作返回后加一次成本。因此玩家出房时看见钟跳，归因于这次访问的入场成本。出门动作无第二笔费。纯走路、原地等现实帧、逐页对白无成本，闭市回绝为 0。实测约翰走红鲸亭门口到宅邸，09:00 保持。银行 04:00 进柜台，离开至门前显示 05:00（抽到 2 刻）。道具店 02:30 进时仍为夜柜，离开至 (5,10) 为 03:30（2 刻）。`D/docs/RE_NOTES.md:L277–288,L328–332`，`D/web/src/scenes/port.ts:L1180–1247,L1363–1449`，`D/web/src/game/clock.ts:L178–194,L197–249`，`W/asset-audit/extract_md_rooms.py:L41–49,L173–200,L367–404`。

营业表使用**半开区间**。24:00 为前一日终点。“全天”仅指时段条件，门的存在性和角色资格单独判。

| 槽位／设施 | MD 原版，`tick∈0..47` | DOS 源及差异 | 当前缺陷与修复 |
|---|---|---|---|
| 0 交易所、2 造船厂、5 王宫、6 公会、8 银行 | `8≤t<40`，04:00–20:00 | 同墙上钟时段，DOS 刻 `12..59`。`D/web/src/scenes/port.ts:L1147–1158`。MD `ROM $02A100,$02A118–$02A124`。 | `G/seville_facilities.gd:L12–21` 比较式正确。`G/joao_opening.gd:L963–1053,L2015–2042` 先入场才问开门。以统一 gate 在移动成立前判。 |
| 1 酒馆 | `t<8 ∨ t≥16`，08:00–翌日 04:00 | 同墙上钟时段，DOS `t<12 ∨ t≥24`。MD `ROM $02A100,$02A13E–$02A148`。塞维利亚 03:30 可进、04:00 拒绝。 | `G/joao_opening.gd:L987–994,L2043–2046`。将外门营业、约翰酒馆主线触发窗、宿店交互分别判断，剧情触发窗只限制剧情。 |
| 3 出港所、4 旅馆 | 全天 | 同样全天。`D/docs/RE_NOTES.md:L328–332,L398–411`。MD `ROM $02A100–$02A116,$02A158–$02A15C` 的默认分支。 | `G/joao_opening.gd:L1028–1031,L2363–2385,L2863–2886`。到港、进出港所、柜台补给及启航分开。睡觉只来自真正的旅馆。 |
| 7 宅邸 | 时段层全天。里斯本公爵夫人支线允许 `44≤t<48`（22:00、22:30、23:00、23:30），须先有邀请旗 | DOS 宅邸全天，剧情 66..71 六刻。`D/docs/RE_NOTES.md:L329,L574–575`。MD `ROM $02A10E,$0DD2E8`，`W/rom-reference/md_text/translate_zh/joao.txt:L5–26,L73,L95–97`。 | `G/seville_facilities.gd:L20` 全槽返回 false 混入开篇条件，`G/joao_opening.gd:L736–750,L993–994,L1986–1995` 与桥接 `L242–250` 各行其是。改用剧情 gate 显式收窄。 |
| 9 道具店 | `16≤t<40` 或 `4≤t<6`，08:00–20:00，以及 02:00 和 02:30 两个夜刻，03:00 已关 | **DOS vs MD 差异，以 MD 为准。** DOS 02:00、02:20、02:40（`6≤t<9`）。MD 门 `ROM $02A126–$02A13C`，库存另在 `$025FC0–$026026` 以同一时刻判断 3/4 个记录，`FF` 空位不列。里斯本回放 01:30、03:00、20:00 拒绝，02:00、02:30、19:30 可进。`D/web/src/scenes/itemshop.ts:L32–53`，`D/docs/RE_NOTES.md:L415`。 | `G/outfitter.gd:L37–54` 时段正确。`G/port_ui_bridge.gd:L51–57,L66–88` 和 `G/port_ui/scripts/port_ui.gd:L1868–1911` 把整段夜色标为秘宝夜。`G/joao_opening.gd:L3655–3672` 在交互时读全局钟，接入入场预扣后会误关柜。统一用 `visit.entry_tick` 和 ROM 第 4 格有效性锁定本次库存与问候。 |
| 10 教堂／清真寺 | `t≥8`，04:00–24:00 | 同墙上钟时段。MD `ROM $02A14A–$02A15A`。宗教资格是另一判定。`D/web/src/scenes/church_inn_fortune.ts:L52–68`。 | `G/joao_opening.gd:L415–417,L976–981,L1054–1057` 有约翰教学赠礼与宗教服务重叠。时间 gate 前置，资格和延迟赠礼分别交给设施脚本。 |
| 11 占卜馆 | `t≥32`，16:00–24:00。塞维利亚回放 15:30 拒绝、16:00 可进 | 同墙上钟时段，DOS 刻 `48..71`。MD `ROM $02A150–$02A15A`。`D/web/src/scenes/port.ts:L1154–1158`。 | `G/seville_facilities.gd:L19` 比较式已有，`G/port_ui_bridge.gd:L94–105` 丢门。导览、地图、柜台同读槽 11。 |

### 设施动作与日结

**MD 静态结算边界。** 入场处理 `$02A0AA–$02A33C` 把 `$FF8FBA` 写在脚本／内场调用前，`$02A312–$02A338` 返回该次消耗或归零。柜台内常规确认在同一 `$02E892–$02EA38` 设施调用及其子菜单中进行。下表中的 `+0` 指动作本身没有已发现的固定游戏时钟加算。特殊剧本可以显式改期，制作、调查、任务期限用跨日计数。DOS 参考库也把入场返回值加到外部钟，店内的动画帧、对话等待和工期各有独立尺度。

| 动作 | ROM / DOS 证据与结算 | 当前实现、缺口与修法 |
|---|---|---|
| 旅馆住宿 | MD `ROM $044790–$044854` 默认 `wake=16`，选否再输入小时 `h`，写 `$FF8D78=2*h`，置 `$FF0019 bit7`。日循环 `$028450–$02849A` 与 `$030FCC–$031020` 完成本日，翌日指定整点醒。回放 02:00 与 23:00 办理均是 **日期+1、08:00**，落 (11,16)，原访问成本不再叠加至起床钟。约翰邀约文本也明确可选 22:00。DOS 手册默认 08:00，重制 `innWakeSlot=3*h`。`W/rom-reference/md_text/translate_zh/joao.txt:L95–97`，`W/uw2-translation-qa/probe_seville_walk.py:L135–164`，`D/docs/RE_NOTES.md:L411`，`D/web/src/scenes/church_inn_fortune.ts:L44–50`。 | `G/joao_opening.gd:L1640–1641,L2001–2006`，`G/opening_view.gd:L2514–2523`。当前日期和时刻写法已近似住宿结果，里斯本旅馆入口缺失，且没有待结算 visit。由 `Sleep(wake_tick)` 一次完成日结、取消该 visit 的普通加算、回原门，保留 08:00 默认与选择其它整点。 |
| 公共请客、请航海士喝酒、拜访女招待 | 常规本身 `+0`，分别结算金钱、热度／好感、传闻或调查状态。MD tavern 门例程及内场返回 `ROM $02A312–$02A338,$02E892–$02EA38`。DOS 公共饮酒和航海士请客分别见 `D/docs/RE_NOTES.md:L355–369`，`D/web/src/scenes/tavern.ts:L69–124,L332–375,L587–622,L916–923`，女招待调查等待是天数。 | `G/joao_opening.gd:L334–382,L1648–1665,L1710–1714`。当前公共动作为固定 10 金的邀约接口。拆为酒量报价、单个航海士、女招待付费会话三种命令。当前时刻冻结，跨日推进调查。详细对白状态见第三章。 |
| 投资 | 通常 `+0`，现金和当月投资当场变，影响本月/下月的字段分别提交。MD 在 `ROM $057D34–$057DDA` 有商业/工业累计 50,000 分支，月结链 `$030554–$030578` 调用经济。DOS 成交及 `⌊invest/300⌋` 月结见 `D/docs/RE_NOTES.md:L290–300,L348,L390`，`D/web/src/ui/buildings/market.ts:L466–492`，`D/web/src/ui/buildings/shipyard.ts:L970–997`。 | `G/joao_opening.gd:L2153–2166`，`G/economy.gd:L121–195`。保留现有 MD 数据与交易事务，提前提交门耗时会错误切月。以 `visit.entry_tick` 对应日期归属成交，退出后才跑月结。 |
| 订造、取船、改修 | 常规 `+0`。下单产生工期，跨日倒数，认领在到期后。DOS `D/docs/RE_NOTES.md:L288,L378–394` 用 `trunc((100−floor(工业/50))*基础耐久/100)`，MD 工期和材料以现有 ROM 表和验证报价为准。MD 日循环 `ROM $030FCC–$031020`，造船分派的通用入场时钟见上一段。 | `G/shipyard.gd:L109–172,L268–314`，`G/joao_opening.gd:L3233–3241,L3272–3285`。`fleet_yard_wait` 直接改天数且保留旧时刻，绕过完整日结。列为可选等候，目标取指定日期与时刻，经 `WaitUntil` 日结后从原门重新进，施工时间用 `ready_day`。 |
| 补给、维修、启航 | 普通采购/卸补给 `+0`，没有每桶时费。出港所本身有访问成本，海上起航首日补给单独处理，靠泊另经海图日程。`D/docs/RE_NOTES.md:L398–405,L471–489`，`D/web/src/domain/economy.ts:L123–135`，`W/uw2-translation-qa/departure_watch.py:L14–53`、`ration_rom_probe.py` 的日程探针，MD 时钟 `ROM $02841C–$02849A`。 | `G/joao_opening.gd:L2109–2134,L2363–2396,L2869–2886`，`G/lisbon_sea.gd:L365–400,L448–495`。保留按舰载重、价格和首份口粮，拆 `HarborArrived`、`FacilityVisitFinished`、`SailConfirmed` 三条事件，旧 `_enter_harbor` 整体固定 +1 不代替进门成本，单独对取海上到港耗时。 |
| 礼拜／捐献 | 常规本身 `+0`，资格和运气是动作结果。DOS 同日礼拜标记见 `D/docs/RE_NOTES.md:L412`。MD 门资格由 `ROM $02A14A–$02A15A,$02E892–$02EA38` 先分派，教会事件见 `ROM $0DD773` 及 `W/rom-reference/md_text/translate_zh/joao.txt:L101–134`。教会日标记与捐款分支需以原版同日两次进门回放锁定，DOS 捐赠系数留作对照。 | `G/joao_opening.gd:L415–417,L1684–1691,L4194–4195` 进门即清 `prayed_this_visit`。若 MD 标记按日，当前可重进刷运气。把礼拜资格、增益、捐款和剧情 1,000 金分开，日标记由 `DayEnded` 清，MD 回放确认位域后绑定。 |

需要区分两个同名的月标尺。**MD 日历**读取 `RAM $FFA53C/$FFAA25/$FF8E75` 三个运行字段，存档副本为 `$FF0013..$FF0016`。闰日函数 `ROM $013544–$01358E` 对加 `1500` 后的年份检验 4、100、400，实际分支是“被 100 整除且不被 400 整除”才取闰日。保留既有纪元/边界兼容，`G/joao_opening.gd:L61–64,L2282–2301`。DOS 手册记载仅同时被 4/100/400 整除才闰，属 **DOS vs MD 差异，以 MD 为准**。**MD 公会期限**使用另一 30 天月标尺，沿用 `_guild_clock` 和 `MONTH_TICKS`。`D/docs/RE_NOTES.md:L277–304`，`G/joao_opening.gd:L3895–3914`。

**银行。** MD 月末链 `ROM $030554–$030578` 调用 `$02EABE–$02EB62`。有符号百位 `Q` 为 `RAM $FF067C`，余数 `R` 为 `$FF067E`。`B=100*Q+R`，`p=3 if Q≥0 else 10`，`B'=clamp(B+trunc(B*p/100),-1000000,1000000)`，月结编码 `Q'=floor(B'/100), R'=B'−100*Q'`。柜台负数整百的编码另走 `ROM $044A58–$044BC8`，保留 `Q=-11,R=100` 可表示 `−1000` 的兼容。内存回放在 5 月 31 日住宿至 6 月 1 日 08:00，`+1000→+1030`、`−1000→−1100`，当晚门成本没有追加到翌日钟点。DOS 参考计算同样分存贷，`D/web/src/game/monthly.ts:L41–57,L85–108`、`D/web/src/domain/economy.ts:L16–52`。`G/joao_opening.gd:L2174–2211,L2233–2279` 的利息算术基本吻合，批量预设最终日期且把经济、发薪、利息分批执行，无法忠实复现跨月逐日顺序。每跨一个月结算一次，按相邻日期处理许可证、银行、经济、舰队与工资，保留失败标记和账务变动的原子性。

### 统一推进公式与回归边界

`WorldClock(day, tick_30m)` 是唯一时间源，`minute_of_day = 30*t`，`hour = floor(t/2)`，`minute = 30*(t mod 2)`。`TownPresentation.phase` 只影响色调，`has_secret = doorExists(9) && 4≤t<6 && stockSlot4Exists(port)`。进入一次生成并保存 `FacilityVisit(visit_id, entry_day, entry_tick, entry_cost, clock_committed)`，柜台全用 visit 快照，视觉动画使用自己的帧时钟。结算规则为

~~~text
拒绝且未进入          day,tick 不变
普通访问结束          s = tick + entry_cost
                      s < 48 时 tick=s
                      s >= 48 时正常日结，翌日 tick=0
旅馆睡眠结束          本日结束一次，翌日 tick=2*wake_hour
可选等候或脚本改期    逐次跨过日界，进入显式目标日期和 tick
海上推进              用实际接受的海步循环推进，日界执行海上口粮等结算
~~~

`ROM $02841C–$02849A,$0284C8–$028692,$030FCC–$031020` 表示港口动作返回值加到当前刻，跑完本日后由日终重填开刻。自然越界与住宿分别取 0 与醒来刻，R2 普通访问越界按 ROM 日终语义处理，不沿用海上批量加刻的模 48 余数。岸上日结和海上日结应共享日历入口，保留各自的后续动作。回放脚本、柜员对白、速行和快进都不得额外跑日结。

| Godot 不一致 | 根因及修正 |
|---|---|
| `seville_tick` 名称虽仍指塞维利亚，却覆盖 6 主角和海陆。新约翰默认 11（05:30），其余开局多写 16，首航硬设 36，港口建议使用的时刻与脚本互相覆盖。 | `G/joao_opening.gd:L140–180,L690–691,L1758–1765,L1875–1891,L1943–1952,L1986–2021,L2109–2126,L2878–2886`。初值按各自 MD 起点，约翰开局正常回放是 08:00，红鲸亭／宅邸的差异来自两次原版入场抽签，首航常数只保留为回归样本。剧情到期用绝对 `day*48+tick`，移除回拨相同时钟的多条代码。 |
| 进设施与退街都不计原版访问成本。`wait_open` 在已经切室内后重新匹配公共时段。`night_visit` 可在白天瞬间跳 22:00。 | `G/joao_opening.gd:L1986–2024,L2030–2055,L3851–3853`。按 visit 提交，门拒绝保持街道，现代等候走目标门复判。住宿及等候都经过统一命令。 |
| 海航用距离批量跨日，`_advance_voyage_days` 遇多明戈或失败可截断；调用者仍用请求的 `ticks/days` 写钟、喂 `ali.sea_time`。首航口粮走 `_consume_sea_days`，变量名把航行天数和日历天数混淆。 | `G/joao_opening.gd:L2115–2126,L2704–2763`，`G/lisbon_sea.gd:L365–400,L448–495`。推进返回 `consumed_ticks`、`days_crossed` 与中断点。事件锁后保存余程，恢复再继续，首航预扣用独立命令。 |
| `T` 键可在实玩覆盖格式化钟和色调，目录与模拟柜台另用 `open_night`。时相夜间统一显示“秘宝夜”，白天统一“开市中”。 | `G/port_ui/scripts/port_ui.gd:L652–663,L1865–1911,L1914–1964,L2165–2184`，`G/port_ui_bridge.gd:L37–88,L320–357`，`G/opening_view.gd:L1352–1358`。预览时钟隔离到编辑器/独立预览。实玩所有时刻和可用原因订阅同一提交结果，明确显示 02:00 两个夜刻及空库存港，普通夜晚只显示时刻。 |

**验收。** 固定 RNG 分别跑 1/2/3 刻。闭市、取消地点确认、原地站立、反复渲染、按键快进、柜员来回对话均为 0。检查 01:30/02:00/02:30/03:00、03:30/04:00、07:30/08:00、15:30/16:00、19:30/20:00、21:30/22:00、23:30/翌日 00:00。复跑 `5/31 23:00` 住宿、跨月正负利息、整百负值、最后一天自然越界、从房内读档后离开，并核对港口日结与海上口粮分别计一次。


## 三、房间内人物对白状态机对账

### 原版的触发顺序

**MD 回放。** 约翰第一次进红鲸亭，`inside=1, building=1`，角色沿过道上行，逐次弹出卡洛塔、露琪亚、约翰的对话，最后退街。再次进宅邸是门厅马尔科和红毯厅公爵两套舞台。普通银行进场走到柜台前，退出能沿室内路径下行并回银行门前。塞维利亚探针按室内 NPC 站位定交谈格，面朝上并送 MD C，与门外 ↑ 判定分开。主角剧情 `SNDT` 入口表按 `(触发键, PC)` 索引，每个消息有独立 ID、名牌和宏参数。房内的 NPC、发言人和菜单都依赖当前这次交互。`W/uw2-translation-qa/seville_door_rules.py:L46–78`，`W/asset-audit/extract_md_rooms.py:L367–418,L428–515`，`W/rom-reference/md_text/extract_scenarios.py:L50–78,L81–123`，`W/rom-reference/md_text/translate_zh/joao.txt:L27–73`，`ROM $02A198–$02A22E`。

**DOS 参考的顺序。** 营业判断之后查共通与主角剧本，剧本返回值决定是否交给设施处理器。设施工作台有独立问候及选择，工作台关闭会清窗口和上下文。后续操作以不同事件键进入王宫晋见或公会接活。男／女主角、柜员、酒吧女郎、航海士、水手各有自己的身份和流程。**DOS vs MD 差异，以 MD 为准。** DOS 的消息号、概率和是否自动进账簿只作参考。MD 先按房间回放确认来客路径、谁先说、是否还需 C，以及具体邀请／女招待规则。`D/web/src/scenes/port.ts:L1180–1247`，`D/web/src/scenes/buildings.ts:L278–310,L415–480`，`D/docs/RE_NOTES.md:L353–369,L409–425,L548–575`。

### 错乱的直接原因

| 症状 | 可定位的根因 | 精确改法与证据 |
|---|---|---|
| 寒暄挂到另一人的脸下，首次出航前不出现，同一个房间反复回显。 | `G/joao_daily.gd:L1–12,L24–60` 明示工程自写回访文本。`G/joao_opening.gd:L4060–4117` 以 `location` 字符串取 place，只覆盖少量旧里斯本页，`daily_index=(visits−1+2*day+floor(t/8)) mod count`，且 `!_departed` 时停播。`G/opening_view.gd:L241–267,L1033–1048,L1361–1366` 在 render 里计次，换页、存档重载和同地点回访各由 UI 的 `_daily_seen` 改写状态。只要已有一句台词就把寒暄接到这句后面，沿用首句说话人。 | 进门成功时分配 `visit_id`。在 ROM 允许问候的阶段，以真实柜员 actor 和入口为键递交一条 `Greeting`，当次消费后保留进度，render 为纯读取。问候可在另一场成功拜访再次播。自写回访句放到可选扩充文本，原版规则用真实消息及场景旗标。`D/web/src/scenes/buildings.ts:L310–338,L453–480`，`D/web/src/ui/buildings/office.ts:L64–84`，MD 开场消息及条件 `W/rom-reference/md_text/translate_zh/joao.txt:L5–31,L65–73`。 |
| 主线插页用错头像，后续台词被压成一页，主线与系统通知互盖。 | `G/story_player.gd:L20–48` 本有 ROM ID、说话人、名牌、立绘与分段，`L71–108` 又合并为多行文本。同一人的名字被折叠，缺宏回退整页。`G/joao_dialogue.gd:L13–29` 返回字符串，`G/opening_view.gd:L1369–1387` 通过第一个全角空格猜说话人，只找一次肖像，拼上奖励和寒暄后把整块显示。`G/opening_view.gd:L2348–2358,L2380–2386` 把收据覆到设施 `quote`，头像仍是原柜员。 | `StoryPlayer` 保留为消息解析器，输出 `DialoguePage{group,id,segment,speaker_id,nameplate_id,portrait_id,text,requires_ack}`。队列一次一页，名牌开关也为指令，程序收据有独立 `Notice` 通道。缺宏在加载/构建校验拦截，只对该 ID 用经核定的替补。`D/docs/RE_NOTES.md:L568–572` 的窗口/按键/头像指令和 MD `W/rom-reference/md_text/extract_scenarios.py:L64–78,L105–123`。 |
| 日常、任务、主线各自争用同一个面板。 | `G/joao_opening.gd:L837–868,L920–962,L4088–4099` 各用自有判断顺序。`tavern_drink` 先被加入列表，随后若 `tavern_page>=0` 又加主线继续，进入 `act()` 可先扣 10 金。`G/opening_view.gd:L802–804,L954–991,L1261–1269,L1378–1418` 依 `_story_quiet` 等临时状态重建，事件锁与按钮授权来自不同判断。 | 解析器一次选定当前 `DialogueRequest` 与可用命令集合，剧情占有 `InputOwner` 时暂存柜台命令。剧情结束以显式 `ResumeCounter` 或 `ReturnOutside` 收束。`D/web/src/scenes/port.ts:L1197–1241`、`D/web/src/game/story_runner.ts:L420–442,L475–512`，MD `ROM $02A1A4–$02A230`。 |
| 酒馆女招待、航海士和众人请客互作通用选项，内容经常只剩收款提示。 | `G/joao_opening.gd:L247–255,L334–382,L1648–1665,L1710–1714,L2591–2669`。`host_visit` 对港 ID 记已收费，后续只讲发现、送礼，某些主角直接屏蔽。`tavern_drink` 固定扣钱并发王室邀约。`treat_officer` 另有好感，公共酒局缺酒量、热度及通用传闻分派。仅用 `last_receipt` 不能表达“等待报告、可领取、已领”。 | 酒馆输出三个不同命令 `TreatRoom(quantity)`、`TalkToOfficer(actor_id, action)`、`TalkToBarmaid(actor_id)`。女招待状态 `Idle→Paid→SelectVerb→Reply`，调查子状态 `Unassigned→Pending(due_day,target)→Ready→Claimed`。入会话扣款一次，退出访谈回酒馆，读档保留 `visit_id/actor_id/admission_paid/cursor`。DOS `D/web/src/scenes/tavern.ts:L28–65,L574–622,L651–669,L868–941`，`D/docs/RE_NOTES.md:L355–369`。MD 来客与本地女招待关联使用 `G/data/md_tavern_hosts.json` 与 MD 酒馆坐标 `G/data/md_rooms.json:L259–402`，参数以 JP ROM 的 C 输入回放逐个核定。 |
| 水手的剧情线索和随机闲聊彼此遮盖。 | `G/joao_opening.gd:L959–962,L1189–1196,L1710–1714,L2043–2046` 只覆盖王室邀约和两港特定剧情，未建立公共饮酒后的传闻请求。`G/port_ui/scripts/port_ui.gd:L1698–1717,L1758–1768` 街上人给样板 UI 对白。 | DOS `D/web/src/ui/buildings/tavern.ts:L436–448` 提交酒量与钱，再由 `D/web/src/scenes/tavern.ts:L69–124,L220–256` 选任务线索、本国通知、战争／港口／物价传闻，命中一支。R2 依据 `source_actor`、当前委托与玩家操作调度一组页。约翰多明戈主线保留独立入口，触发后消耗事件旗一次。MD 约翰消息证据 `G/data/joao_story_map.json:L11–12` 与 `W/rom-reference/md_text/translate_zh/joao.txt:L235–247`。 |
| 王宫进门问候、晋见、授爵、外国答复混在右栏；公会一进门滚出全部委托台词。 | `G/joao_opening.gd:L1112–1196,L1233–1369` 将文本、资格、选择和结果压成状态字符串或收据。`L3782–3816,L3856–3901` 在每次求值拼合所有候选 `offer`，柜台只按槽和地点切短语。`G/guild_court_dialogue.gd:L8–43` 现有翻译可复用。 | 建立王宫 `Gate→Attendant→AudienceRequest→AudienceScene→Result`。分别调度本国/外国、共通事件/主角事件、明确任务领取和复命，晋级一次。公会 `Greeting→JobList→SelectedOffer→Accept/Decline→Referral→Active→Delivery→Claim/Expire`，候选留列表，选项只播选中 ID 的邀约。DOS `D/web/src/scenes/palace.ts:L117–140,L189–205`、`D/web/src/scenes/office.ts:L29–46`、`D/web/src/ui/buildings/office.ts:L64–104`。MD 共通 `SNDT` 和日文委托原文见 `W/rom-reference/md_text/extract_scenarios.py:L81–123`、`W/rom-reference/md_text/translate_zh/all_lines_zh.tsv` 中 `scenario=128`。 |

**R2 状态机与去重。** `Entered→Approach→EntryScene→Greeting→CounterIdle→Interaction→Reply→CounterIdle/Exit`。`DoorDenied` 在街道持有一个短任务，结束后交还街道控制。`EntryScene` 命中时按 MD 入口给出的继续/退出结果处理。普通设施走位抵达交谈锚，若回放需要面对柜员按 C，`CounterIdle` 等玩家操作，若该设施原版自动开场则一键进入问候。剧情中的演出、名牌和肖像由当前页授权。读状态不选随机，`TalkToNPC`、`CommitOffer`、`AudienceRequested` 等动作才生成可保存的队列。原版剧本使用 `{campaign,scene,chapter,flag}`，寒暄使用 `{visit_id,actor_id,greeting_id}`，有日限的效果使用 `{day,rule_scope,actor_id?}`，传闻记 `{action_id,rumor_id}` 防一次操作重复扣费。独立任务可主动再听同类消息。保存当前页、已提交命令 ID 和待释放输入 token。`D/web/src/game/scenario_adapter.ts:L8–19,L51–64`、`D/web/src/game/story_runner.ts:L445–512`，`G/joao_opening.gd:L4194–4227,L4722–4728,L4775–4779`。

**验收。** 红鲸亭 0061–0067 的头像、名牌和言语逐次匹配，剧情结束后若原版允许柜台服务，问候只播一次。切页、缩放、菜单开关、交易收据均不改变发言人或 visit 计数。在已付费女招待会话、已听一个传闻、王宫晋见选择、已接公会委托四处分别存读，核对扣款和任务只提交一次。读档醒来无旧输入自动推进。


## 四、从“切片 PPT”到真正的 MD RPG 活体演出引擎（R2 架构设计）

### 参考实现和当前断点

- **DOS 本篇。** `SNR0/SNRn` 分环境，章节内匹配港/设施/事件，语义树执行 `say/face/wait_key/picture/music/next_chapter/return0`。`ScenarioMemoryAdapter` 隔离记录读取、旗标和表示层，`Buildings.enter` 管理设施上下文生命周期。约翰 DOS 开场可先从不同设施得提示，`F0..F11` 管理公爵、酒馆、教堂、造船厂和码头条件。`D/docs/RE_NOTES.md:L548–575`，`D/web/src/game/scenario.ts:L134–171`，`D/web/src/game/scenario_adapter.ts:L8–33,L51–64`，`D/web/src/game/story_schema.ts:L315–355,L387–419`，`D/web/src/game/story_runner.ts:L420–512,L515–572`。
- **参考库外传的 Choreography。** `GaidenStage` 把演员位置、转向和帧相位留在舞台，`DA` 放/撤演员，`DB` 设置路径，`D6 7/8` 合成并行轨道。解析 `URDL`、小写转向与 `W` 等待，逐 95 ms 合成并 Y 排序，`epoch` 阻止作废动作继续改画面。`story_lifter` 提升原指令，`story_runner` 透过宿主播放。**DOS vs MD 差异，以 MD 为准。** 这套移动语义来自参考库的外传分支，Godot 借用分层及并行轨道设计，MD 约翰的时间、步长、触发和舞台按日版回放还原。`D/web/src/game/gaiden_stage.ts:L1–112`，`D/web/src/game/story_lifter.ts:L211–232`，`D/web/src/game/story_runner.ts:L885–891,L910–929`。
- **Godot 根因。** `INTRO` 与地点字符串把开局编成 `summons→inn_intro→street→manor→square`。`next/go_home/accept` 直接换页，`opening_line` 取文本切片。`OpeningView` 每次拆室内和街道节点，再用 `PLATES/room_%02d` 选静态纹理。`Interior.set_room_artwork` 只换贴图，`StoryPlayer` 只供文字，剧情缺存活的演员、路线和输入所有权。旧 `_room_art()` 还把普通里斯本王宫和槽 5 的伦敦分支硬选 `lisbon_trial.png`。`G/joao_opening.gd:L112–116,L796–835,L869–883,L963–971,L1943–1953`，`G/data/joao_story_map.json:L23–27,L53–57`，`G/opening_view.gd:L239–281,L1230–1283,L1353–1393`，`G/interior_ui/scripts/interior_view.gd:L158–188,L204–220`。
- **R1-A/C 接点。** `G/data/actor_sprites.json:L3–41,L168–264,L556–579` 提供四向 16×16、两走帧、静止列与约 14.981 FPS。它现经 `PortUIBridge` 供街景使用。R2 把读图和 `AtlasTexture` 分帧抽成共享资源读取，按清单中的 `sheet`、`dirs`、`walk_cols`、`idle_col`、`fps` 与 `legacy_prefix` 验证，室内同用。`G/data/md_rooms.json:L3–119,L125–258,L259–402,L404–1070` 和 `G/art/rooms/` 供干净背景、坐标原点、走位／交谈路线和 NPC 身份。R1-C 取 VDP 平面 B，逐帧比对去掉演员和 HUD 的像素，入口路径用 SAT 而非屏幕猜测。本次只读复核通过 R1-A 26 角色、104 对方向帧、67 PNG 及清单，R1-C 10 房型和共 12 个产物逐字节一致。`G/port_ui_bridge.gd:L122–194`，`G/port_ui/scripts/port_ui.gd:L1523–1597`，`W/asset-audit/extract_md_actors.py:L68–91,L259–301`，`W/asset-audit/extract_md_rooms.py:L240–265,L315–344,L359–418,L428–515,L631–648`。

### Godot 执行边界

| 组件 | 职责、数据与接线路径 |
|---|---|
| `RPGStage` | 用一个常驻舞台容纳 `TownMap/RoomBackdrop + ActorLayer + 可选 Foreground + Camera2D`，演员有稳定的 `actor_id/sprite_id/cell/facing/phase`。统一脚点、最近邻和脚点 Y 排序，背后柜台/门帘通过前景遮挡。街面从 `G/md_town_map.gd:L3–33` 取 32×32 逻辑格，室内的 `grid_origin_px+16*cell` 在已裁图本地坐标中计算，使用 ROM 对主角的 8 px 纵偏校准。NPC `sprite_top_left_px` / `sprite_id` 是另一条演员锚。回归时对齐 SAT，避开把 RAM 的临时玩家格当作画面正在走的脚点。证据 `W/asset-audit/extract_md_rooms.py:L240–265,L359–405,L450–500`。 |
| `EventRunner` | 接收 `TownStarted/DoorAttempted/RoomEntered/ActorTalked/AudienceRequested/AfterBattle/DayEnded`，按触发、主角、港、时段、旗标选一个 handler。同一舞台把剧情标记、移动指令和演出完成结果留在 `EventState`；`scene_id + node_id + beat_id + visit_id` 为存档坐标。复用 `G/joao_opening.gd:L2057–2106` 的现有业务条件，逐事件迁移 `*_story.gd` 的 `enter()/advance()`。当前页和剧情旗分别存，`StoryPlayer.record` 解析消息，参照 `D/web/src/game/story_runner.ts:L420–512` 与 MD 索引 `W/rom-reference/md_text/extract_scenarios.py:L50–61,L81–123`。 |
| 脚本契约 | `event_id、trigger、when、cast、stage_variant、steps、outcome`。指令为 `Place/Face/WalkPath/WalkParallel/WaitFrames/StageTransition/Say/Choice/Music/Commit/Release`。演出步骤直接消费路线、时长和消息键，事务步骤调用模型命令（例如 `SetFlag`、`JoinOfficer`），资源不得自定义任意脚本写内存。加载时验证坐标、相邻路点、允许踩踏格、演员引用、台词宏、分支出口及 commit 幂等键。图层切换重用 `EntranceToken`。模仿 `D/web/src/game/story_schema.ts:L315–355`、`D/web/src/game/gaiden_stage.ts:L51–111` 的数据/执行分离。 |
| 输入与过渡 | 一个所有者同时持有 `FreeTown/WalkCutscene/Dialogue/Choice/Counter/Transition`。`WalkCutscene` 期间鼠标/触屏点按或任意非系统按键可完成本段自动走位，演员、镜头、朝向落到脚本指定终点。一次边沿只做一个动作，等松开后才可继续确认对白或开账簿。必选分支仍等选择。取消加载用 token 作废旧 tween，先提交可恢复的关键节点再交回街道。`G/opening_view.gd:L239–281,L1286–1314` 可保留布局和淡入出，移除由 render 重建剧情环境的依赖。 |
| 普通设施进入 | `TryEnterDoor→LoadRoomVariant→SpawnAtDoor→WalkPath→FaceHost→Greeting/WaitForTalk→OpenLedger`。柜台问候开在舞台上的羊皮纸短对话，账簿随后展开在右侧，角色继续常驻。`G/interior_ui/scripts/interior_view.gd:L158–220,L376–440,L723–731` 提供羊皮纸及最近邻 2× 肖像组件。`G/character_portraits.gd:L3–5,L119–155` 固定源肖像 40×48。以 NPC ID 驱动每页肖像，台词完毕卸弹框保留柜台/室内控制。主角可以按原路走到室内出口，也可启用快捷退门。 |
| 房型选择 | `RoomRegistry.resolve(port_id, slot, event_phase)`。例银行 `(7,12)→(7,9)`，柜员 `(7,7)↓`。公会原版在 `(7,10)` 把十字键交还，`interaction_walk_path` 为向右三步再向上四步，抵柜台再交谈，便利开关可代跑。第 7 槽和舞台 12 的宅邸内厅两层映射分明。R1-C 的王宫模板取自伦敦舞台 13，用各国演员/旗帜和经确认的本国舞台变体绑定；还需独立验证马尔科门厅、旅馆、占卜馆与清真寺。缺变体显式保留旧画面作临时兼容并标注覆盖，禁止把缺图统一显示成出港所。`G/data/md_rooms.json:L10–124,L125–258,L684–775,L776–886`，`W/asset-audit/extract_md_rooms.py:L72–89,L407–447`，`G/opening_view.gd:L1230–1283`。 |

### 约翰开篇逐镜交付规格

下面 `T(x,y)` 是城镇格，`R(x,y)` 是 R1-C 裁图局部逻辑格，`V(x,y)` 是原始 256×224 画面中 SAT 左上像素。`V` 标的是相应镜头的实测位置，滚动镜头的像素与 RAM 格采样各自使用原坐标系。每段内的镜头拍点来自相同 ROM 校验值，片段内的台词区间以 `joao`（scenario 0）索引。外场脚本位移逐段跟随镜头，还乡路段由玩家走，表中给的是实测可行路径。MD 画面和消息均显示露琪亚在红鲸亭，宅邸红毯厅由莱昂接见，洛克随后受命。`W/rom-reference/md_text/translate_zh/joao.txt:L27–73`，`G/data/md_rooms.json:L23–82,L272–354`。

| 镜头和控制归属 | 舞台、初始位、走位或触发 | 对白 ID／证据 |
|---|---|---|
| 1　宅邸外，建立两人调度。`WalkCutscene` | 新游戏命名结束后街景开到宅邸附近。回放 `f2587` 相机格 `T(16,1)`，约翰逻辑 `T(23,8)`，精灵 `V(104,88)`，洛克精灵 `V(152,184)`。`f2610` 洛克左移至 `V(140,184)`；`f2658` 相机格 `T(14,1)`、洛克 `V(136,184)`；`f2760` 相机回 `T(16,1)`、洛克 `V(175,184)`；`f2991` `V(152,184)`。约翰按这条拍点避开，持同一城图镜头，停顿及转向逐拍播放。 | `G/data/joao_story_map.json:L23,L54` 把现有 `summons` 标为工程替补。MD 外场口白的数字 ID 尚缺，先给事件稳定的外场消息键并抓 `f2587–3546` 对白帧和查调用点，勿用母亲段 `0000–0021` 或把补稿标成 ROM 消息。`W/rom-reference/story_driver.py:L101–154`，`W/asset-audit/extract_md_actors.py:L73–76`。 |
| 2　街道避开洛克，朝红鲸亭门。`WalkCutscene` | 约翰逻辑拍点 `T(23,8)→(21,8)→(23,8)→(22,12)→(23,14)→(23,18)→(23,19)→(23,20)→T(27,18)`。末段靠近槽 1 外门，演出脚本以 `T(27,19)` 向上过门，保持相机跟随与港口时刻。末姿朝上，`f3609` 门槛快照可作首个图像断言。 | 过街段按外场消息键使用实测暂停。场景触发进红鲸亭为 `ROM $0DD58F`。`W/rom-reference/story_pages/p004_f03609.png`，`W/rom-reference/md_text/extract_scenarios.py:L50–61,L90–103`。当前入口 `G/joao_opening.gd:L796–801,L1943–1948` 跳过这段街景。 |
| 3　红鲸亭见卡洛塔与露琪亚。`WalkCutscene→Dialogue` | 舞台 1、地图 `$143266`。约翰门 `R(5,12)↑` 依次至 `R(5,11..6)`，卡洛塔 `R(5,4)↓`、露琪亚 `R(3,4)↓`、酒保 `R(4,3)↓`、酒客 `R(12,4)↓`。在卡洛塔面前停，再走 `R(4,6)←→R(3,6)` 并面朝上，切到露琪亚的对白。退出回 `T(27,19)`，结算一次酒馆 visit。`f3806–4058` 的 SAT 确认两段。 | `0061–0067`，逐条用 `$0DD5A6–$0DD5F1` 对应的窗口/肖像/消息次序。`0060` 是抢先重访的替代口白，`0068` 属于后续母亲约见。`W/rom-reference/md_text/translate_zh/joao.txt:L65–73`，`G/data/joao_story_map.json:L23–26,L42`，`G/data/md_rooms.json:L259–402`。 |
| 4　出红鲸亭，玩家回宅邸。`FreeTown` | 原版房外 `T(27,19)` 交还控制。可实走 `(27,19)→(26,19)→(25,19)→(25,18)→(25,17)→(25,16)→(25,15)→(25,14)→(25,13)`，↑ 推 `(25,12)`。沿路可进其他原版提示场合；示例走主路径。 | `0066–0067` 已在前镜发言，街道只留场上提示。可选绕路证据 `0094` 王宫卫兵、`0096–0101` 教堂、`0132–0134` 造船厂。`W/rom-reference/md_text/translate_zh/joao.txt:L71–73,L99–106,L137–139`，`W/asset-audit/extract_md_rooms.py:L173–200`。`G/joao_opening.gd:L964–970` 当前只给回家动作。 |
| 5　门厅，马尔科迎接。`WalkCutscene→Dialogue→Transition` | 房门槽 7，门厅窗格独立。MD 回放约翰 RAM `(8,9)↑→(8,3)↑`，马尔科室内锚 `(8,2)↓`，对话完切舞台 12。门厅使用自己的取证几何，保持本次宅邸 token。 | `0022–0024`。`W/rom-reference/md_text/translate_zh/joao.txt:L27–29`，`ROM $0DD2E8`，`W/asset-audit/extract_md_rooms.py:L428–437`。现版 `G/data/joao_story_map.json:L26` 截掉整个门厅段。 |
| 6　红毯厅，莱昂布置任务，洛克接命。`WalkCutscene→Dialogue` | 舞台 12、地图 `$1435C0`，裁图 `[56,0,216,224]`。约翰 `R(5,13)↑→(5,12)→(5,11)→(5,10)→(5,9)→(5,8)`，公爵 `R(5,3)↓`。接令段洛克登场至 `R(5,4)↑`，并用 `Leave/Face` 处理退场时的朝向。室内局部格与 `RAM (8,13)` 的加载位置分开。 | `0025–0053` 公爵谈话，`0054–0057` 洛克应命/公爵嘱托。`W/rom-reference/md_text/translate_zh/joao.txt:L30–62`，`G/data/md_rooms.json:L10–124`，`W/asset-audit/extract_md_rooms.py:L428–449`。现版仅合出 `0045–0057`。 |
| 7　退门，恢复自由探索。`Transition→FreeTown` | 退内厅经槽 7 门厅。在 `RPGStage` 结算宅邸 visit 并恢复 `T(25,13)`；先提交出航训令、洛克同行和宅邸后续门禁状态，再开放玩家控制。以经回放的造船厂、教堂、酒馆和码头路径继续，首航资格留给出港所。 | `0058–0059` 洛克与约翰退场后的下一步安排，须保留各自发言。`W/rom-reference/md_text/translate_zh/joao.txt:L63–64,L140–149`，`G/joao_opening.gd:L1946–1953,L1954–1975`。本次长回放结算后街格 `(25,13)`，样本 09:00→10:30。不同种子可以得到其它合法的进门成本。 |

**先交一条可玩竖切。** 用“约翰开篇 → 里斯本银行/道具店 → 返回同门 → 旅馆跨日 → 再去下一个设施”验证持久舞台、正确头像和时间。录成普通速、快进、室内读档三条回放，比较同一 RNG 种子的命令记录、事件节点、街格、钟点、旗标与现金。把未定位的外场消息 ID、马尔科门厅净图与洛克入场动画上游拍点列为竖切取证，并用已有对照画面持续校准。


## 五、全系统还原度总体检表

分级指重构优先级。已有 ROM 数据和确定通过的调用路径继续作为回归。`P0` 解决入口语义、体验和存档一致性，`P1` 做系统范围的原版行为校准，`P2` 接增强内容及工具。DOS 子系统主要用来定位应检验的输入/输出，数值与规约按 MD 事实落定。

| 优先级／子系统 | DOS／MD 对照锚 | Godot 现状与根因 | 实施切口和完成条件 |
|---|---|---|---|
| **P0 港口、门与街道 NPC** | `D/docs/RE_NOTES.md:L318–332`，`D/web/src/scenes/port.ts:L918–976,L979–1042,L1138–1247`。MD 门表、守卫与可达格，`W/uw2-translation-qa/probe_seville_walk.py:L63–134`。 | 853 条坐标正确，`G/port_ui_bridge.gd:L94–105,L247–254` 裁掉槽；`G/port_ui/scripts/port_ui.gd:L433–472,L496–523,L1550–1573` 的随机 NPC 行走只查地形，NPC 遮路、时段、敌国守卫和门门禁由各 UI 自管。 | 共享 `PortRegistry/TownWalker/DoorGate`。加动态占位、昼夜和敌对卫兵条件。两港及剧情四宅邸覆盖方向、闭市、归返、手机与键盘一致。 |
| **P0 室内、酒馆、旅馆、宗教、柜台对白** | `D/docs/RE_NOTES.md:L353–369,L409–425`，`D/web/src/scenes/buildings.ts:L453–480`。MD `W/uw2-translation-qa/seville_door_rules.py:L64–78`、`G/data/md_rooms.json:L10–1083`。 | `G/opening_view.gd:L1002–1037,L1336–1363` 用静态空间和首个说话人吃掉主线分段，`G/joao_opening.gd:L334–382,L959–962,L1684–1714` 按键和事件在同一串中复用。 | `RPGStage/FacilityVisit/DialogueState`。银行与道具店先能正常进出与交谈，再接旅馆/占卜/酒馆、公会及王宫；每一人的对话可按 ID 重放。 |
| **P0 六线剧情演出与旗标** | `D/docs/RE_NOTES.md:L548–575`，`D/web/src/game/story_runner.ts:L420–512,L553–572`、`D/web/src/game/gaiden_stage.ts:L35–111`。MD 7 组 4,451 条，`W/rom-reference/README.md:L3–14`。 | 开场与后续按 `scene/page` 拼静态图，约翰 `G/joao_pursuit.gd:L128–200`、`G/joao_crown_story.gd:L31–70`、`G/joao_massawa.gd:L348–419`、`G/joao_nagasaki.gd:L80–127`、`G/joao_finale.gd:L288–342,L405–447` 各自持有分派；其他线各自手写 `enter/text/advance`。 | 既有旗标适配到 typed hook，先交第四章竖切，再搬恩里科、王宫和塞维利亚。后续接 `G/ali_story.gd:L37–112`、`G/catalina_story.gd:L62–173`、`G/otto_story.gd:L34–105`、`G/pietro_story.gd:L45–101`、`G/ernst_story.gd:L41–103`，原分支和译文都做逐命令回归。 |
| **P0 时钟、银行与日/月结** | `D/docs/RE_NOTES.md:L275–305`，`D/web/src/game/clock.ts:L178–249`，`D/web/src/game/monthly.ts:L41–57,L85–108`。MD `ROM $02A162–$02A172,$028450,$030554,$02EABE–$02EB62`。 | `G/joao_opening.gd:L1875–1891,L1986–2024,L2241–2301,L2713–2751` 分散写时刻，多日批处理时调用顺序漂移。`G/port_ui_bridge.gd:L37–88` 把视觉钟当夜市提示。 | `WorldClock` 和 visit 一次结算。验证住宿、自然跨午夜、还贷、季节许可证及船厂进度，海步中断只推进已接受的量。 |
| **P1 航海、靠泊、气候、舰队遭遇** | `D/docs/RE_NOTES.md:L309–314,L446–489`，`D/web/src/domain/fleet.ts:L17–54`、`D/web/src/scenes/sea.ts:L2028–2180,L2428–2469`、`D/web/src/game/fleetai.ts:L817–901`。MD 首航到塞维利亚 `W/uw2-translation-qa/ration_rom_probe.py:L74–96`（口粮与靠泊时刻），`W/uw2-translation-qa/arrival_watch.gd` 若将来补建可用同一 fixture。 | `G/lisbon_sea.gd:L365–409,L448–495` 是连续距离、直线点航与定时信号；`G/joao_opening.gd:L79–81,L2704–2776` 以首航常数与距离标尺拟合时钟。`G/sea_fleet_encounters.gd:L47–89,L234–283`、`G/fleet_route.gd:L24–105,L347–390` 已有本地/远程调度。 | 航向和插值留显示层。海步、近岸 2×2、水手驾驶比例、口粮与实际遇敌按 MD 判定，自动航线走同一地形接口。复跑首航和回港、换季、缺粮、风暴、受阻及追船。保留现有不引入洋流的项目范围。 |
| **P1 交易、行情、商业投资、公会** | `D/docs/RE_NOTES.md:L336–349,L416`，`D/web/src/domain/economy.ts:L55–108`、`D/web/src/scenes/market.ts:L66–124`，`W/uw2-translation-qa/market_transaction_audit.gd`、`W/uw2-translation-qa/market_slot_replay.gd`。 | `G/market_rates.gd:L27–81` 和 `G/economy.gd:L121–195` 已有分类价、税、投资及月回归，`G/joao_opening.gd:L2153–2171,L2424–2495,L3782–3914` 由设施模型管成交与委托。图鉴的 `G/port_market.gd:L174–211` 另外走按周清量与付费等待，扩展接错入口会分裂经济。 | 把报价、占位、付款、库存、行情、日志按一个事务提交，按明确的 MD 域服务供账簿复用。图鉴的规则仍有独立入口。先验收槽满、满钱、退款、税证到期和跨月运输。 |
| **P1 造船、改装、维修、船坞与补给** | `D/docs/RE_NOTES.md:L376–405`，`D/web/src/ui/buildings/shipyard.ts:L25–85,L970–1012`、`D/web/src/domain/fleet.ts:L17–41`。MD 25 艘模型售价与溢价探针 `W/uw2-translation-qa/ship_resale_cap.py:L10–35,L38–54,L68–94`。 | `G/shipyard.gd:L48–109,L133–172,L268–314` 可报价/订造，`G/fleet_shipyard.gd:L30–74` 校验改舱，`G/joao_opening.gd:L2356–2396,L3203–3288,L3495–3535` 同时操作货舱、旗舰、伴舰、配件和工期。当前多分支直接按数组索引办理，错接即可能卖错名单中的舰。 | 抽 `ShipRegistry/ShipInstanceId` 与 `FleetTransfer` 命令，主队船坞定义位置和归属。继续供给逐船与货舱上限，验收换旗舰、满编、残舰维修、带货出售、建造完成、放弃时余额和归属一致。 |
| **P1 海战及战利分配** | `D/docs/RE_NOTES.md:L504–534`，`D/web/src/scenes/battle.ts:L1424–1452,L1510–1558,L1967–2020,L2451–2512`。MD 工程回放 `W/uw2-translation-qa/battle_damage_replay.gd`、`W/uw2-translation-qa/prize_identity_replay.gd`，终章案例 `G/原版内容待补清单.md:L7,L51–54`。 | `G/naval_battle.gd:L8–24,L203–319,L464–532` 已支持六方向、舰队和收俘，炮伤用固定 `min(guns,crew)*power/56`、接舷简洁减员，不能直接代表全套 MD 回合。`G/joao_opening.gd:L1854–1874` 与 `G/joao_finale.gd:L386–414,L447–522` 独立走终章结果，存在条件直接发奖励的路径。 | 统一战斗会话与结算结果，逐项核对风向、移动成本、炮击姿态、接舷、逃走；按剧本交给战利舰选择/命名的明确结果事件，检查战损、角色和奖励只应用一次。 |
| **P1 单挑** | `D/docs/RE_NOTES.md:L536–546`，`D/web/src/scenes/duel.ts:L390–442,L616–692`，MD 原文和对照 `W/rom-reference/md_text/translate_zh/joao.txt:L1052–1058`。 | `G/joao_yard_duel.gd:L9–40,L118–146,L216–245` 已有牌、装备、体力与恢复；`G/joao_duel_view.gd:L28–78` 负责渲染。`G/opening_view.gd:L768–799` 仍一场一套 action 字符串接回合，海战与剧情单挑入口各自提交。 | 单一 `DuelSession` 用 `continuation_id` 回传剧情或战斗；动作、揭牌、胜负、逃脱和双方体力进入有种子回放。以 JP MD 攻防样本校对，DOS 只提供覆盖清单。 |
| **P1 发现物、村落、上陆与制图** | `D/docs/RE_NOTES.md:L471–503`、`D/web/src/scenes/land.ts:L133–148,L235–304,L499–547`。MD 名表 `W/rom-reference/map_discoveries.py:L3–11,L29–37,L48–69`，航路 `W/uw2-translation-qa/adventure_route_paths.py:L15–79,L94–138`。 | `G/adventure_fame.gd:L125–173` 有探索/报告，`G/shore_exploration.gd:L93–151` 有上岸和取水，`G/cartography.gd:L57–85` 有制图。`G/joao_opening.gd:L1372–1462,L1558–1604` 用特定任务坐标例外和船位条件混合判。 | 保留原版发现记录、报告契约和概率。地形/可上陆/脚本目标分别查询，`DiscoveriesRegistered` 与 `DiscoveryReported` 一次提交。验证新旧随机藏宝布局、测绘距离和重复报告。 |
| **P1 外交、爵位和国家 AI** | `D/docs/RE_NOTES.md:L295–300,L421–425`、`D/web/src/scenes/palace.ts:L127–140,L189–205`。MD 已有王室/公会剧本及 `W/uw2-translation-qa/court_shared_test.gd`。 | `G/court.gd:L17–97` 和 `G/diplomacy.gd:L40–116` 已支持爵位、援助、证书与国籍；`G/joao_opening.gd:L1189–1196,L1286–1324,L2214–2230,L2248–2269` 用日期挑委托、门间监听，月结和判罚/剧情争用同一服务。 | 保持现有 MD 目标选取样本，明确 `CourtInvitation/AudienceAccepted/CommissionCompleted/CountryMonthClosed`。对照本国晋见、外国使节、敌对卫兵、论功与王宫退出后每一步可存状态。 |
| **P0 存档与恢复** | `D/docs/RE_NOTES.md:L59–96,L269–271`，`D/web/src/game/state.ts:L16–89`、`D/web/src/save/savefile.ts:L79–114`、`D/web/src/save/store.ts:L420–474`。MD 保存前把日期/时刻快照写入 `$FF0013..16`，`ROM $03BB70–$03BBA0`，房内投影 `$02E750–$02E7D6`，`W/rom-reference/story_pages/p005_f05058.png` 是原版街道存档菜单。 | `G/opening_slots.gd:L3–40,L42–74` 双银行和序号检查已可用。`G/joao_opening.gd:L4181–4227,L4722–4746` 存分散页号和会话，却没有 visit、门 token、`daily_visits` 与统一事件游标。`G/opening_view.gd:L2336–2415` 跨视图补格坐标，室内精确恢复依赖字符串。 | 保留双银行、坏档回退与出航前快照。新增带版本的可恢复命令边界、阶段姿态、随机流和 `visit.pending_cost`，旧档迁移见第六章。断写、重复读入、即时存读和跨月恢复的模型快照逐字段相等。 |
| **P2 扩展包、额外设施和运营模式** | `D/web/src/model/campaign.ts:L9–49,L217–292`、`D/web/src/model/schema_views.ts:L855–879,L884–916`。扩展清点 `W/uw2-translation-qa/count_ports_and_crew.py:L17–22,L79–98`、`W/uw2-translation-qa/audit_crew_and_ships.py:L12–30`。 | `G/md_harbors.gd:L14–48`、`G/shipyard.gd:L48–67`、`G/recruit_roster.gd:L16–51` 用工程数据表，港口槽、船型、人员与各自上限散落在宿主。试用代码若改原版数组将破坏索引和存档。 | 扩展只经注册表、同版本事件契约和可持久分区。双轨 fixture 证明装载扩展与原版存档共存。 |

**执行顺序。** R2.1 先收敛门、visit、时钟和旧档入口，塞维利亚与里斯本双港边界验收。R2.2 装舞台和对白状态，闭环约翰开篇及三个柜台。R2.3 沿旧剧情逐个替换事件，不同时动数值系统。P1 按海航、经济、船厂、战斗、发现、外交分别接时钟/事务，P2 在原版回归后打开内容包。常规验收复用 `W/run_regression.ps1:L22–55` 中港口触控、六线存档、海战、交易及剧情覆盖，另补本文指定的原版规则重放。此处只列未来验收。

## 六、便利性功能（QoL）与可扩展内容架构（MOD／扩展钩子）

### 保留原版规则，便利按钮走相同命令

原版档默认保留营业、夜柜、NPC/卫兵阻塞、剧情门禁、船舱/价格、天气/口粮、日月结、收俘与身份归属。车道、柜员、玩家和演出只读同一世界状态。外传式便利功能取一项可选能力开关，按 UI 输入、移动强度、保存策略分别配置。ROM 日期、时段和任务不因界面更换而变化。`D/docs/RE_NOTES.md:L318–332,L398–425,L471–489`、`W/uw2-translation-qa/seville_door_rules.py:L23–62`，当前缺口见 `G/port_ui/scripts/port_ui.gd:L433–472,L1909–2007` 与 `G/joao_opening.gd:L2015–2024`。

| 功能 | 默认／可选的具体行为 | 当前入口、原版对照及接法 |
|---|---|---|
| 全屏拖拽与十字键 | 支持世界可交互区域任意起点拖拽，HUD/羊皮纸优先。设置只影响十字键显示。方向吸附到四格步，取消、失焦、切场景释放输入，推门条件保持一致。 | `G/port_ui/scripts/port_ui.gd:L526–550,L1269–1421`、`G/opening_view.gd:L2440–2454` 已有触摸互斥及偏好，拖拽分支绕过 `try_enter_ahead`。复用同一个 `TownWalkIntent`。`D/web/src/scenes/port.ts:L1327–1359,L1409–1429`、`W/uw2-translation-qa/probe_seville_walk.py:L87–111`。 |
| 速行导览 | 列真实设施及闭市/锁原因。默认点名沿街走到门前再推进，另可开启同港直达，直达前在当时地图上验证可达和卫兵，根据 `DoorGate` 返回同一结果。可选等待列出目标日期、时间及跨日影响。 | `G/port_ui/scripts/port_ui.gd:L1922–1978` 直改坐标及 `open_night`。`D/web/src/scenes/portmove.ts:L41–76,L107–149` 验 BFS 后走原门程序。实现 `NavigateToDoor` 与 `WaitUntil`，跨系统依第一、二章。 |
| 一键满仓 | 玩家选船、货品/补给与分配顺序，拿同一报价计算可装量、价格、现金和每船货位。一键提交一次，可取消时不扣账；缓存报价过期重新报，原价限制、免费水和堆叠规则一致。 | `G/port_ui/scripts/port_ui.gd:L2110–2150` 是演示固定粮/水价，实玩 `G/provision_counter.gd` 接 `G/joao_opening.gd:L2363–2396,L2424–2437` 及 `G/market_rates.gd:L27–39`。参考 `D/web/src/domain/economy.ts:L123–135` 与 `D/web/src/domain/fleet.ts:L17–35`。将批量动作委托给同一供应计划和航运单位换算。 |
| 进屋走位快进 | 默认保留短自动步行和转向。按任意非系统键或在舞台点按完成当前运动段，或者设置恒常快进；下一次释放后才能推进说话。剧情分叉用明确选择。 | `G/interior_ui/scripts/interior_view.gd:L170–199` 目前处理剧情继续键，`G/opening_view.gd:L1236–1244` 挂静态图。MD SAT 走位 `W/asset-audit/extract_md_rooms.py:L359–405`，参考 `D/web/src/game/gaiden_stage.ts:L77–111`。通过 `RPGStage.complete_motion` 收束所有视觉轨，事务仍按次数提交。 |
| 随时存档 | 在街道、柜台、普通对白、安全海步即时保存。镜头过渡中可请求存档并在最近可恢复边界兑现，恢复相同选择与时刻。海战中保存到完整回合或结算边界，串联单挑由同一会话负责。 | 原版菜单 `W/rom-reference/story_pages/p005_f05058.png`，参考 `D/web/src/game/state.ts:L48–69`、`D/web/src/game/combat_lifecycle.ts:L3–20`。`G/opening_view.gd:L2336–2415,L2470–2486` 当前后台事件与轮询可落多种中间态，`G/opening_slots.gd:L42–74` 保留可靠写入，增加逻辑快照请求与已提交动作检验。 |

### 模块契约与写入边界

以 `CampaignProfile` 装载基础包、可选数据包和能力清单，明确 `schema_version、pack_id、version、bases、dependencies、asset_hash`。基础 ID 使用 `md:port:*`、`md:ship:*`、`md:officer:*`，存档保留 ROM 原数字的迁移表。新增 ID 使用包命名空间，注册表输出有序视图给旧 UI，下游存引用 ID，避免数组重排。参考库能切换资产覆盖、初始化状态与缓存，并分开保存外传尾区。Godot 采用同样的战役切换边界和强类型引用，按自身序列化实现。`D/web/src/model/campaign.ts:L9–49,L217–292`，`D/web/src/game/state.ts:L39–89`，`D/web/src/save/store.ts:L420–474`。

| 模块 | 输入/输出、所有权和首个应用 |
|---|---|
| `PortRegistry` | 读 `PortDef{id, rom_id?, harbor, berth, town_map, door_refs, market_id, port_role, nation}`。`get_port/idAtBerth/queryDoor/getRoomVariant` 由核心统一查询。导入 `G/md_harbors.gd:L14–48`、`G/joao_opening.gd:L701–731`、`G/lisbon_sea.gd:L421–438` 当前静态 ID、`data/md_harbors.json` 和交易资产。内容包用 `append_port` 或明确的 `market_overlay`。先验证六处市场扩展。范围中福州、博多、荠浦、宿务、蒂多雷可独立登记，班达复用既有港位并覆盖市场。区分 130→145 地点记录与新增贸易港。`W/扩展-意志之路/范围与待办.md:L19–31,L62–70`，`W/uw2-translation-qa/count_ports_and_crew.py:L39–60,L79–88`。 |
| `ShipRegistry` | 型号、实例与编制分开。型号记录 `dimensions, hold, crew, guns, min_commerce/industry, materials, assets`，耐久、货舱、炮与归属留实例。对 `G/shipyard.gd:L48–109,L133–172`、`G/fleet_shipyard.gd:L30–74`、`G/joao_opening.gd:L3352–3418` 的现有数据加稳定句柄，船厂报价与建造读同一模型。14 个追加型号按包登记，原版 25 个型号 ID 继续可解。`W/uw2-translation-qa/audit_crew_and_ships.py:L12–30`，`W/扩展-意志之路/范围与待办.md:L23–30,L66–70`。 |
| `OfficerRegistry` | `OfficerDef{id, native_id?, name, stats, portrait_id, initial_port, recruit_policy}` 与可雇用判定、当前雇佣关系、舰队指派分开。静态绑定六主角和剧情保留人物，招聘、临时缺位、剧情入队和主副队任命使用同一所有权服务。导入 `G/recruit_roster.gd:L16–51,L112–126,L170–208`、`G/joao_opening.gd:L2628–2669` 与具名/随机数据。扩展 45 条具名记录按出现条件和可雇性验证，维持 120→165 的名录口径。`D/web/src/model/story_crew.ts:L48–79`，`W/uw2-translation-qa/count_ports_and_crew.py:L64–98`，`W/扩展-意志之路/范围与待办.md:L19–30`。 |
| `EventHookBus` | 支持两路。`query(snapshot)→GateDecision/Modifier` 无写入与随机推进；`command(subject_id, nonce)→effects` 经过授权和验证再由核心单次提交。提交后发布 `DoorEntered/FacilityVisitFinished/TownTalked/ShipTransferred/DayEnded/MonthClosed/SeaPassageChanged`。监听键用 `{pack, handler, event_id}` 去重。基础规则先跑，附加监听按依赖/优先级/ID 排序。先从 `G/joao_opening.gd:L2057–2106,L2241–2279` 拆已知触发，舞台等 I/O 不参与领域提交。固化观察者只读，规则修饰符有显式能力，确保扩展订阅不会再入时钟/重复支付。参考 `D/web/src/game/scenario_adapter.ts:L8–33,L51–64`、`D/web/src/game/story_runner.ts:L420–512`。 |
| `SeaTileOverlay` | 从 `TerrainQuery.getTile/isWaterFootprint/shoreTile/region` 返回有效记录。以 ROM 2160×1080 基础图和 24 格/区块缓存为准，覆盖层记录 `cell, collision_kind, render_tile, shore_semantics, passage_id` 与 `revision`。覆盖应用用同一事务刷新显示区块、2×2 通行、岸边可登陆、手动/自动航线、NPC/分舰队寻路和港口坐标索引。切换时重验船位置，正在占用受影响航道的舰队在安全节点重算航线。`G/lisbon_terrain.gd:L3–19,L27–62` 目前直接读像素通道，`G/lisbon_sea.gd:L421–495`、`G/fleet_route.gd:L24–105,L347–390` 分头访问。以共享查询取代绕过覆盖的直读。`D/web/src/game/sea_physics.ts:L148–247,L300–315`。 |

**两条运河。** 为苏伊士与巴拿马各定义 `passage_id`、研究/筹资/建设/通航事件、覆盖块及通航资格。开通操作以 `OpenPassage` 一个事务提交，随后发送 `SeaPassageChanged{affected_chunks,new_revision}`，地图、小地图、所有航线和勘探同刻读取。两条状态互不牵连，若关卡把船留在旧坐标，能先保留合法旧水格、否则送最近已证实安全水格。港 ID/普通海图索引/大厅地名分别验证。现有改版 ROM 地点表、`SNDT 0092` 和本篇 ROM 是不同版本，依据已有调研留下地形与事件接口，实际双向、工程款和船型条件保留待确定。`W/扩展-意志之路/运河事件调研.md:L9–38`，`W/扩展-意志之路/范围与待办.md:L25–33,L81–91`，`G/lisbon_terrain.gd:L27–62`。

**分舰队。** 以 `FleetId` 为运行和所有权单位，船、提督、可用水手、库存、运营金、出入港、回程/待修和期间账单各自归属。主舰队手动命令和分舰队任务共享路线、市场报价、舱容、日历与薪资规则，通过 `TransferVessel/AssignOfficer/QuoteOrder/CommitOrder/RecallFleet/ClaimDividend` 安全写入。同一艘船/航海士最多一份归属，剧情钩子默认订阅主队；扩展自己挂 `DayEnded/MonthClosed`，汇总市场额度，区分分舰队收益与主线触发。市场同时写库存与价格，失败无部分成交。`W/扩展-意志之路/分舰队运营方案.md:L91–123,L129–149`，`G/joao_opening.gd:L2241–2279,L2427–2437,L3203–3288`，`G/sea_fleet_encounters.gd:L47–89,L234–283`，`D/web/src/domain/fleet.ts:L17–54`。

### 存档迁移和接入判据

- **快照结构。** `save_version/campaign_id/base_crc/pack_versions/world_clock/active_location/visits/event_state/rng_streams/modules`。存 `door_id`、室内舞台/演员脚格、`EntranceToken`、当前页/命令游标、待处理门时钟、船和航海士归属、地形事件修订。双银行协议沿用，按增加的模块实测 `MAX_SAVE_BYTES`。动作已提交、场景临时表现、外部文件 ID 采用可验证的引用，加载到临时状态通过验证后才交换运行快照。`G/opening_slots.gd:L3–31,L42–74`，`G/joao_opening.gd:L4181–4244,L4722–4746`，`D/web/src/game/state.ts:L48–89`。
- **旧档升级。** 旧 `seville_tick` 与 `bank_elapsed_days` 映射至 `WorldClock`，旧 `location=inn` 仅在约翰本港旧格式映射槽 1，外港 `*_room` 和 slot 则按原数认门。若旧档在室内，建 `legacy_visit` 以保持当下时刻和房间，首退只应用原格式已有结算状态，下一次重新进门使用 R2 规则。保存的分支页通过 `data/joao_story_map.json` 和各线迁移映射重建 event cursor。恢复已付款状态，防止改档后重复扣款、送船或升爵。`G/joao_opening.gd:L4194–4227,L4734–4747,L4775–4779`，`G/opening_view.gd:L2378–2415`。
- **内容包隔离。** 模块私有数据和未知字段以原格式保留，缺少必需包时明确显示档槽需要的包和版本，拒绝载入依赖失配的引用。原版档始终由原版 profile 运行。扩展包只提交清单、数据、资产、规则监听和存档分区即可接入，原版的 `joao_opening.gd`、时钟、门函数无需新增包名分支。测试原版关扩展的同种子输入快照完全相等，在扩展档启开两运河、运行两舰队并停靠同一港后验证额度、所有权、路线修订和冷读。`D/web/src/model/campaign.ts:L225–292`，`D/web/src/save/store.ts:L420–474`，`G/md_harbors.gd:L28–48`。

最高优先级的五项验收依次覆盖：统一门格与槽 4/11 可达性；闭市/剧情/守卫从所有入口共同拦截并准确退格；MD 30/60/90 分钟访问结算及 02:00 两刻夜柜；独立 NPC 对白与交易通知的状态恢复；约翰开篇可在原版街景、红鲸亭、门厅和红毯厅连贯走完。
