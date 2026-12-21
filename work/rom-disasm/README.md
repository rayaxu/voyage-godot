# ROM 反汇编（《大航海时代 II》MD 日版）

把 `work/rom-local/Daikoukai Jidai II (Japan).md`（2,097,152 字节，Sega Mega Drive，68000）静态反汇编成
可读的清单，并标出剧本引擎相关的关键例程。

## 怎么跑

```powershell
$py = "C:\Users\rayax\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe"
& $py -m pip install capstone          # 首次需要（5.0.7 实测可用）
& $py work\rom-disasm\disasm.py        # 生成 out/main.asm / symbols.json / text_refs.json
& $py work\rom-disasm\grep_listing.py  # 在清单里按模式检索
```

ROM 需自备并放在 `work/rom-local/`（仓库里没有，见 `.gitignore`）。

## 做法

1. **入口点**：
   - 异常向量表 0x000–0x0FF 里的全部 18 个 ROM 指针（复位点 0x200、中断 0xF80… 等）
   - 全 ROM 扫函数序言 `4E56`/`4E55`（`link a6/a5,#-N`）共 533 处——游戏大量走函数指针表，
     只跟向量会漏掉绝大多数函数
2. **递归下降**：capstone M68K 解码，跟随 `bcc/bra/bsr/jsr/jmp/dbcc` 的目标；
   `jsr/bsr` 目标记为函数入口（`sub_XXXX`），分支目标记为 `loc_XXXX`；
   `jmp`（尤其跳转表）与 `rts/rte/stop` 结束当前直线流程。
3. **输出**：按地址排序的清单（指令 + 标签 + 分支目标注释 + 未分析区间标记），
   以及函数表 `symbols.json` 和文本区引用表 `text_refs.json`。

## 结果

| 项 | 第一轮 | 第二轮（跳转表） | 第三轮（指针表） | 第四轮（间接调用） | 第五轮（空档扫描） |
|---|---:|---:|---:|---:|---:|
| 解码指令 | 62,759 | 67,017 | 72,697 | 86,870 | **138,114** |
| 函数 | 886 | 1,098 | 1,197 | 2,220 | **5,325** |
| 入口点 | 551 | 759 | 843 | 1,878 | **5,024** |
| 跳转表 | 0 | 43 | 43 | 44 | **86** |
| 指针表 | 0 | 0 | 21 张 / 162 指针 | 21 张 / 162 指针 | 21 张 / 162 指针 |
| 已解码字节 | — | 214,010 B | 233,514 B（11.1%） | 283,388 B（13.5%） | **447,028 B（ROM 21.3%）** |
| 代码区 0x200–0x70000 | — | 61.8%* | — | 61.8% | **96.3%** |
| 文本区引用 | 1 处 | 1 处 | 1 处 | 1 处 | **3 处**（`0562D2` / `05643A` / `05661C`） |

第五轮加了**空档重同步扫描**（`sweep.py`）：代码区里没被覆盖的空档，从起点解码，遇 `rts/bra/jmp`
收尾后接着从下一地址开新链，遇不可解码字节前移 2 字节重新对齐；链 ≥3 条指令、以收尾
指令结束或接上已解码代码才收作新入口。迭代到不再冒出新入口为止（上限 40 轮，实际十几轮收敛）。

> 这一步是启发式的：一些 data 区（比如碰巧能解成一串指令的表）也可能被当成代码吞进去，
> 所以 96.3% 是「已解码」，其中混了多少假阳性还没逐一验证。下一轮要把剩下的 15,692 B（32 段）
> 分类（表 / 字符串 / 未达代码），并把 0x070000–0x200000 的非代码区也归好类，出覆盖率报告。

四轮新入口来源：

- **跳转表**（`jump_tables.py`）：扫 `jmp $BASE(pc, dN.w)`，往前找同一张表的 `move.w`
  和 `moveq #k, dN` / `cmp.l` 推表长，推不到就逐项读到偏移失效为止。
- **函数指针表**（`pointer_tables.py`）：找 ROM 里连续的 ≥4 个长指针（全部指向代码区、
  目标处指令是常见函数开头），共 21 张表 162 个指针。
