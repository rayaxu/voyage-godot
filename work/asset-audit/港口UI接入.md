# 港口 UI 接入（第一段：导入与验证）

来源：`H:/AI/port_ui_godot`（Gemini/antigravity 交付的俯瞰城内可走动港口 UI），展示稿 `H:/AI/port_ui_preview/index.html`。
本文件记录**已经做进仓库的部分**与**还没做的接线**。

## 一、已导入

| 项 | 内容 |
|---|---|
| 落点 | `voyage-catalog/port_ui/`（`scripts/` `assets/` `shaders/` `scenes/`，67 个文件） |
| 导入脚本 | `work/asset-audit/import_port_ui.py`，可重复执行 |
| 路径改写 | 源码把自己当资源根，用了 `res://scripts/`、`res://assets/`、`res://shaders/`；导入时统一改成 `res://port_ui/...`（4 个文件） |
| 资源导入 | 60 张 UI 贴图全部生成 `.import` |
| 入口场景 | `res://port_ui/scenes/port_ui.tscn`（一个 Control + `port_ui.gd`，树全在代码里搭） |
| 对外接口 | `bind_live_state(dict)`、`cycle_time_phase()`、`open_facility(id)`、`open_quick_directory()`、`open_sail_confirm()`、`close_drawer()`；信号 `depart_requested` / `facility_opened` / `state_changed` |

## 二、导入时修的两个问题

1. **编译不过**：`port_ui.gd:1379` 的 `var warn := state["food"] < 30 or state["water"] < 30` 在 Godot 4.5.2 下无法从 Variant 推断类型 → 改成显式 `var warn: bool = int(...)`。改的是我们仓库里的副本，源工程没动。
2. **底部步行条文字溢出**：`_build_pc_walk_bar()` 的 `custom_minimum_size.x` 只有 280，960×540 下「WASD / 点击地面行走 · 靠近门按 [E] 进入」和右侧「[PC 16:9 键盘]」会跑出面板，看着像面板外多了一段红字 → 改到 392，重渲染后文字、红字都回到框内。

## 三、验证

- `work/asset-audit/port_ui_qa.gd`，28 项断言：地图 40×24、可走网格、10 处设施（王宫/教会/行会/旅馆/道具店/交易所/银行/酒馆/造船厂/码头）、3 个 NPC、右下 5 钮（4 羊皮纸 + 1 朱红出航）、昼夜三态到 02:00 秘宝夜、夜间闭市标记、设施抽屉与 `facility_opened` 信号、速行导览、`bind_live_state` 驱动金币/水手/港名、出航确认。
- 取证图：`work/asset-audit/shots/port_ui_day.png`、`port_ui_night.png`（960×540，`port_ui_shot.gd` 渲染）。
- 已在 `work/run_regression.ps1` 里挂进全套回归。

## 三之二、A 方案第一步：地图换成 MD 原版（2026-12-09）

`port_ui.gd` 新增 MD 城图模式，进港时优先用原版数据：

| 项 | 实现 |
|---|---|
| 地图贴图 | `_load_md_town()` 读 `art/towns/<port>.png`（256×256 图集）+ `data/<port>_tiles.json`（32 行 hex），拼成 512×512，再 ×2 最近邻放大成 1024×1024，保持 UI 的 32px 格子 |
| 可走网格 | `data/<port>_streets.json`（`#` 挡 / `.` 通）转成 `1/0` 行，补到 32 行 |
| 出生点 | 法雷尔宅邸门前 `(25, 13)`，与 `lisbon_street.gd` 的 `MANOR` 同一格 |
| 昼夜 | 不再换三张重绘贴图，改成给原版图加色调：白昼原色 / 黄昏偏暖 / 02:00 偏冷蓝 |
| 小地图 | 同样用原版城图，`EXPAND_IGNORE_SIZE + STRETCH_SCALE` 铺满 84×52，定位点按网格比例换算（兼容 32×32 与 40×24） |

