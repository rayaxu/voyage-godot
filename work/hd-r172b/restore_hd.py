"""Restore only the project-owned HD texture banks listed for R17.2b."""
from pathlib import Path
import argparse
import hashlib
import os
import re
import sys
import tempfile

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1] / "voyage-catalog"
PACK_SHA256 = "14bd096a8c616143f625730d1d536ad3ebc895d86397c8d0ed4ea29f47f948d3"


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def files():
    seen = set()
    for row in (HERE / "hd_files.tsv").read_text(encoding="utf-8").splitlines():
        sha, pos, length, name = row.split("\t")
        if not re.fullmatch(r"hd/(?:gpu/[\w-]+\.hbt|media/hydro_[\w-]+\.bin)", name):
            raise ValueError("资源路径有误 " + name)
        target = PROJECT / name
        if (name.casefold() in seen or not target.resolve().is_relative_to(PROJECT.resolve())
                or target.is_symlink() or not 0 < int(length) <= 16 * 1024 * 1024
                or int(pos) < 0 or not re.fullmatch(r"[a-f0-9]{64}", sha)):
            raise ValueError("资源清单异常 " + name)
        seen.add(name.casefold())
        yield target, int(pos), int(length), sha
    if len(seen) != 2038:
        raise ValueError("资源清单不完整")


def main():
    parser = argparse.ArgumentParser(description="从本项目 R17.2b 的 Voyage.pck 恢复高清图集和海面数据，保留已有修改。")
    parser.add_argument("pack", nargs="?", type=Path, help="本版 Voyage.pck 或所在目录")
    parser.add_argument("--check", action="store_true", help="只核对本地资源，可省略发行包路径")
    args = parser.parse_args()
    if not (PROJECT / "project.godot").is_file():
        raise ValueError("找不到项目，请保留仓库目录结构。")
    if not args.check and not args.pack:
        parser.error("请指定 Voyage.pck 所在目录或使用 --check")
    missing, different = [], []
    for target, pos, size, sha in files():
        if not target.exists():
            missing.append((target, pos, size, sha))
        elif target.stat().st_size != size or digest(target) != sha:
            different.append(target)
    print(f"本地匹配 {2038 - len(different) - len(missing)}，缺少 {len(missing)}，内容不同 {len(different)}")
    if different:
        for path in different[:10]:
            print("已保留", path)
        raise ValueError("存在内容不同的本地文件。若要还原，请先自行备份并移开它们。")
    if args.check or not missing:
        return int(bool(missing))
    pack = args.pack / "Voyage.pck" if args.pack.is_dir() else args.pack
    if not pack.is_file() or digest(pack) != PACK_SHA256:
        raise ValueError("请使用完整解压的 R17.2b 发行包，未写入文件。")
    with pack.open("rb") as src:
        for target, pos, size, sha in missing:
            src.seek(pos)
            chunk = src.read(size)
            if len(chunk) != size or hashlib.sha256(chunk).hexdigest() != sha:
                raise ValueError("未通过数据校验 " + target.name)
            target.parent.mkdir(parents=True, exist_ok=True)
            # Stage next to the target. Exclusive installation preserves local edits.
            with tempfile.NamedTemporaryFile(dir=target.parent, suffix=".partial", delete=False) as f:
                tmp = Path(f.name)
                try:
                    f.write(chunk)
                    f.close()
                    if os.name == "nt":
                        tmp.rename(target)
                    else:
                        os.link(tmp, target)
                finally:
                    f.close()
                    tmp.unlink(missing_ok=True)
    print(f"已恢复并核对 {len(missing)} 项，可导入 voyage-catalog/project.godot。")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError) as exc:
        sys.exit(str(exc))