- **间接调用解析**（`resolve_indirect.py` + `disasm.py` 里的回灌）：对每个函数做轻量寄存器
  数据流——`lea xxx(pc),aN` / `movea.l #xxx,aN` 直接定到代码；`movea.l #TBL,aM; …;
  movea.l (aM, dK.w),aN; jsr (aN)` 认出 **32 位指针跳转表**并枚举（37 张、1,262 项）；
  从 RAM 变量取指针的记 via_ram。此时 1,929 个 `jsr/jmp (aN)` 里 1,844 个有了着落
  （1,809 直接 + 35 走表），83 个未解析，2 个空表。
- 校验脚本 `check_rom_facts.py`：对目录项、跳转表、关键指令字节做硬断言（全部通过）。

> 踩坑记录：`text_refs` 过滤一开始只看数值范围，把 `#$F4240`（十进制 1,000,000）当成了
> 文本区地址——它的十六进制正好落在 0x0F0AB4–0x116EBD 内。现在只认 `lea / movea / pea` 的取址。

## 已定位的关键例程

| 地址 | 名字 | 作用 |
|---|---|---|
| `0561FA` | `text_fetch` | 取对白文本：`scenario 下标 $FF8E78` ×4 查 `0x116EF4` 目录 → 基址 + 消息号 → 文本指针 |
| `05649A` | `expand_macros` | 展开文本宏：遇到 `$`（0x24）看下一字节 `n/s/r/d`，对应 `$n` `$s` `$rNN` `$dNN` |
| `0563A0` | `script_read_byte` | 从脚本指针 `$FF8FB0` 读 1 字节并推进 |
| `0563B8` | `script_read_word` | 读 16 位大端操作数 |
| `0563EC` | `script_seek` | 脚本指针复位到块首 `$FF8EF4` + 偏移 `$FFA51C` |
| `05733C` | `script_run` | SNDT 脚本解释器主循环（`C0 <id> / CC <op> / C8 <idx:u16> / C7` 分组） |

### 文本管线（与之前逆向结论吻合，但表长要更正）

```
0x116EF4 指针表（21 项，后跟 0xFFFFFFFF 哨兵，表尾 0x116F48）
  项 0–6   → 7 个 SNDT 脚本块：0x0DA42E / 0x0DD286 / 0x0E1DFC / 0x0E5F2E / 0x0E8606 / 0x0E9A78 / 0x0EB2FA
  项 7–13  → 7 个数据块（0x0EE7EE … 0x0F032E）
  项 14–20 → 7 个对白文本子块：0x0F0AB4 / 0x0F2AB4 / 0x0FCDB0 / 0x104A2E / 0x108FF4 / 0x10B682 / 0x10E8BA
             （合起来覆盖 0x0F0AB4–0x116EF4，共 158,662 B）
```

`script_run` 开头 `05734E: move.w #$E, $ff8e78.l` 把**文本段号**置成 0xE，
于是 `text_fetch` 查到的基址就是 `0x0F0AB4`（对白区起点）。
之前说的「0x116EF4 是 7 个 SNDT 块的目录」不完整：它是 21 项的表，前 7 项是脚本块。

## 反编译出来的伪代码（仅骨架，逐条对照清单写）

### `text_fetch`（0x0561FA）

```c
void text_fetch(arg) {                    // arg = $a(a6)
    setup_ui(...);                        // jsr 0x25A48 / 0x7BB8 / 0x7BEE / 0x7B54
    u16 idx  = arg;
    u16 off  = be16(offset_table[$FFA464] + idx * 2);   // 消息偏移表（每项 16 位）
    u32 base = directory[0x116EF4][$FF8E78];            // 文本段号，0xE → 0x0F0AB4
    text_ptr = base + off;                              // 写进 (a4)，交给调用方
    ...
}
```

`$FFA464` 指向的是**消息偏移表**（每项一个 16 位大端偏移）；
`$FF8E78` 是文本段号，`0x116EF4 + 段号*4` 取段基址。`script_run` 默认把它设成 0xE，
查到 `0x0F0AB4`，正是对白文本区的起点。