回归：`port_ui_qa.gd` 新增 8 项断言——MD 模式生效、32×32 网格、原版贴图非空、可走行补齐 32、出生格 `(25,13)` 可走、王宫门格 `(16,5)` 可走、地图角落不可走；原有 28 项继续通过。

**下一步（未做）**：建筑名牌与门点仍用导入版的 40×24 坐标，压在 32×32 原版图上会错位，要改成按 `lisbon_street.ENTRANCES` 定位。

## 三之三、A 方案第二步：名牌与门点对齐原版（2026-12-09）

`_realign_buildings_to_md()` 在 MD 模式生效时重建设施表：

- 十个设施直接用 `lisbon_street.ENTRANCES` 的原版门格：王宫 `(16,5)`、宅邸 `(25,13)`、造船厂 `(27,25)`、教会 `(3,22)`、码头 `(19,25)`、旅馆 `(27,19)`、道具店 `(5,10)`、交易所 `(11,22)`、行会 `(11,10)`、银行 `(22,19)`。
- 名牌沿用导入版的文案与图标，但 id 换回游戏的设施 id（`itemshop`→`shop`、`shipyard`→`yard`）；**删掉导入版自造的 `tavern`**（原版城内没有独立的酒馆门），换成 `home` 宅邸，抽屉里补了「休息到明早／向父亲问安」两行。
- 建筑轮廓按门格反推：`tx = 门x-2, ty = 门y-3, 5×3` 格，超出边界夹住。
- `_populate_facility_body()` 收 `shop`/`yard` 两个别名，其余照旧。

回归：`port_ui_qa.gd` 改为逐个核对十个门格与 `ENTRANCES` 相等、确认 `tavern` 已消失、宅邸抽屉能开；全套 0 失败。

**下一步（未做）**：城内 3 个 NPC 仍是导入版 40×24 坐标，压在 32×32 图上会站错格；之后才是接进 `opening_view` 与设施动作。

## 三之四、A 方案第三步：NPC 落到原版街道（2026-12-09）

`_realign_npcs_to_md()` 不再沿用导入版坐标，而是按地标就近吸附到可走格：

| NPC | 地标 | 落点 |
|---|---|---|
| sailor1 | 码头栈桥前 | (19, 24) |
| merchant1 | 交易所前广场 | (11, 21) |
| guard1 | 王宫台阶下 | (16, 7) |

吸附用螺旋搜索找最近可走格（`_nearest_walkable`），找不到地标的 NPC 退回自己原坐标再吸附，保证一定站在街上。

回归：`port_ui_qa.gd` 增加「每个 NPC 站在可走格」「互不重叠」，全过。

**下一步（未做）**：接进 `opening_view` 的进港流程，把设施动作、出航、02:00 秘宝、钟点驱动接上真数据。

## 三之五、名牌关掉（2026-12-09）

按用户要求：城内建筑不再挂名字牌（「旅馆」「交易所」那圈小招牌），原版建筑本身就能认出。`port_ui.gd` 的招牌生成改成 `@export var show_building_signs: bool = false` 控制，需要时打开即可；`_roof_tags` 因此为空，夜间「·闭」标记随之消失，闭市状态改由画面色调与速行导览里的「(夜间闭市)」体现。

保留的是**走到门口才出现的动态提示**（「进入 交易所」那种浮动小条），那是交互提示不是名牌。

回归：`port_ui_qa.gd` 增加「屋顶无名字牌」断言。

## 三之六、接进游戏第二步：出航与钟点（2026-12-09）

- **出航**：`depart_requested` 接到 `_act("pier")`（里斯本的出港所页面），后续仍走原有出港检查；上一版误写成 `door_3`（那是外港的 `_room` 路径）。
- **钟点**：不再由 UI 自己拨 14:00→18:30→02:00。`PortUIBridge.time_phase/hour_text` 直接读 `game.seville_tick`（半小时制，48/天）：`tick 4` = 02:00 秘宝夜、`tick 28` = 14:00、`tick 37` = 18:30、`tick 44` = 22:00、`tick 9` = 04:30 仍算夜、`tick 13` = 06:30 转白昼。`live_state` 带上 `time_phase` 与 `hour_text`，进港绑定即生效。
- 取证图改成用真实数据渲染：`port_ui_shot.gd` 现在构造一个 `location="square"` 的 `Opening`，`seville_tick=28` 拍白昼、`=4` 拍 02:00。

