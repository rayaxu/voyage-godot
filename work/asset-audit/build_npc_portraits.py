"""Build the 40×48 NPC portraits from the PNG artwork in voyage-catalog/art."""

import argparse
from dataclasses import dataclass
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory

from PIL import Image, ImageDraw, ImageFont, ImageOps


PROJECT = Path(__file__).resolve().parents[2] / "voyage-catalog"
ART = PROJECT / "art"
OUTPUT = ART / "portraits_npc"
WIDTH, HEIGHT = 40, 48
SIZE = (WIDTH, HEIGHT)

# RGB swatches from the source art. The warmer Massawa midtone is from epilogue_ali.png.
NAVY = (32, 68, 98)
BLUE = (32, 170, 238)
GREEN = (32, 68, 0)
BROWN = (65, 32, 0)
OCHRE = (98, 68, 0)
BRICK = (205, 32, 0)
MASSAWA_COMPLEXION = (((238, 170, 139), (205, 137, 98)),)

Color = tuple[int, int, int]
ColorSwap = tuple[Color, Color]
Layers = tuple[int, int, int, int, int]


@dataclass(frozen=True)
class Portrait:
    id: str
    label: str
    # A story PNG stem, an md_crew index, or (group, base, mouth, eyes, hair).
    source: str | int | Layers
    mirror: bool = False
    backdrop: ColorSwap | None = None
    palette: tuple[ColorSwap, ...] = ()
    collar: tuple[ColorSwap, ...] = ()


PORTRAITS = (
    Portrait("market_master", "交易所主人", (3, 6, 4, 6, 3)),
    Portrait("tavern_keeper", "酒馆老板", (0, 3, 4, 5, 6), backdrop=(GREEN, BROWN)),
    Portrait("guild_elder", "公会老人", 99, mirror=True),
    Portrait("monarch", "君主", 38, mirror=True, backdrop=(NAVY, GREEN)),
    Portrait("king_portugal", "葡萄牙国王", (1, 0, 6, 5, 5), mirror=True),
    Portrait("foreign_monarch", "他国君主", (5, 4, 4, 7, 1)),
    Portrait("carlota", "卡洛塔", "lucia_mother"),
    Portrait("innkeeper_woman", "旅馆老板娘", "mother", mirror=True,
             backdrop=(GREEN, BROWN), collar=((NAVY, OCHRE), (BLUE, BRICK))),
    Portrait("fortune_teller", "占卜师", "safa", mirror=True,
             backdrop=(NAVY, BROWN), collar=((BLUE, NAVY),)),
    Portrait("innkeeper", "旅馆老板", 85, mirror=True),
    Portrait("outfitter", "道具店掌柜", (4, 1, 3, 6, 4), backdrop=(NAVY, BROWN)),
    Portrait("banker", "银行职员", 84, mirror=True, backdrop=(GREEN, NAVY)),
    Portrait("market_ottoman", "伊斯坦布尔交易所", (2, 5, 2, 1, 1)),
    Portrait("tavern_ottoman", "伊斯坦布尔酒馆", (2, 3, 5, 5, 2), mirror=True,
             backdrop=(GREEN, BROWN)),
    Portrait("market_arabian", "巴士拉交易所", (2, 6, 1, 2, 0), mirror=True),
    Portrait("tavern_arabian", "巴士拉酒馆", (2, 4, 3, 7, 5), backdrop=(GREEN, BROWN)),
    Portrait("market_east_african", "马萨瓦交易所", (4, 7, 6, 1, 1), mirror=True,
             backdrop=(NAVY, GREEN), palette=MASSAWA_COMPLEXION),
    Portrait("tavern_east_african", "马萨瓦酒馆", (2, 4, 3, 7, 7),
             palette=MASSAWA_COMPLEXION),
    Portrait("shipwright", "造船厂老板", 67, mirror=True, backdrop=(NAVY, GREEN)),
    Portrait("harbormaster", "港务官", 59, mirror=True, backdrop=(NAVY, BROWN)),
    Portrait("sailor", "水手", 66, mirror=True),
    Portrait("pirate", "海盗", 65, mirror=True, backdrop=(NAVY, BROWN)),
    Portrait("pirate_chief", "海盗头目", 64, mirror=True, backdrop=(GREEN, NAVY)),
    Portrait("captured_officer", "被俘航海士", (4, 3, 5, 1, 5)),
    Portrait("priest", "神父", 105, mirror=True),
    Portrait("felipe", "费利佩司祭", 95, backdrop=(NAVY, GREEN)),
    Portrait("monk", "僧侣", 90, mirror=True, backdrop=(GREEN, BROWN)),
    Portrait("staff_keeper", "守杖人", (0, 0, 6, 2, 3)),
    Portrait("mosque_keeper", "清真寺司事", (2, 1, 6, 6, 0), backdrop=(GREEN, BROWN)),
    Portrait("ezekiel", "埃泽基尔", 94, mirror=True, backdrop=(GREEN, BROWN)),
    Portrait("guard", "王宫卫兵", 80, mirror=True, backdrop=(NAVY, GREEN)),
    Portrait("guard_captain", "捕缚队队长", 104, mirror=True, backdrop=(NAVY, BROWN)),
    Portrait("palace_attendant", "王宫侍从", (5, 3, 0, 2, 4), mirror=True),
    Portrait("aksum_king", "塔法里一世", (0, 5, 5, 6, 7), backdrop=(GREEN, NAVY),
             palette=MASSAWA_COMPLEXION),
    Portrait("mekombe", "梅孔贝", (2, 6, 0, 6, 4), mirror=True,
             backdrop=(GREEN, BROWN), palette=MASSAWA_COMPLEXION),
    Portrait("house_steward", "宅邸管事", 102, mirror=True, backdrop=(NAVY, GREEN)),
    Portrait("ladino", "拉迪诺", (1, 4, 3, 4, 3), backdrop=(NAVY, BROWN)),
    Portrait("giovanni", "乔瓦尼", 96, mirror=True, backdrop=(NAVY, GREEN)),
    Portrait("debt_collector", "债主", (5, 6, 5, 4, 5), backdrop=(GREEN, BROWN)),
    Portrait("townsfolk", "居民", (0, 2, 0, 5, 4)),
    Portrait("townsfolk_sakai", "堺港居民", 112, mirror=True, backdrop=(NAVY, BROWN)),
    Portrait("tavern_patron", "酒客", 100, mirror=True, backdrop=(BROWN, GREEN)),
)

