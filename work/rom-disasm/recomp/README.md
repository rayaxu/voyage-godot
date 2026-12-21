# 给 Genesis Recomp 的导出（`dkj2`）

由 `work/rom-disasm/export_recomp.py` 生成，目标格式取自
[mstan/segagenesisrecomp](https://github.com/mstan/segagenesisrecomp) 的
`recompiler/src/game_config.c`（master，2026-12-21 取）。

## ROM 身份

| 项 | 值 |
|---|---|
| 文件 | `Daikoukai Jidai II (Japan).md`（日版，不随仓库分发） |
| 大小 | 2,097,152 字节 |
| CRC32 | `E040F0DA` |
| 头部 | `SEGA MEGA DRIVE` |
| 复位 PC / SSP | `0x200` / `0xFFF000` |

## 文件

| 文件 | 内容 |
|---|---|
| `symbols.csv` | **对照表**：`address,name,kind,size_bytes,callers,callers_sample,note` |
| `annotations_from_disasm.csv` | Genesis Recomp 的 `annotations` 格式（`地址,名字`，只含代码标签，5,314 条） |
| `game.toml` | `[game]` + `[ram_layout]` + `[functions]`，指向下面三个 discovery 文件 |
| `dkj2.disasm_seeds.toml` | `[functions].extra`：全部 5,314 个函数入口 |
| `dkj2.disasm_jumptables.toml` | 152 张表：86 张 `pcrel16` + 57 张 `abs` 分派表 + 9 张 `abs` 函数指针表（原始检出 21 张指针表，其中 12 张与分派表基址重合已去重） |
| `dkj2.disasm_protected.toml` | 155 段 `[[protected_range]]`（头部、代码区空档、0x70000 以上） |
| `code_addrs.txt` | 138,054 个指令起始地址（`code_addrs_file`，给边界切分当 gate） |
| `export_manifest.json` | 本次导出的统计（自检用） |

## 统计

- 函数入口 **5,314**（`0x200`–`0x6F69A`；`0x70000` 以上被 prologue 启发式误命中的
  12 个入口 / 62 条指令已剔除，不计入导出）
- 指令数 138,054（代码区）
- 符号行 5,489 行：5,314 function + 86 jump_table + 57 dispatch_table + 9 pointer_table
  + 7 sndt_script + 7 sndt_extra + 7 dialogue_text + header + directory

## 命名约定

| 前缀 | 含义 |
|---|---|
| `sub_XXXXXX` | 函数入口（地址即名字） |
| `tbl_XXXXXX` | 16 位跳转表 / 32 位分派表 / 函数指针表 |
| `sndt_script_N` | 目录项 0–6：7 个 SNDT 剧本块 |
| `sndt_extra_N` | 目录项 7–13 |
| `dialogue_text_N` | 目录项 14–20：对白文本子块（0x0F0AB4 起） |
| `directory` / `header` | 0x116EF4 的 21 项指针表 / ROM 头部 |

目前只有 6 个函数有语义名（人工核对过伪代码的剧本引擎）：

| 地址 | 名字 | 作用 |
|---|---|---|
| `0561FA` | `text_fetch` | 查 0x116EF4 目录取文本指针（0x116EF4 引用在 0562D2/05643A/05661C） |
| `05649A` | `expand_macros` | 展开 `$n/$s/$rNN/$dNN` 文本宏 |
| `0563A0` | `script_read_byte` | 读脚本 1 字节 |
| `0563B8` | `script_read_word` | 读脚本 16 位大端字 |
| `0563EC` | `script_seek` | 模块首 `$FF8EF4` + 偏移 `$FFA51C` 复位脚本指针 |
| `05733C` | `script_run` | SNDT 脚本解释器主循环 |

## 用法

按上游 `docs/GETTING_STARTED.md`：装 MSYS2 MinGW64 GCC/G++ / CMake / Ninja，编好
`GenesisRecomp.exe`，然后（在把工作区指向本目录时）：

```powershell
GenesisRecomp.exe "<your>/Daikoukai Jidai II (Japan).md" --game work/rom-disasm/recomp/game.toml --output-dir build/generated
```

## 已知局限（别当成品用）

1. **没在 GenesisRecomp 里实际跑过**：本机没有 C 工具链，只有 `tomllib` 的语法/结构自检；
   `game_config.c` 的字段名/类型是对照源码写的，没做编译器级验证。
2. **`[ram_layout]` 只有 `initial_ssp = 0xFFF000` 是确定的**（复位向量）；`game_mode`、
   `vint_routine`、`vint_runcount`、`plc_pending`、`vbla_stack`、`intr_stack`、`player_object`、
   `level_modes` 还没反出来，留 0（按上游注释 = 功能关闭）。
3. **568 个 `jsr/jmp (aN)` 是运行时指针**（寄存器来自参数/RAM），静态解析不了；
   没生成 `runtime_exec_file`，只能靠重编译器的解释器兜底。
4. **没有 `blacklist`**：`[functions].extra` 里 5,314 个入口是从「向量 + 序言扫描 +
   跳转表 + 间接调用 + 指针表 + 空档线性扫描」堆出来的，里面可能有内部标签被当成函数入口；
   反过来也可能有漏的入口。
5. **`abs` 表是推断的**：57 张分派表来自「`movea.l #TBL,aM; …; movea.l (aM,dK.w),aN; jsr (aN)`」
   模式，21 张指针表来自「连续 ≥4 个指向代码区的长指针」，没逐条验证运行时怎么索引。
6. **`protected_range` 里的 `0x70000–0x1FFFFF` 按「数据区」一刀切**：这是分类启发式的结果，
   如果那段里真藏着 68K 代码（不是 Z80 驱动），会被保护掉。
7. **`format="abs"` 的 stride 都是 4**：按上游 Sonic 的写法来的；本游戏有没有 stride 2 的
   绝对地址表尚未查证。

## 下一步（给 review 的 Astra）

- 先看 `symbols.csv` 的 `kind/note` 与 `game.toml` 的字段是否符合 `game_config.c` 的预期。
- 想让它真能跑：需要给 `[ram_layout]` 补字段（看 VBlank/主循环代码就能定位），再补
  `runtime_exec_file`（跑一遍模拟器记录执行过的 PC，需要带钩子的模拟器）。
- 想改名字：`disasm.py` 的 `KNOWN` 字典加一条，重跑 `disasm.py` → `export_recomp.py`。