回归：`port_ui_bridge_qa.gd` 增加六档钟点断言；`port_ui_mount_qa.gd` 增加「出航键进到出港所」；全过。

**下一步（未做）**：02:00 秘宝仍是 UI 自带的演示物品表，要接 `game` 的 `inventory` 与价格；设施抽屉里的交易/补给按钮也还没走 `game` 的规则。

## 三之七、道具店接真实库存（2026-12-09）

- **库存**：`PortUIBridge.shop_items()` 直接读 `Outfitter.stock(current_port_id(), seville_tick)`，价格/说明/已拥有状态都来自模型；`live_state` 的 `items` 字段就是它。
- **02:00 秘宝的真相**：`Outfitter.is_night(tick)` 只在 tick 4–5（02:00–02:30）成立，此时 `stock()` 会多开**第 4 个槽**。但**里斯本这个槽是空的**（`native_outfitter.json` 里 town 0 = `[20,24,3,-1]`），全 100 个城镇里有 32 个才有夜间货。所以 UI 原来的「02:00 秘宝」在里斯本并不存在，现在改成照实显示：有夜货→「秘宝时刻」，没有→「今夜这间店没有特别进货」。
- **购买**：port UI 新增 `purchase_handler` 钩子；`opening_view` 设成「先 `_act("shop")` 再 `_act("outfit_buy_N")`」，钱与库存都走 `game`，UI 不再自己扣演示金币。

回归：`port_ui_bridge_qa.gd` 断言里斯本 02:00 无额外货、模型里确有城镇会开第 4 槽；`port_ui_mount_qa.gd` 端到端买入：余额 `5734 → 1734`、四分仪进 `inventory`。全过。

**下一步（未做）**：交易所/酒馆/公会的抽屉还是 UI 自己的面板，要逐步换成 `game` 的买卖与招募动作。

## 三之八、设施真正交给游戏（2026-12-09）

上一段之后发现一个根本问题：port UI 的 `open_facility()` 只画自己的演示抽屉，**从来没发过 `facility_opened`**，所以游戏里点设施其实没进游戏页面（我的挂载 QA 是手动 emit 才通过的，属于自欺）。

现在改成：

- `bind_live_state()` 置 `_host_bound = true`；`open_facility()` 在被宿主接管后**直接发 `facility_opened` 并返回**，不再弹演示抽屉。
- 于是点「交易所/酒馆/公会/银行/船厂/教会/道具店/宅邸/码头」全部走 `_act(fid)` → 游戏自己的页面（真实买卖、招募、存贷、造船）。
- 独立预览（未绑定）仍保留演示抽屉，H: 那套 index.html 的行为不受影响。

回归：`port_ui_mount_qa.gd` 改为调用 `open_facility("market")`（而不是手动 emit），并断言演示抽屉保持关闭；`port_ui_qa.gd` 仍验证未绑定时的抽屉可用。全过。

## 三之九、进门改成原版操作：门前按上键（2026-12-09）

原来必须按 E（或点右下第一枚键）才进得去，跟 MD 原版不符。现在：

- `try_enter_ahead(direction)`：只要**朝上**走且正前方那格是某扇门，就直接进——不用确认键。每帧在移动前调用，进门时这一帧不再位移。
- 提示文字跟着改：底部条改成「WASD / 点击行走 · 门前按 W 进门」，门前的浮动提示恢复成「进入 旅店」（原来的 ↑ 字形在系统宋体里缺字，会显示成方块）。
- E 与右下「进入」键仍可用，相当于快捷键；触屏上照旧靠那枚键。

回归：`port_ui_qa.gd` 断言「站在旅店门前按上键会开门」「按下键不会」；`port_ui_mount_qa.gd` 断言绑定状态下按上键真的进游戏的旅店页面。全过。

