"""Check the two MD ROMs for named crew and ship table boundaries."""

from struct import Struct
from unicodedata import normalize

from count_ports_and_crew import (
    MOD_CREW_BASE, MOD_PORT_BASE, MOD_ZIP, ORIGINAL_CREW_BASE, ORIGINAL_PORT_BASE,
    ORIGINAL_ZIP, WORKSPACE, crew, ports, read_archive,
)


ORIGINAL_SHIPS = 0x0D6C04
MOD_SHIPS = 0x1AE3A2
SHIP_RECORD = Struct(">IB7x")
NAME_POINTER = Struct(">I")
F5_SHIP_STATS = 0x0B9110
F5_TOWN_DATA = 0x1A8B50
F5_BUILD_LISTS = 0x1B4962


def ship_rows(rom, start, name_range):
    count = 0
    while True:
        name, number = SHIP_RECORD.unpack_from(rom, start + SHIP_RECORD.size * count)
        if name not in name_range or number != count:
            return count
        if rom.index(0, name, name + 40) == name:
            raise ValueError(f"Missing name for ship {number}")
        count += 1


def text_at(rom, offset):
    return rom[offset:rom.index(0, offset, offset + 40)]


def japanese_at(rom, offset):
    text = text_at(rom, offset).replace(b"\x1bK", b"").replace(b"\x1bH", b"")
    return normalize("NFKC", text.decode("cp932"))


def verify_legacy_ports(rom, rows):
    known_crew_ports = {79: ("ピリ-", "イスタンブ-ル"), 80: ("アフメット", "アレキサンドリア"), 81: ("アル", "トリポリ")}
    for crew_id, (expected_name, expected_port) in known_crew_ports.items():
        row = rows[crew_id]
        name = NAME_POINTER.unpack_from(row)[0]
        port = NAME_POINTER.unpack_from(rom, ORIGINAL_PORT_BASE + row[27] * 10 + 4)[0]
        if row[26] != 0xFF or (japanese_at(rom, name), japanese_at(rom, port)) != (expected_name, expected_port):
            raise ValueError(f"Crew port calibration failed for ID {crew_id}")


def shipyard_report(rom, names):
    towns = [rom[F5_TOWN_DATA + town * 0x26:F5_TOWN_DATA + (town + 1) * 0x26] for town in range(110)]
    build_lists = {}
    for region in {town[0x22] for town in towns}:
        start = F5_BUILD_LISTS + region * 8
        build_lists[region] = rom[start:start + 8].split(b"\xff", 1)[0]
    examples = {
        2: "伊斯坦布尔", 18: "亚历山大", 75: "苏伊士", 76: "巴士拉",
        86: "马六甲", 87: "德那第", 94: "泉州", 95: "广州", 97: "洛阳",
        100: "应天", 101: "宁波", 102: "苏州", 103: "首里",
        104: "汉城", 105: "旧港", 108: "海参崴", 109: "台员",
    }
    lines = [
        "舰船生产条件",
        "",
        "MD 日版在 $02EBB0 将港口工业值封顶为 1000。",
        "F5+ 普通新造在 $1388CA 读取港口造船区，在 $138902 比较工业值。船型须通过两项筛选。",
        "工业和船体基价从 $0B9110 的逐字节取反数据表读取。工业门槛为首字节乘 10，基价为偏移 10 的两字节数值乘 100。",
        "下表列的是船体基价。材料、配置和难度可改变实付金额。",
        "",
    ]
    for ship_id, name in names.items():
        start = F5_SHIP_STATS + ship_id * 18
        hull = bytes(value ^ 0xFF for value in rom[start:start + 18])
        industry = hull[0] * 10
        ports = [number for number, town in enumerate(towns) if ship_id in build_lists[town[0x22]]]
        if not ports:
            lines.append(f"{ship_id}  {name}  船体工业参数 {industry}  无普通新造入口")
            continue
        price = int.from_bytes(hull[10:12], "big") * 100
        cities = []
        for number in ports:
            if number in examples:
                opening_industry = int.from_bytes(towns[number][4:6], "big")
                cities.append(f"{examples[number]}（开局工业 {opening_industry}）")
        lines.append(f"{ship_id}  {name}  工业 {industry}  基价 {price:,}  {len(ports)} 港  {'、'.join(cities)}")
    lines.extend((
        "",
        "郑和宝船走应天图纸和材料流程。$13844E 的固定报价为 8,888,888，$1384DA 的议价下限为 6,666,666。",
        "黑珍珠和幽灵船按作者说明走封印瓶／诅咒瓶解咒流程。",
        "",
    ))
    return lines


