"""Count port and named crew records directly from the two local MD archives."""

from pathlib import Path
from struct import Struct
from zipfile import ZipFile
from zlib import crc32


WORKSPACE = Path(__file__).resolve().parents[2]
ROM_DIR = Path("D:/16位机游戏rom")
ORIGINAL_ZIP = ROM_DIR / "Daikoukai Jidai II (Japan).zip"
MOD_ZIP = (
    ROM_DIR / "MD中文游戏全集(20261201150358)"
    / "大航海时代2(加强版)(v1.9F5修正2)(简繁)(意志之路)(32Mb).zip"
)

ORIGINAL_PORT_BASE = 0x0D6D30
ORIGINAL_MAP_BASE = 0x0961B4
MOD_PORT_BASE = 0x1B5F7A
MOD_MAP_BASE = 0x1B568A
ORIGINAL_CREW_BASE = 0x0D2B96
MOD_CREW_BASE = 0x1AC9C4
CREW_SIZE = 32
PORT_INDEX = Struct(">HHH")
NAME_FIELDS = Struct(">II")


def read_archive(path, checksum):
    with ZipFile(path) as archive:
        matches = [member for member in archive.infolist() if member.CRC == checksum]
        if len(matches) != 1:
            raise ValueError(f"Unexpected ROM revision in {path.name}")
        data = archive.read(matches[0])
    if crc32(data) != checksum:
        raise ValueError(f"Checksum failed for {path.name}")
    return data


def ports(rom, base, layout, text_range):
    entries = []
    offset = base
    while offset + layout.size <= len(rom):
        x, y, name = layout.unpack_from(rom, offset)
        if name not in text_range:
            break
        rom.index(0, name, name + 40)
        entries.append((name, x, y))
        offset += layout.size
    return entries


def mapped_ports(rom, base, rows, port_entries):
    indexed_ids = set()
    for i in range(rows):
        x, y, port_id = PORT_INDEX.unpack_from(rom, base + i * PORT_INDEX.size)
        if port_id in indexed_ids or not 0 <= port_id < len(port_entries):
            raise ValueError(f"Invalid port index {port_id}")
        if port_entries[port_id][1:] != (x, y):
            raise ValueError(f"Port {port_id} coordinates disagree between tables")
        indexed_ids.add(port_id)
    return indexed_ids


def crew(rom, base, text_range):
    entries = []
    offset = base
    while offset + CREW_SIZE <= len(rom):
        given, family = NAME_FIELDS.unpack_from(rom, offset)
        if given not in text_range or family not in text_range:
            break
        if rom.index(0, given, given + 40) == given:
            raise ValueError(f"Given name is empty at ${offset:06X}")
        rom.index(0, family, family + 40)
        entries.append(rom[offset:offset + CREW_SIZE])
        offset += CREW_SIZE
    return entries


def main():
    original = read_archive(ORIGINAL_ZIP, 0xE040F0DA)
    mod = read_archive(MOD_ZIP, 0xC24D063B)
    original_ports = ports(original, ORIGINAL_PORT_BASE, Struct(">HHI2x"), range(0x0D0D8A, 0x0D12FA))
    mod_ports = ports(mod, MOD_PORT_BASE, Struct(">HHI"), range(0x3E3486, 0x3E38A6))
    original_mapped = mapped_ports(original, ORIGINAL_MAP_BASE, len(original_ports), original_ports)
    mod_mapped = mapped_ports(mod, MOD_MAP_BASE, len(mod_ports), mod_ports)
    if original_mapped != set(range(len(original_ports))) or mod_mapped != set(range(len(mod_ports))):
        raise ValueError("Unexpected missing port IDs in map indexes")

    original_crew = crew(original, ORIGINAL_CREW_BASE, range(0x0D0000, 0x0D0A00))
    mod_crew = crew(mod, MOD_CREW_BASE, range(0x3E0000, 0x3E4000))
    original_port_candidates = sum(row[26] == 0xFF and row[27] in original_mapped for row in original_crew)
    mod_port_candidates = sum(row[26] == 0xFF and row[27] in mod_mapped for row in mod_crew)
    first_empty = MOD_CREW_BASE + len(mod_crew) * CREW_SIZE
    empty_offset = first_empty
    while mod[empty_offset:empty_offset + 10] == b"\x00" * 9 + b"\xd4":
        empty_offset += CREW_SIZE
    blank_slots = (empty_offset - first_empty) // CREW_SIZE
    matching_ability_rows = sum(old[10:17] == new[10:17] for old, new in zip(original_crew, mod_crew))

    report = "\n".join((
        "《大航海时代 II》MD 港口与海员 ROM 清点", "",
        "对照文件　日版 E040F0DA　意志之路 1.9F5+ 修正2 C24D063B", "",
        f"地图地点名称项　{len(original_ports)} → {len(mod_ports)}（净增 {len(mod_ports) - len(original_ports)}）",
        f"主地图有坐标索引的地点　{len(original_mapped)} → {len(mod_mapped)}（净增 {len(mod_mapped) - len(original_mapped)}）",
        "两版的地点名称表与主地图坐标索引均逐项一致。表中含补给港等地点，市场数量需另查。",
        f"日版名称表 ${ORIGINAL_PORT_BASE:06X}，主地图索引 ${ORIGINAL_MAP_BASE:06X}。",
        f"F5+ 名称表 ${MOD_PORT_BASE:06X}，主地图索引 ${MOD_MAP_BASE:06X}。",
        "坐标索引按港口编号与名称表的坐标交叉验证。编号 0 为里斯本，坐标为 (120, 358)。", "",
        f"具名航海人物记录　{len(original_crew)} → {len(mod_crew)}（净增 {len(mod_crew) - len(original_crew)}）",
        f"未分配舰队且预设固定港口的具名人物　{original_port_candidates} → {mod_port_candidates}。",
        f"日版人物表 ${ORIGINAL_CREW_BASE:06X}，F5+ 人物表 ${MOD_CREW_BASE:06X}，每条 {CREW_SIZE} 字节。",
        f"F5+ 具名记录之后有 {blank_slots} 个连续的无姓名槽位，已排除。",
        f"两版前 {len(original_crew)} 个相同编号中，{matching_ability_rows} 条的七项初始能力字段一致。",
        "具名航海人物包含主角及其他可能有招募条件的角色。固定记录数用于衡量资料规模，可招募名单还需检查游戏条件。", "",
    ))
    (WORKSPACE / "outputs" / "大航海时代II-港口海员ROM清点.txt").write_text(report, encoding="utf-8")
    print(report)


if __name__ == "__main__":
    main()