## 三之十、外港也接管（2026-12-09）

- **城图**：`port_id()` 对外港返回 `foreign_port()`，`art/towns/` 下 100 个城镇的三件套（png + tiles + streets）都在，所以塞维利亚、波尔多、马德拉、长崎、堺、马萨瓦等直接换图。
- **门表**：`PortUIBridge.town_doors()`——里斯本用 `lisbon_street.ENTRANCES`，外港用 `game.facility_steps()`（ROM 门表，槽号与 `LISBON_SLOTS` 一致），通过 `state["doors"]` 传给 UI；`_realign_buildings_to_md()` 改为从 `state["doors"]` 取，缺门的设施自动不显示。
- **出生点**：里斯本在宅邸门前，外港在码头门（`spawn_cell`）。
- **港口牌**：不再写死「葡萄牙首都」，改成 `port_status()`——本国 `本国首都`，外港 `<国名>港口`（塞维利亚读作「西班牙港口」）；商业/工业读 `economy.port_state()`（塞维利亚 770/310）。
- 顺带修：重复 `bind_live_state()` 会把已经改过名的设施（`shop/yard/home`）丢掉，因为第二次重整时找不到原 id；现在保留一份 `_base_buildings/_base_npcs` 原始副本再重整。

回归：`port_ui_bridge_qa.gd` 增加门表/出生点/港口牌/商业值断言；`port_ui_mount_qa.gd` 增加「外港也挂载、载入 seville 城图、十个门」；取证图新增 `work/asset-audit/shots/port_ui_seville.png`。

## 三之十一、左下键位提示收进预览（2026-12-09）

接进游戏后左下角那条「WASD / 点击行走 · 门前按 W 进门 [PC 16:9 键盘]」没有意义：玩家已经在玩，不需要被教按键；那条里还挂着 PC/S23U 预览切换，本来也只是给 H: 那套网页预览用的。

现在 `_pc_walk_bar.visible = not show_dpad and not _host_bound`：

- 绑定了宿主（游戏内）→ 不显示；
- 独立预览（H: 的 index.html / 单场景）→ 仍然显示，键盘提示与双端切换还在；
- S23U 档本来就是显示十字键、不显示这条。

回归：`port_ui_mount_qa.gd` 断言绑定后提示条隐藏；`port_ui_qa.gd` 断言未绑定时仍可见。全过。

## 三之十二、触屏与点走也有回归了（2026-12-09）

新增 `port_ui_touch_qa.gd`：

- PC 档不显示虚拟十字键；S23U 档显示，且尺寸 118px（拇指热区）。
- 按住十字键的上方向 → 船长真的往北走（432.0 → 413.4）。
- 点/选建筑 → 用 BFS 铺出路径（教堂 32 步），并记住目的地；跑帧后船长沿路径走了 767.9 px。

回归：已挂进 `run_regression.ps1`。

## 三之十三、回城落在离开的那扇门前（2026-12-09）

从设施页回到城内时，原来会把船长放回出生点（宅邸/码头）。现在 `live_state(game, spawn_override)` 接受 `street_cell`——那正是 `_act()` 在进城时记下的门格——`bind_live_state` 校验该格可走后把船长放过去；不可走则退回出生点。

回归：`port_ui_mount_qa.gd` 设 `street_cell = (3,22)`（教堂门）再挂载，断言船长落在 `(112, 720)`。

## 三之十四、手机不做固定摇杆，改全域拖拽转向（2026-12-09）

用户指出：不该规定"拇指热区 118px"，手机上应该整屏都能摸，像航海 UI 那样给方向。

现在 `drag_steering`（默认开）：

- 按住城内任意位置 → 出现**黄铜方向环**（16 点圆环 + 朱红北点 + 指向线与箭头），拖动即转向，松手停；位移沿用原有碰撞与寻路。
- 轻点（未超过 12px）仍是点地/点建筑寻路，不冲突。
- 虚拟十字键不再默认显示，`drag_steering = false` 时仍可切回（保留给习惯实体方向键的人）。
- 触屏事件走 `InputEventScreenTouch` / `InputEventScreenDrag`，桌面鼠标同样可用。