def main():
    original = read_archive(ORIGINAL_ZIP, 0xE040F0DA)
    mod = read_archive(MOD_ZIP, 0xC24D063B)
    original_crew = crew(original, ORIGINAL_CREW_BASE, range(0x0D0000, 0x0D0A00))
    mod_crew = crew(mod, MOD_CREW_BASE, range(0x3E0000, 0x3E4000))
    original_ships = ship_rows(original, ORIGINAL_SHIPS, range(0x0D0BE4, 0x0D0D8A))
    mod_ships = ship_rows(mod, MOD_SHIPS, range(0x3E32E5, 0x3E3459))
    mod_port_count = len(ports(mod, MOD_PORT_BASE, Struct(">HHI"), range(0x3E3486, 0x3E38A6)))
    verify_legacy_ports(original, original_crew)

    initial_port_ids = [
        idx for idx in range(len(original_crew), len(mod_crew))
        if mod_crew[idx][26] == 0xFF and mod_crew[idx][27] < mod_port_count
    ]
    historic_crew = {
        127: "李光缙",
        129: "李寓西",
        139: "戚继光",
        140: "俞大猷",
        141: "邓子龙",
        142: "汪直",
        143: "九鬼嘉隆",
        161: "爱德华·蒂奇",
        162: "伊达政宗",
    }
    reviewed_ships = {
        25: "郑和宝船",
        26: "东海沙船",
        27: "大福船",
        28: "亚伯拉罕战舰",
        29: "海南船",
        30: "八橹船",
        31: "水艍船",
        32: "南海广船",
        33: "海沧船",
        34: "南洋海盗船",
        35: "龟船",
        36: "黑珍珠",
        37: "幽灵船",
        38: "大明宝船",
    }
    if list(reviewed_ships) != list(range(original_ships, mod_ships)):
        raise ValueError("Reviewed F5+ ship IDs do not match the full expansion range")

    lines = [
        "《大航海时代 II》MD 海员与舰船 ROM 核对", "",
        "对照版本　日版 E040F0DA　F5+ 修正2 C24D063B", "",
        "海员", "",
        f"具名人物　{len(original_crew)} → {len(mod_crew)}，表尾扩出 {len(mod_crew) - len(original_crew)} 条记录。",
        "日版及 F5+ 的人物记录均为 32 字节。记录中的港口字段只表示初始配置，实际招募还可能受剧情与角色条件影响。",
        f"扩展区中有 {len(initial_port_ids)} 条符合无初始舰队编号且带固定港口编号。人物编号从 0 开始。",
        "编号　" + "、".join(map(str, initial_port_ids)),
        "港口字段以日版伊斯坦布尔、亚历山大和的黎波里三名具名航海士交叉校准。",
        "例如 F5+ 人物 138 的初始港是汉城，144 是应天，145 是苏州。",
        "下列姓名由 F5+ 字库显示核实，图鉴采用独立史料撰写人物简历。", "",
    ]
    lines.extend(f"{idx:03d}  {name}  ROM ${MOD_CREW_BASE + 32 * idx:06X}" for idx, name in historic_crew.items())
    lines.extend((
        "", "Godot 图鉴的人物名录按 ROM 编号登记。", "", "舰船", "",
        f"船型条目　{original_ships} → {mod_ships}，净增 {mod_ships - original_ships} 条。",
        f"日版船型表 ${ORIGINAL_SHIPS:06X}，F5+ 船型表 ${MOD_SHIPS:06X}，每条 {SHIP_RECORD.size} 字节。",
        "25 到 38 是 F5+ 扩展编号。原有编号也有改名和替换，如 17 对应的原版中式帆船改作车轮轲。",
        "下列船型名称由 F5+ 字库显示核实。", "",
    ))
    lines.extend(f"{idx:02d}  {name}  ROM ${MOD_SHIPS + SHIP_RECORD.size * idx:06X}" for idx, name in reviewed_ships.items())
    lines.extend((
        "",
        "龟船在朝鲜早期文献已有记载，1592 年李舜臣使用的是后来的改良船。",
        "",
        "随机航海士",
        "",
        "MD 日版生成人物入口 $02F99A，随机数入口 $00766E，取余入口 $06D4DE。",
        "名字指针池从 $0D9FB6 开始。生成人物时按队伍分组各从 16 个候选中独立抽名和姓。",
        "在 120 条运行时记录中检查完整姓名，跳过待写入的槽位，若名和姓均重复则重新抽取。",
        "年龄为 20 + RND(16)，八项基础属性各为 60 + RND(35)，RND(n) 取 0 到 n−1。",
        "生成时的航海和战斗等级各取 max(8 + RND(5), 槽位旧等级 + 2 + RND(4))，上限 100。",
        "日版调用处 $02FCC4 及 $02FFE8 涉及舰队补位或港口配置，生成函数写入既有的运行时人物槽。",
        "",
        "F5+ 对应入口 $11C150。姓名同样分组双抽，查重遍历 176 条运行时记录。",
        "年龄保留原先的随机区间并叠加一个最多 15 的时间修正。",
        "等级增量改为 RND(6) − 1，保留下限和上限逻辑，因此符合更新说明中的等级可能下降。",
        "F5+ 表尾 165–175 是 11 个无名初始化槽。生成函数也能写入其他符合条件的运行时槽位。",
        "",
    ))
    lines.extend(shipyard_report(mod, reviewed_ships))
    report = "\n".join(lines)
    (WORKSPACE / "outputs" / "大航海时代II-海员舰船ROM核对.txt").write_text(report, encoding="utf-8")
    print(report)


if __name__ == "__main__":
    main()
