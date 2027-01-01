# R17.2b 资源与本地复测

[项目首页](../../README.md) · [导出 Windows 版](../../CONTRIBUTING.md#导出-windows-版) · [本版两卷下载](https://github.com/rayaxu/voyage-godot/releases/tag/R17.2b)

## 恢复画面数据

在仓库根目录执行以下命令。Python 3.11 起只需要标准库。把引号内的路径改成 **R17.2b** 完整解压后的游戏目录。

```powershell
python .\work\hd-r172b\restore_hd.py "D:\Games\Voyage-R17.2b-Win64"
python .\work\hd-r172b\restore_hd.py --check
```

发行包内的 `Voyage.pck` 同时存放项目所需的高清图集与动效数据。工具只接受此版文件，先校验整个包的 SHA-256，再按 [hd_files.tsv](hd_files.tsv) 逐项验证和恢复。表中各列依次为 SHA-256、文件偏移、长度和相对路径。2,020 份图集放到 `voyage-catalog/hd/gpu`，18 份配套数据放到 `voyage-catalog/hd/media`。这些大文件已列入 Git 忽略规则，个人改图后请自己另作备份。工程不需要 ROM。

若校验出现差异，先检查 PCK 版本和下载是否完整。工具跳过匹配文件，不覆盖本地修改。中途退出可以重新执行。游戏程序可以直接使用发行包，无需运行脚本。

## 复查界面

本目录中的 `r173_*.gd` 为本次新增的 18 个测试脚本。`samples` 是练习进度与规则样例，`sheets173` 为四份旧版测试数据，`presets` 为可选的开局参数。下例用 Windows 发行版隔离复查同档界面、长船名、旧档、分舰队、八个开局和剧情目标。每个脚本单独启动临时进程。测试结束保留日志。

```powershell
$exe = 'D:\Games\Voyage-R17.2b-Win64\Voyage.exe'
$here = (Resolve-Path .\work\hd-r172b).Path
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('voyage-isolation-' + [guid]::NewGuid())
foreach ($case in 'pair','max','compat','ops','eight','leads') {
    $folder = Join-Path $tempRoot $case
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $exe
    $start.WorkingDirectory = Split-Path -Parent $exe
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    foreach ($key in 'APPDATA','LOCALAPPDATA','USERPROFILE','TEMP','TMP') {
        $start.EnvironmentVariables[$key] = $folder
    }
    $start.Arguments = '--headless --audio-driver Dummy --log-file "{0}\run.log" --script "{1}\r173_{2}.gd" -- "{1}" demo_' -f $folder,$here,$case
    $run = [Diagnostics.Process]::Start($start)
    $run.WaitForExit()
    if ($run.ExitCode -ne 0) { throw "Check $folder\run.log" }
}
Write-Output $tempRoot
```

测试路径需要带有 `isolation`，脚本会核对保存目录。图形复查可用 Godot 4.5.2 的 `--main-pack` 指向发行版资源包，在本目录预建 `screens` 后去掉 `--headless`。以 `pixel_` 开头的参数代替 `demo_` 可测像素模式。请保留数据副本，避免把测试产物放进正常存档目录。

## 本次验证范围

- GitHub 两卷在新目录解压，217 个文件按打包清单逐项复核。上面的六个用例在解压出的程序上合计 1,422 次断言通过，覆盖范围与下列交付前复测有重合。
- 本地交付包进行了 36 次程序测试、1 次读档对照、13 次高清和 2 次像素显示检查，共 5,671 次自动断言。包括 30 支分舰队、24 字船名、拨款与归队、柜台返回和四份旧档。
- 原六位主角的 222 个剧情阶段用于复核日志目标。另查八位船长开局。输入通过引擎事件模拟，未接实体手柄。本轮没有重新跑完八条主线。
- 从公开的 R34 程序另行生成八位船长的开局记录，分别试读、另存并比对备份。请保留自己的原档。