回归：`port_ui_touch_qa.gd` 增加「S23U 默认不显示十字键」「按住街面开始拖拽」「上拉给出正北方向」「拖动真的往北走」「松手停」「关掉 drag_steering 时十字键回来」。取证图 `work/asset-audit/shots/port_ui_drag.png`。

## 三之十五、人物换回原版 + 城内百姓走动（2026-12-09）

- **主角**：改用 `art/actors/<captain>_{up,down,left,right}.png`（ROM 抽出的 16×16 四向图，最近邻放大 2 倍）。
- **百姓**：用户指出原版港内是有 NPC 走动的，之前判断错了。现在 NPC 恢复显示并真的会走——隔 1–2.8 秒随机挑一个可走的相邻格挪过去并转向。
- **NPC 图形**：原版 NPC sprite 表还没抽出来，先用 `make_npc_sprites.py` 从主角行走图换色生成三套（水手青、商人棕、卫兵钢灰，配色取自 MD 调色板），写到 `art/actors/npc_{sailor,merchant,guard}_{dir}.png`。**将来把真图按同样文件名放进去即可直接生效**，代码不用改。
- 顺带核实：各港的门数本来就不一样（`*_doors.json` 从 6 到 12 不等），所以小港不会画出不存在的设施——之前担心的「外港未开放设施仍显示」在结构上已经是对的。

回归：`port_ui_mount_qa.gd` 增加「三个 NPC 都在」「用 MD 配色行走图」「跑帧后 NPC 真的换格」；`port_ui_bridge_qa.gd` 增加四向主角图断言。全套 16 条 0 失败。

## 三之十六、设施页也保留右下五钮（2026-12-09）

把「5 钮 dock」拆成独立模块 `voyage-catalog/port_dock.gd`（`class_name PortDock`，同一套羊皮纸外观、朱红出航键），`opening_view` 在设施页（交易所/道具店/公会/银行/旅馆/船厂/教会/王宫/出港所）自动挂一份：

- 返回 → `back` 回城内；速行 → 同样回城内；
- 船队 / 出航 → 先回城内再进码头；日志 → 先回城内再进旅馆；
- 城内不重复挂（城里已有港口 UI 自带的 5 钮）。

回归：`port_dock_qa.gd`（设施页有五钮、返回回城内、城内不重复挂、船队键走到码头）；取证图 `work/asset-audit/shots/port_facility_dock.png`。

## 三之十七、物价指数接真数据（2026-12-09）

港口牌上的「物价 100%」原来是写死的。模型里其实有真数：`data/md_market_rules.json` 每个港有 10 组商品的行情百分数（50–150）。

- `market_rates.average_percent(port)`：十组取平均，得到该港整体物価。
- `PortUIBridge` 用它填 `port.market_index`。
- 实测：里斯本 101%、塞维利亚 102%（不再清一色 100%）。

回归：`port_ui_bridge_qa.gd` 断言物价在 50–150 且等于模型平均值。

## 三之十八、进出设施页有过渡了（2026-12-09）

以前进城 ↔ 设施页是硬切。现在 `opening_view` 顶层有一层墨色 `ColorRect`：

- 只在**地点变了**才闪（`_fade_location` 比对），同页刷新（买卖、翻页）不打断视线；
- 闪的时候 alpha 0.85 → 0，0.18 秒淡出；`mouse_filter = IGNORE`，不吃点击。
- 踩过一个坑：`set_anchors_and_offsets_preset()` 在 `add_child()` **之前**调用会按 0 尺寸算偏移，淡层变成零宽矩形看不见；已改成先入树再套锚点，并在 QA 里断言尺寸 960×540。

回归：`port_transition_qa.gd`（淡层存在且铺满、吃不到点击、进设施闪、迅速淡完、同页刷新不闪、回城也闪）；取证图 `work/asset-audit/shots/port_transition_mid.png`（相位固定在 0.55 的中途帧，亮度均值 52.9 vs 淡完 69.2）。