REFERENCES = ("henry", "lucia", "rocco", "enrico", "shylock", "ferrero_steward")
NATURAL_HAIR = (
    {0, 1, 3, 4, 5, 6, 7},
    {0, 1, 2, 3, 4, 5, 6},
    {2, 4, 7},
    {0, 1, 2, 3, 4, 5, 7},
    {0, 1, 2, 3, 4, 5, 6},
    {0, 1, 2, 3, 4, 5, 7},
)
WRAPPED_HEADS = {"market_ottoman", "tavern_ottoman", "market_arabian", "tavern_arabian", "mosque_keeper"}


def read_png(path: Path) -> Image.Image:
    with Image.open(path) as image:
        return image.convert("RGBA")


def assemble_layers(atlas: Image.Image, portrait: Portrait, layers: Layers) -> Image.Image:
    group, *variants = layers
    if not 0 <= group < len(NATURAL_HAIR) or any(not 0 <= index < 8 for index in variants):
        raise ValueError(f"{portrait.id}: atlas tile outside the sheet")
    hair = variants[-1]
    wrap_allowed = group == 2 and hair in {0, 1, 5} and portrait.id in WRAPPED_HEADS
    if hair not in NATURAL_HAIR[group] and not wrap_allowed:
        raise ValueError(f"{portrait.id}: atlas group {group} hair {hair} has headwear")

    image = Image.new("RGBA", SIZE)
    for row, variant in enumerate(variants):
        x, y = WIDTH * variant, HEIGHT * (4 * group + row)
        image.alpha_composite(atlas.crop((x, y, x + WIDTH, y + HEIGHT)))
    return image