### `expand_macros`（0x05649A）

```c
char *expand(char *src) {              // 输入在 a4，输出写 $FF74CC 的缓冲区（a3）
    while (*src) {
        if (!is_special(*src)) { *dst++ = *src++; continue; }
        if (*src != '$')       { *dst++ = *src++; continue; }
        src++;
        switch (*src++) {
        case 'n':  copy_str(native_ptr(0x00));  break;   // {玩家名}
        case 's':  copy_str(native_ptr(0x04));  break;   // {称呼}（姓氏）
        case 'r':  copy_str(native_names[parse2()]); break;  // {名称N}
        case 'd':  copy_str(number_to_text(native_names[parse2()])); break; // {数值N}
        }
    }
}
```

`parse2()` 读两位 ASCII 数字（`- '$'*...` 减 0x30）；名称表指针数组在 `$FFA524`。
`$n`/`$s` 的字符串来自 `$FF8AE0` 指向的当前人物记录的前两个长指针。
（`$dNN` 先取表项再过 `sub_05645C`，推测是数字→文字；这一点尚未逐条确认。）

### `script_run`（0x05733C）

```c
int script_run(u8 sel_a, u8 sel_b, ...) {
    ...
    loop:
      a = script_read_byte();        // 0x0563A0
      b = script_read_byte();
      off = script_read_word();      // 0x0563B8
      if (a == 0xFF) return 0;
      if ((a == sel_a || (sel_a >= 0x82 && a == 0xA3)) &&
          (b == sel_b || b == 0xFF)) {
          g_offset += off;           // $FFA51C
          script_seek();             // 0x0563EC：$FF8FB0 = $FF8EF4 + $FFA51C
          return 1;
      }
}
```

即每步读「(字节A, 字节B, 16 位偏移)」三元组扫描 SNDT 块，命中选择器
`(sel_a, sel_b)` 时把偏移累加、重定位脚本指针。

## 第六轮：整份 ROM 逐字节分类（coverage.md）

`classify_rom.py` 按优先级给每个字节打类，输出 `coverage.md` / `out/coverage.json`。
`data` 区再按 1KB 窗口细分为 sjis-text / ascii-text / pointer-table / zeros / 0xFF：

| 类别 | 字节 | 占比 |
|---|---:|---:|
| data（图形/表/未细分） | 949,689 | 45.28% |
| code | 441,487 | 21.05% |
| 0xFF（填充） | 321,119 | 15.31% |
| dialogue-text（项 14–20） | 158,662 | 7.57% |
| sndt-script（7 块） | 82,880 | 3.95% |
| sjis-text | 55,296 | 2.64% |
| pointer-table | 36,864 | 1.76% |
| ascii-text | 23,552 | 1.12% |
| gap（代码区未解码） | 16,955 | 0.81% |
| sndt-extra（7 块） | 6,976 | 0.33% |
| zeros | 3,072 | 0.15% |
| header | 512 | 0.02% |
| directory | 88 | 0.00% |

- 代码区（0x200–0x70000）：已解码 441,285 B（**96.3%**），未解码 16,643 B / 153 段。
- **`verify_gaps.py` 在全部空档的每个偶地址穷举解码：0 条可信指令链**（≥5 条指令且以
  `rts/jmp/bra` 收尾或接上已解码代码）→ 剩下的空档可以判定为数据，不是漏掉的代码。
- 0xFF 填充的大块：`0xCA930–0xD0000`(22 KB)、`0x116F48–0x120000`(37 KB)、
  `0x1B53FC–0x1F0000`(240 KB)、`0x1FA3B2–0x200000`(23 KB)；
  ROM 有效数据大约到 `0x1B53FC`，尾段 `0x1F0000–0x1FA3B2` 是一张数据表（0x1F01D8… 长指针表）。
- 目录表定为 **21 项 + 哨兵**（0x116EF4–0x116F48）：项 14–20 是 7 个对白文本子块，合起来 0x0F0AB4–0x116EF4。

> 这一步仍是启发式：`data` 里还没细分成图形/声音/表；空档里有没有真正的代码靠的是
> `verify_gaps.py` 的穷举探测（已 0 命中）。