## 三之十九、原版 NPC 行走图：取证与进展（2026-12-09）

先确认一件事：**原版城内确实有百姓走动**。`work/rom-reference/story_pages/p020_f06864.png`（剧情抓帧）里能直接看到两个绿帽百姓站在街上，之前判断"原版城内只有主角"是错的。

接下来的抽取工作分两条路走，进度如下：

**A. 从 ROM 静态抽（未打通）**
- `find_actor_palette.py`：把主角 16×16 行走图的 8 个颜色换成 MD 9-bit 色字，在全 ROM 里搜，命中簇集中在 `0x094C95`、`0x095E29`、`0x068862`、`0x0A0876`、`0x18CD51` 附近。
- `dump_rom_tiles.py`：按 4bpp planar 把候选区渲染成 tile 表——`0x94400` 一带是噪点，说明**图形数据不是以裸 4bpp 存放**（很可能压缩过）。
- `render_vram_sheet.py`：把 `vram_probe/vram.bin`（64 KB）按 CRAM 渲染，同样是噪点，说明那份 VRAM 不是城内画面。

**B. 从抓帧里取（进行中）**
- 抓帧是 1024×896，游戏画面在其中按整数倍放大；`probe_npc_extract.png` 用 3 倍假设裁 16×16 结果不对，说明**缩放倍率还没标定准**（可能是 2 倍或带边框偏移）。

**当前结论**：真图还没拿到，城里的 NPC 仍用换色占位图。下一步先标定抓帧倍率（用 16px 地砖的周期做自相关），再按四向裁出 16×16，替换 `art/actors/npc_*`。

## 三之二十、真 NPC 行走图：从抓帧里切出来了（2026-12-09）

上一轮卡在标定。这一轮换了做法：**只拿画面下半部的纯地面做自相似性标定**（整幅图做会被对白框和黑边带偏）。

- 标定结果：地砖周期 32 抓帧像素 → **抓帧是 2 倍放大**（不是 3 倍）。
- 于是百姓 sprite 实际是 **24×32 源像素**（不是 16×16），在抓帧里占 48×64。
- `crop_townsfolk.py`：按 24×32 裁 → 从边界泛洪（遇黑描边停）把地形背景变透明 → 写出四向：
  `art/actors/npc_town_{down,left,right,up}.png`（right 由 left 镜像，up 暂用 down）。
- 数据来源：`work/rom-reference/story_pages/p020_f06864.png`（原版城内抓帧，街上有两个百姓，一个正脸一个侧脸）。
- `PortUIBridge.npc_poses()` 优先用 `npc_town_*`，没有才退回早先的换色占位；`_place_npc()` 按源图尺寸 ×2 摆放、脚底对齐格子下沿。

回归：`port_ui_mount_qa.gd` 断言 NPC 用 `npc_town_` 图、显示尺寸 48×64、会走动。全套 18 条 0 失败。

**遗留**：主角行走图是 16×16（`art/actors/joao_*`），比 24×32 的百姓矮一截，同一屏里显得偏小。要么主角也按同样方法从抓帧重切 24×32，要么把百姓缩到 1.5 倍——前者更对，下一轮做。

## 三之二十一、百姓形象普查（2026-12-09）

把 40 帧抓帧里的绿帽百姓全扫了一遍（513 个候选），拼成 `work/asset-audit/shots/contact_townsfolk.png` 对照：

- 城里的百姓**只有一种配色**（绿帽 + 红白衫 + 卡其裤），但朝向至少有两档（正脸、侧脸），没找到背面帧；
- 因此 `npc_town_up` 暂用正脸图，`npc_town_right` 由侧脸镜像——这两条是已知近似，不是完美还原；
- 另有一个发现：同屏里 24×32 的百姓比 16×16 的主角大，这个比例和原版抓帧一致（原版百姓 48×60 抓帧像素 vs 地砖 32），所以**不是 bug**，主角那套 16×16 就是原版尺寸。