def replace_backdrop(image: Image.Image, old: Color, new: Color) -> None:
    # Select the original backdrop swatch from the inside edge of the frame.
    # Flooding only that swatch keeps interior pixels of the same color intact.
    pixels = image.load()
    original, replacement = (*old, 255), (*new, 255)
    edge = [(x, 1) for x in range(1, WIDTH - 1)]
    edge.extend((x, y) for x in (1, WIDTH - 2) for y in range(2, HEIGHT // 2))
    if not any(pixels[point] == original for point in edge):
        raise ValueError(f"Backdrop swatch {old} missing at the edge")
    while edge:
        x, y = edge.pop()
        if not (1 <= x < WIDTH - 1 and 1 <= y < HEIGHT - 1) or pixels[x, y] != original:
            continue
        pixels[x, y] = replacement
        edge.extend(((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)))


def replace_swatches(image: Image.Image, swaps: tuple[ColorSwap, ...], first_row: int = 0) -> None:
    colors = {(*old, 255): (*new, 255) for old, new in swaps}
    pixels = image.load()
    for y in range(first_row, HEIGHT):
        for x in range(WIDTH):
            pixel = pixels[x, y]
            if pixel in colors:
                pixels[x, y] = colors[pixel]


def build_portrait(atlas: Image.Image, portrait: Portrait) -> Image.Image:
    source = portrait.source
    if isinstance(source, int):
        image = read_png(ART / "officers" / f"md_crew_{source:03d}.png")
    elif isinstance(source, str):
        image = read_png(ART / "story" / f"{source}.png")
    else:
        image = assemble_layers(atlas, portrait, source)
    if image.size != SIZE or image.getchannel("A").getextrema() != (255, 255):
        raise ValueError(f"{portrait.id}: expected an opaque {WIDTH}×{HEIGHT} portrait")

    if portrait.backdrop:
        replace_backdrop(image, *portrait.backdrop)
    if portrait.palette:
        replace_swatches(image, portrait.palette)
    if portrait.collar:
        # Only replace existing collar swatches below the women's faces.
        replace_swatches(image, portrait.collar, first_row=42)
    return ImageOps.mirror(image) if portrait.mirror else image


def portrait_png(portrait: Portrait, image: Image.Image) -> bytes:
    if portrait.id == "carlota":
        # Keep the supplied story portrait byte-for-byte.
        return (ART / "story" / "lucia_mother.png").read_bytes()
    buffer = BytesIO()
    image.save(buffer, "PNG", optimize=True)
    return buffer.getvalue()


def write_portraits(images: dict[str, Image.Image]) -> None:
    pngs = {f"{portrait.id}.png": portrait_png(portrait, images[portrait.id]) for portrait in PORTRAITS}
    OUTPUT.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=OUTPUT) as directory:
        staging = Path(directory)
        for name, data in pngs.items():
            target = OUTPUT / name
            if target.exists() and target.read_bytes() == data:
                continue
            (staging / name).write_bytes(data)
        for staged in staging.iterdir():
            staged.replace(OUTPUT / staged.name)


def write_sheet(images: dict[str, Image.Image], destination: Path) -> None:
    cols, scale = 6, 3
    margin, cell_width, row_height = 24, 162, 191
    reference_y, npc_y = 91, 307
    width = cols * cell_width + 2 * margin
    rows = (len(PORTRAITS) + cols - 1) // cols
    sheet = Image.new("RGB", (width, npc_y + rows * row_height + 12), "#20251f")
    labels = ImageDraw.Draw(sheet)
    font_path = PROJECT / "fonts" / "NotoSansSC.ttf"
    def font(size: int, weight: str) -> ImageFont.FreeTypeFont:
        face = ImageFont.truetype(str(font_path), size)
        face.set_variation_by_name(weight)
        return face

    title = font(23, "Medium")
    heading = font(17, "Medium")
    name_font = font(15, "Regular")
    id_font = font(12, "Regular")
    labels.text((margin, 16), "Sprint 4C · 头像对比", "#f3e7c8", font=title)
    labels.text((width - margin, 27), "40×48 → 120×144 · 3× 最近邻", "#c3c3b3",
                font=id_font, anchor="ra")
    labels.text((margin, 58), "原版立绘", "#e2c993", font=heading)
    labels.text((margin, 274), "更新后的 NPC 头像", "#e2c993", font=heading)

    def place(index: int, top: int, image: Image.Image, label: str, id_: str = "") -> None:
        center = margin + (index % cols) * cell_width + cell_width // 2
        y = top + (index // cols) * row_height
        enlarged = image.resize((WIDTH * scale, HEIGHT * scale), Image.Resampling.NEAREST)
        sheet.paste(enlarged, (center - enlarged.width // 2, y))
        labels.text((center, y + 150), label, "#f3e7c8", font=name_font, anchor="mt")
        if id_:
            labels.text((center, y + 171), id_, "#c3c3b3", font=id_font, anchor="mt")

    for index, name in enumerate(REFERENCES):
        place(index, reference_y, read_png(ART / "story" / f"{name}.png"), name)
    for index, portrait in enumerate(PORTRAITS):
        place(index, npc_y, images[portrait.id], portrait.label, portrait.id)

    destination.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(destination)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sheet", type=Path, help="write a 3× nearest-neighbor comparison PNG")
    args = parser.parse_args()

    atlas = read_png(ART / "officers" / "generated_layers.png")
    if atlas.size != (WIDTH * 8, HEIGHT * 4 * len(NATURAL_HAIR)):
        raise ValueError(f"Unexpected atlas size {atlas.size}")
    if any(atlas.getchannel("A").histogram()[1:255]):
        raise ValueError("Atlas layers must have binary transparency")
    images = {portrait.id: build_portrait(atlas, portrait) for portrait in PORTRAITS}
    if len(images) != len(PORTRAITS) or len({image.tobytes() for image in images.values()}) != len(images):
        raise ValueError("Duplicate NPC portrait ID or image")
    write_portraits(images)
    if args.sheet:
        write_sheet(images, args.sheet)
    print(f"Built {len(images)} portraits in {OUTPUT}")


if __name__ == "__main__":
    main()