## 第七轮：间接调用解析策略改进

- 寄存器数据流只对「不是分支目标的函数入口」重置状态（原先对所有入口重置）：
  未解析从 1,401 降到 627。
- 再把**跳转表目标和函数指针表目标**也加入「不重置」集合：3,589 个 `jsr/jmp (aN)` 里
  **3,019 个有了着落**（2,959 直接 + 60 走表），**568 个未解析**（寄存器来自运行时参数/RAM）。
- 57 张 32 位分派表被枚举，共 1,476 项。
- 跨函数参数传播实验（`interproc.py`）：把调用点处寄存器里的代码地址传给被调函数，
  对这批未解析没有帮助（结果不变）——说明它们确实是运行时指针。
- 指令数几乎没变（138,114 → 138,116）：那些目标大多已被空档扫描提前捡到。

## 第八轮：清单里标出数据表

`disasm.py` 现在把三类表也写进 `main.asm`（`tbl_XXXXXX:` 标签 + 注释）：

- 16 位偏移跳转表（`jump table`，注明条目数与推边界的依据）
- 32 位分派表（`dispatch table`，长指针，先列 64 项）
- 函数指针表（`pointer table`）

比如 `tbl_005738` 标成「jump table (16-bit offsets, 4 entries, bound: moveq #3)」，
下面一行给出 4 个目标地址。这样读清单时不用再回头查 `symbols.json`。

`stats.json` 里的 57 张分派表、1,476 项、`symbols.json` 里的 86 张跳转表都能和清单对上。

## 第九轮：导出 Genesis Recomp 配置（`recomp/`）

`export_recomp.py` 把反汇编导出成 **mstan/segagenesisrecomp**（Genesis Recomp 静态重编译框架，
master 2026-12-21 的 `game_config.c` 字段）能吃的形式，产物在 `recomp/`：

| 文件 | 内容 |
|---|---|
| `recomp/symbols.csv` | **对照表**：地址 / 名字 / 类型 / 大小 / 调用者数 / 调用者样本 / 备注，5,489 行 |
| `recomp/annotations_from_disasm.csv` | 上游 `annotations` 格式，5,314 个代码标签 |
| `recomp/game.toml` | `[game]`（`output_prefix = "dkj2"`、`annotations`、`code_addrs_file`、`discovery_files`）+ `[ram_layout]` + `[functions]` |
| `recomp/dkj2.disasm_seeds.toml` | `[functions].extra`：5,314 个函数入口 |
| `recomp/dkj2.disasm_jumptables.toml` | 152 张表：86 `pcrel16` + 57 `abs` 分派表 + 9 `abs` 指针表（21 张里 12 张和分派表基址重合，去重） |
| `recomp/dkj2.disasm_protected.toml` | 155 段 `[[protected_range]]`：头部、代码区 153 段空档、`0x70000–0x1FFFFF` |
| `recomp/code_addrs.txt` | 138,054 个指令起始地址 |
| `recomp/README.md` | 用法、命名约定、已知局限（给 review 的人看） |

导出时把 `0x70000` 以上的 **12 个误扫入口 / 62 条指令**剔除了（prologue 启发式在数据里
命中的假阳性，和 protected_range 冲突）。`tomllib` 解析四个 TOML 全部通过；
**没有**在 GenesisRecomp 里实际编译/运行过（本机无 C 工具链）。

## 还没做的

- **不是“反编译成 C”**：没有类型推断、没有结构体恢复，只有带符号的汇编清单 + 手写骨架。
- **568 个 `jsr/jmp (aN)` 静态不可解**：寄存器来自运行时参数或 RAM 里的函数指针
  （跨函数参数传播实验 `interproc.py` 也没多解出一个）。
- **57 张 32 位分派表只当入口用**，还没写进清单的标签。
- **`data` 45% 未细分**：图形 / 声音 / 表的归类只看粗启发式。
- 交叉引用只做了分支目标，没有「谁往这个 RAM 地址写了值」的数据流。
- 下一步：把分派表写进清单标签、给 `data` 区按 tile 结构/音频块继续细分。