## 三之二十二、标定纠错：抓帧其实是 4 倍，百姓和主角一样是 16×16（2026-12-09）

用户看实机图指出「NPC 太大、主角大小正好」，回头一查，是我标定错了：

- 早先用整幅图/地面条做自相似性，得出周期 32 → 误判成 2 倍；
- 改成**量像素段长度**（同一颜色连续像素的游程）才看清：抓帧里游程集中在 4/8/12/16，全是 4 的倍数 → **画面是 256×224 按 4 倍放大到 1024×896**；
- 于是百姓 sprite 是 **16×16 源像素**（不是 24×32）——和主角 `art/actors/joao_*` 同一尺寸，之前那套 24×32 是把 48×64 的区域按 2 倍缩出来的，等于放大了 1.5 倍。

处理：

- `crop_townsfolk.py` 改成 64×64 抓帧窗口 → 16×16 源图，并修正了侧身图的取景框（原来把脚切掉了）；
- `npc_town_{down,left,right,up}.png` 全部重出，display 尺寸由 48×64 改回 **32×32**，和主角一致；
- 回归断言同步改成 32×32。

## 三之二十三、状态栏接「当前在忙什么」（2026-12-10）

「第 N 日」那格原来后面空着。现在接一行 `focus_text()`，只读模型里确实存在的旗标，**没有可说的就整格隐藏**，不猜剧情：

| 条件 | 显示 |
|---|---|
| 正在接测绘委托且在委托港 | 测绘委托 · 待交 N 张 |
| `collector_contract` | 公会委托 |
| 已有发现 | 发现 N 处 |

排版上：状态卡由 258 加宽到 344，`_lbl_focus` 用 `clip_text` + 最小宽度 82，避免挤掉右侧金币。

回归：`port_ui_bridge_qa.gd` 断言「新船长没有 focus 行」「接了公会委托后出现『公会委托』」。全套 18 条 0 失败。

## 三之二十四、闭市/未开放的显示（2026-12-10）

- `PortUIBridge.facility_open_map()` 读模型 `facility_open(slot)`（营业时间 + 剧情解锁），**宅邸除外**——回自家宅邸不受营业时间限制，标「闭市」会误导。
- 城内渲染：打烊的门口挂一小块羊皮纸牌「闭市」（墨色字），走到桌前浮动提示改口成「交易所 · 闭市」。
- **不拦人**：门照样能进，页面由游戏自己给说法（「等到开门」之类）。第一版做成"闭市就不让进"，结果 02:00 连锁店都进不去，比不提示还糟，已改回只提示。
- 顺带修：`port_ui.gd` 里一处中文注释被早先的 PowerShell 写入弄成乱码、还把下一行 `if` 吞进了注释（纹章代码整段失效），已修复并把该文件扫了一遍确认无残留乱码。

回归：`port_ui_mount_qa.gd` 断言「02:00 交易所为闭」「出港所夜里照开」「宅邸永不算闭市」「闭市门口有牌子」「提示写闭市」「14:00 无任何闭市牌」。全套 18 条 0 失败。

## 三之二十五、小地图标出设施（2026-12-10）

右上「城内图」原来只有一颗闪烁的玩家红点，找不到交易所是哪栋。现在按每个设施的门格，在 84×52 的缩略图上画 2×2 的色点：

| 设施 | 颜色 | 设施 | 颜色 |
|---|---|---|---|
| 交易所 | 金 | 公会 | 绿 |
| 旅馆 | 朱红 | 银行 | 青 |
| 造船厂 | 褐 | 道具店 | 橙 |
| 出港所 | 蓝 | 教会 | 米白 |
| 王宫 | 紫 | 宅邸 | 浅金 |

玩家红点（4×4 闪烁）永远画在设施点之上；`_rebuild_minimap_dots()` 在每次 `_refresh_all()` 时重算，换港口也跟着变。

回归：`port_ui_mount_qa.gd` 断言「点数 = 设施数（10）」「每个点都落在缩略图框内」。全套 19 条 0 失败。

## 三之二十六、港口牌补关系（2026-12-10）

`PortUIBridge.port_relation()` 读 `diplomacy.relation(玩家旗, 港口所属国)`，按阈值分档：

| 关系值 | 显示 |
|---|---|
| 同一国 | 本国（牌子上不重复写，因为已有「本国首都」） |
| ≥80 | 同盟 |
| ≥55 | 友好 |
| ≥40 | 中立 |
| <40 | 敌对（海盗旗恒为敌对） |

实测（约翰 / 葡萄牙）：里斯本「本国首都」、塞维利亚「西班牙港口 · 同盟」、奥斯曼港「敌对」。

回归：`port_ui_bridge_qa.gd` 断言本国、无主港为空、至少有一个同盟国与一个敌对国。全套 19 条 0 失败。

## 三之二十七、小地图关掉（2026-12-10）

上一轮刚给城内图加了设施色点，用户看完直接说这图没用来着——接受。32×32 的城缩到 84×52 本来就分不清设施，占地又不小。

- 新增 `@export var show_minimap := false`，默认不建那块面板；右上只留时辰仪。
- 速行导览（右下「速行」/ M 键）不受影响，仍是主要找路方式。
- `_update_minimap_dot()` 加了空指针保护，否则每帧报错。
- 回归改成断言「小地图默认关闭」「关闭时不生成色点」。

## 三之二十八、换上真纹章（2026-12-10）

用户提供了五张国徽原图（西班牙卡斯蒂利亚·莱昂、荷兰金地红狮、英格兰法兰西·英格兰、意大利圣马可飞狮、奥斯曼花押），`import_crests.py` 转成 UI 用的规格：

- 源图是带抗锯齿的 1254×1254 PNG，先按 alpha 裁到内容边界，再用面积平均缩到目标尺寸、压到 10–11 色、alpha 二值化，得到硬边像素图。
- 目标尺寸从 22×26 放大到 **30×36**（港口牌够放），葡萄牙那枚保持 UI 原带的 22×26。
- 源图与转换脚本都留在 `work/asset-audit/crest_src/`、`import_crests.py`，可重跑。

回归：`port_ui_bridge_qa.gd` 断言五枚纹章都是 30×36 且能加载、葡萄牙原图仍在。全套 21 条 0 失败。

## 四、还没做（下一段）

1. **接游戏状态**：`opening_view` 进港时实例化 `port_ui.tscn`，把 `game` 的日期/金币/粮水/水手/耐久/旗舰/货舱/港口数据塞进 `bind_live_state()`；现在跑的是 `PortData.create_default_state()` 的演示值。
2. **设施 → 游戏动作**：`facility_opened(fid)` 映射到现有 `_act()` id（market/guild/bank/tavern/shipyard/inn/church/palace/pier），抽屉里的交易、补给、招募按钮要走现有规则，不能另起一套。
3. **出航**：`depart_requested` 接现有出港检查（粮食/水/操船岗位），通过后回海图。
4. **换掉现有城内视图**：现在城内是 `lisbon_street.gd` + `md_town_map.gd` 的侧视走图，要决定是**替换**还是**并存**（并存需要入口切换）。
5. **02:00 秘宝**：现在只是 UI 层的数据（`PortData` 的 items 里两条 secret），要接 `game` 的物品与库存，用原版的触发条件。
6. **时间相位**：`cycle_time_phase()` 现在自己走 14:00→18:30→02:00，接游戏后应改成由 `game` 的钟点驱动（`seville_tick`/`_sea_days`）。

## 五、复现

```powershell
cd F:\dsh\voyage-godot\work\asset-audit
python import_port_ui.py                       # 重新从 H: 同步（含路径改写）

$env:APPDATA='F:\dsh\tools\godot-appdata'
cd F:\dsh\voyage-godot
& F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe --headless --editor --import --path voyage-catalog
& F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe --headless --path voyage-catalog --script ../work/asset-audit/port_ui_qa.gd
& F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe --path voyage-catalog --audio-driver Dummy --script ../work/asset-audit/port_ui_shot.gd
```
