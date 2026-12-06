<#
.SYNOPSIS
  윈도우의 게임 폴더와 세이브(AppData, Saved Games, 문서, 레지스트리)를 맥 tequila로 옮길 "전송 폴더"를 만든다.

.DESCRIPTION
  게임 폴더를 지정하면 그 게임의 세이브 위치를 찾아 함께 담는다. AppData 전체를 담지는 않는다
  (브라우저·메신저 로그인 정보 같은 게임과 무관한 데이터가 섞여 있기 때문).

  세이브를 찾는 방법:
    Unity    <게임>_Data\app.info 의 회사/제품 이름 → AppData\LocalLow\<회사>\<제품>, 레지스트리 HKCU\Software\<회사>\<제품>
    Ren'Py   game\options.rpy 의 config.save_directory → AppData\Roaming\RenPy\<이름>
    Unreal   <프로젝트>\Binaries\Win64 → AppData\Local\<프로젝트>\Saved
    그 외    AppData(Roaming/Local/LocalLow), Saved Games, 문서(My Games 포함)에서
             게임 폴더·실행 파일·제품 이름과 같은 이름의 폴더, 같은 이름의 레지스트리 키
  RPG Maker·울프RPG처럼 게임 폴더 안에 저장하는 게임은 게임 폴더째로 옮겨진다.

  맥에서: tequila import <전송 폴더> --bottle <보틀>

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\tequila-export.ps1 -Games "D:\Games\RJ01234567","D:\Games\Sampler" -Out E:\tequila-transfer

.EXAMPLE
  # D:\Games 아래 폴더를 모두 게임으로 보고, 먼저 무엇을 담을지만 본다
  powershell -ExecutionPolicy Bypass -File .\tequila-export.ps1 -GamesRoot D:\Games -Out E:\tequila-transfer -DryRun

.EXAMPLE
  # 게임 파일은 이미 옮겼고 세이브만 다시 담는다. 자동으로 못 찾은 세이브 폴더는 -Extra 로 추가
  powershell -ExecutionPolicy Bypass -File .\tequila-export.ps1 -Games D:\Games\Foo -Out E:\t -NoGameFiles -Extra "$env:APPDATA\FooSoft"
#>
[CmdletBinding()]
param(
    # 게임 폴더 (여러 개는 쉼표로)
    [string[]]$Games = @(),
    # 이 폴더 바로 아래의 폴더를 모두 게임으로 본다
    [string]$GamesRoot,
    # 전송 폴더 (외장 드라이브 등). 없으면 만든다
    [Parameter(Mandatory = $true)][string]$Out,
    # 자동으로 못 찾은 세이브 폴더 (사용자 폴더 아래: AppData, Saved Games, 문서)
    [string[]]$Extra = @(),
    # 게임 파일은 빼고 세이브·레지스트리만
    [switch]$NoGameFiles,
    # 복사하지 않고 무엇을 담을지만 출력
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$FormatVersion = 1

# ---------------------------------------------------------------- 사용자 폴더

$UserProfileDir = $env:USERPROFILE
if (-not $UserProfileDir) { $UserProfileDir = $HOME }

function Join-IfSet([string]$base, [string]$child) {
    if ($base) { return (Join-Path $base $child) }
    return $null
}

# 문서 폴더: 윈도우에서는 실제 위치(OneDrive로 옮겨진 경우 포함), 그 밖(맥 pwsh 테스트)에서는 사용자 폴더\Documents
$OnWindows = $env:OS -eq 'Windows_NT'
$DocumentsDir = if ($OnWindows) { [Environment]::GetFolderPath('MyDocuments') } else { Join-IfSet $UserProfileDir 'Documents' }

# 맥 쪽 ~/games/saves/<보틀>/ 아래 이름(profilePath 앞부분)과 윈도우 실제 위치
$ProfileRoots = @(@(
    @{ Prefix = 'AppData/Roaming';  Path = $env:APPDATA },
    @{ Prefix = 'AppData/LocalLow'; Path = (Join-IfSet $UserProfileDir 'AppData\LocalLow') },
    @{ Prefix = 'AppData/Local';    Path = $env:LOCALAPPDATA },
    @{ Prefix = 'Saved Games';      Path = (Join-IfSet $UserProfileDir 'Saved Games') },
    @{ Prefix = 'Documents';        Path = $DocumentsDir }
) | Where-Object { $_.Path -and (Test-Path -LiteralPath $_.Path -PathType Container) })

# 이름 비교용: 소문자, 글자·숫자만
function Normalize([string]$s) {
    if (-not $s) { return '' }
    return ($s.ToLowerInvariant() -replace '[^\p{L}\p{Nd}]', '')
}

# 너무 흔해서 세이브 폴더 이름 비교에 쓰면 안 되는 이름
$GenericNames = @('game', 'games', 'rmmzgame', 'rmmvgame', 'nw', 'nwjs', 'electron', 'app', 'player', 'launcher',
    'setup', 'config', 'configuration', 'settings', 'setting', 'options', 'option', 'windows', 'win64', 'win32', 'x64', 'x86',
    'data', 'save', 'saves', 'savedata', 'bin', 'unity', 'unitycrashhandler64', 'unitycrashhandler32', 'unins000', 'readme',
    'manual', 'update', 'updater', 'uninstall', 'crash', 'crashreporter', 'log', 'logs', 'cache', 'temp', 'tmp', 'user',
    'userdata', 'default', 'profile', 'local', 'roaming', 'system', 'common', 'shared', 'resources', 'plugins', 'tools',
    'www', 'steam', 'portable', 'patch', 'mod', 'mods', 'tool', 'editor', 'server', 'client', 'helper', 'service')

# 사용자 폴더 아래 경로 → profilePath (AppData/LocalLow/회사/게임). 밖이면 $null
function Get-ProfilePath([string]$full) {
    $full = $full.TrimEnd('\', '/')
    foreach ($root in $ProfileRoots) {
        $base = $root.Path.TrimEnd('\', '/')
        if ($full.Equals($base, [StringComparison]::OrdinalIgnoreCase)) { return $null }
        if ($full.StartsWith($base + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
            $rest = $full.Substring($base.Length + 1) -replace '[\\/]', '/'
            return "$($root.Prefix)/$rest"
        }
    }
    return $null
}

function Get-FolderBytes([string]$path) {
    $sum = (Get-ChildItem -LiteralPath $path -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
    if ($sum) { return [int64]$sum }
    return [int64]0
}

function Format-Bytes([int64]$n) {
    if ($n -ge 1GB) { return ('{0:N1} GB' -f ($n / 1GB)) }
    if ($n -ge 1MB) { return ('{0:N1} MB' -f ($n / 1MB)) }
    if ($n -ge 1KB) { return ('{0:N0} KB' -f ($n / 1KB)) }
    return "$n B"
}

# ---------------------------------------------------------------- 게임 분석

$ExcludedExePrefixes = @('unitycrashhandler', 'unins', 'vcredist', 'vc_redist', 'dxsetup', 'dotnetfx', 'oalinst',
    'physx', 'ue4prereqsetup', 'ueprereqsetup', 'crashpad_handler', 'crashreportclient', 'notification_helper',
    'python', 'pythonw', 'zsync', 'nwjc')

function Get-ExeNames([string]$dir) {
    Get-ChildItem -LiteralPath $dir -Filter '*.exe' -Recurse -Depth 3 -File -ErrorAction SilentlyContinue |
        ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_.Name) } |
        Where-Object {
            $n = $_.ToLowerInvariant()
            -not ($ExcludedExePrefixes | Where-Object { $n.StartsWith($_) })
        } | Select-Object -Unique
}

function Add-Save($game, [string]$path, [string]$reason) {
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { return }
    $profilePath = Get-ProfilePath $path
    if (-not $profilePath) { return }
    foreach ($s in $game.Saves) {
        # 이미 담은 폴더 안쪽이면 건너뛴다
        if ($profilePath -eq $s.ProfilePath -or $profilePath.StartsWith($s.ProfilePath + '/')) { return }
    }
    # 이미 담은 폴더를 품는 상위 폴더면 그것들을 이 폴더로 대신한다
    $inner = @($game.Saves | Where-Object { $_.ProfilePath.StartsWith($profilePath + '/') })
    foreach ($s in $inner) { $game.Saves.Remove($s) | Out-Null }
    $game.Saves.Add([ordered]@{ ProfilePath = $profilePath; Source = $path; Reason = $reason; Package = $null }) | Out-Null
}

$HasRegistry = Test-Path 'HKCU:\Software'
$SystemVendors = @('classes', 'microsoft', 'wine', 'policies', 'wow6432node', 'clients', 'registeredapplications',
    'google', 'mozilla', 'apple inc.', 'apple computer, inc.', 'intel', 'nvidia corporation', 'amd', 'realtek', 'valve')

function Add-RegistryKey($game, [string]$key, [string]$reason) {
    # $key: Software\회사\제품 (HKCU 기준)
    if (-not $HasRegistry) { return }
    if (-not (Test-Path -LiteralPath "HKCU:\$key")) { return }
    foreach ($r in $game.Registry) {
        if ($key -eq $r.Key -or $key.StartsWith($r.Key + '\')) { return }
    }
    $game.Registry.Add([ordered]@{ Key = $key; Reason = $reason; File = $null }) | Out-Null
}

# 게임 폴더 안에서 실제 게임이 있는 폴더 (DLsite 압축처럼 한두 단계 안쪽에 있는 경우)
function Get-MainDir([string]$dir) {
    $cur = $dir
    for ($i = 0; $i -lt 2; $i++) {
        if (Get-ChildItem -LiteralPath $cur -Filter '*.exe' -File -ErrorAction SilentlyContinue | Select-Object -First 1) { break }
        $subs = @(Get-ChildItem -LiteralPath $cur -Directory -ErrorAction SilentlyContinue)
        if ($subs.Count -ne 1) { break }
        $cur = $subs[0].FullName
    }
    return $cur
}

# 게임 폴더 안의 세이브 (RPG Maker MV/MZ www/save·save, 울프 Save, VX Ace/XP/2000 세이브 파일 등). 게임 폴더 기준 상대 경로
$GameSaveDirNames = @('save', 'saves', 'savedata', 'save_data', 'savefile', 'savefiles')
$GameSaveFilePatterns = @('Save*.rvdata2', 'Save*.rvdata', 'Save*.rxdata', 'Save*.lsd', '*.rpgsave', '*.rmmzsave')
function Get-GameFolderSaves([string]$dir) {
    $base = $dir.TrimEnd('\', '/')
    $found = New-Object System.Collections.Generic.List[object]
    $dirs = @(Get-ChildItem -LiteralPath $dir -Directory -Recurse -Depth 4 -Force -ErrorAction SilentlyContinue |
        Where-Object { $GameSaveDirNames -contains $_.Name.ToLowerInvariant() } | Sort-Object { $_.FullName.Length })
    foreach ($d in $dirs) {
        $rel = $d.FullName.Substring($base.Length + 1) -replace '[\\/]', '/'
        if ($found | Where-Object { $rel.StartsWith($_.Path + '/') }) { continue }
        if (-not (Get-ChildItem -LiteralPath $d.FullName -File -Recurse -Force -ErrorAction SilentlyContinue | Select-Object -First 1)) { continue }
        $found.Add([ordered]@{ Path = $rel; Source = $d.FullName; IsFile = $false; Package = $null }) | Out-Null
    }
    foreach ($pattern in $GameSaveFilePatterns) {
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter $pattern -File -Recurse -Depth 3 -Force -ErrorAction SilentlyContinue)) {
            $rel = $f.FullName.Substring($base.Length + 1) -replace '[\\/]', '/'
            if ($found | Where-Object { $rel.StartsWith($_.Path + '/') -or $rel -eq $_.Path }) { continue }
            $found.Add([ordered]@{ Path = $rel; Source = $f.FullName; IsFile = $true; Package = $null }) | Out-Null
        }
    }
    return ,$found
}

function Get-GameInfo([string]$dir) {
    $name = Split-Path $dir -Leaf
    $game = [ordered]@{
        Name      = $name
        Title     = $name
        Engine    = 'unknown'
        Source    = $dir
        # 강한 이름(게임 폴더·제목·제품·프로젝트)과 약한 이름(exe 파일 이름)
        Tokens    = New-Object System.Collections.Generic.List[string]
        WeakTokens = New-Object System.Collections.Generic.List[string]
        Saves     = New-Object System.Collections.Generic.List[object]
        Registry  = New-Object System.Collections.Generic.List[object]
        GameSaves = $null
    }
    $game.Tokens.Add($name) | Out-Null
    $main = Get-MainDir $dir
    if ($main -ne $dir) { $game.Tokens.Add((Split-Path $main -Leaf)) | Out-Null }

    # Unity
    $appInfo = Get-ChildItem -LiteralPath $dir -Filter 'app.info' -Recurse -Depth 4 -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -like '*_Data' } | Select-Object -First 1
    if ($appInfo) {
        $lines = @(Get-Content -LiteralPath $appInfo.FullName -Encoding UTF8)
        if ($lines.Count -ge 2 -and $lines[0].Trim() -and $lines[1].Trim()) {
            $company = $lines[0].Trim()
            $product = $lines[1].Trim()
            $game.Engine = 'unity'
            $game.Title = $product
            $game.Tokens.Add($product) | Out-Null
            $why = "Unity app.info ($company / $product)"
            foreach ($root in @($ProfileRoots | Where-Object { $_.Prefix -like 'AppData/*' })) {
                Add-Save $game (Join-Path (Join-Path $root.Path $company) $product) $why
            }
            Add-RegistryKey $game "Software\$company\$product" $why
        }
    }

    # Ren'Py
    if ((Test-Path -LiteralPath (Join-Path $main 'renpy') -PathType Container) -and $env:APPDATA) {
        $game.Engine = 'renpy'
        $options = Join-Path $main 'game\options.rpy'
        if (Test-Path -LiteralPath $options) {
            $m = Select-String -LiteralPath $options -Pattern 'config\.save_directory\s*=\s*["'']([^"'']+)["'']' | Select-Object -First 1
            if ($m) {
                $saveName = $m.Matches[0].Groups[1].Value
                $game.Tokens.Add($saveName) | Out-Null
                Add-Save $game (Join-Path (Join-Path $env:APPDATA 'RenPy') $saveName) "Ren'Py config.save_directory"
            }
        }
    }

    # Unreal
    if ((Test-Path -LiteralPath (Join-Path $main 'Engine') -PathType Container) -and $env:LOCALAPPDATA) {
        Get-ChildItem -LiteralPath $main -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -ne 'Engine' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'Binaries\Win64')) } |
            ForEach-Object {
                $game.Engine = 'unreal'
                $game.Tokens.Add($_.Name) | Out-Null
                Add-Save $game (Join-Path (Join-Path $env:LOCALAPPDATA $_.Name) 'Saved') "Unreal ($($_.Name))"
            }
    }

    # RPG Maker MV/MZ, NW.js, Electron 게임의 package.json
    $pkg = Join-Path $main 'package.json'
    if (Test-Path -LiteralPath $pkg) {
        try {
            $json = Get-Content -LiteralPath $pkg -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($json.name) { $game.Tokens.Add([string]$json.name) | Out-Null }
        } catch { }
        if ($game.Engine -eq 'unknown') {
            if (Test-Path -LiteralPath (Join-Path $main 'www') -PathType Container) { $game.Engine = 'rpgmaker-mv' }
            elseif (Test-Path -LiteralPath (Join-Path $main 'js\rmmz_core.js')) { $game.Engine = 'rpgmaker-mz' }
            else { $game.Engine = 'nwjs' }
        }
    }
    if ($game.Engine -eq 'unknown') {
        if (Test-Path -LiteralPath (Join-Path $main 'Game.rgss3a')) { $game.Engine = 'rpgmaker-vxace' }
        elseif (Test-Path -LiteralPath (Join-Path $main 'Data.wolf')) { $game.Engine = 'wolfrpg' }
        elseif (Test-Path -LiteralPath (Join-Path $main 'Data') -PathType Container) {
            if (Get-ChildItem -LiteralPath (Join-Path $main 'Data') -Filter '*.wolf' -ErrorAction SilentlyContinue | Select-Object -First 1) { $game.Engine = 'wolfrpg' }
        }
    }

    foreach ($exe in @(Get-ExeNames $dir)) { $game.WeakTokens.Add($exe) | Out-Null }

    $game.GameSaves = Get-GameFolderSaves $dir

    # 이름이 같은 폴더·레지스트리 키 찾기.
    # 강한 이름은 AppData\<이름>, AppData\<회사>\<이름> 둘 다, 약한 이름(exe)은 AppData\<이름>만 (흔한 이름 오인 방지)
    $strong = @($game.Tokens | ForEach-Object { Normalize $_ } | Where-Object { $_.Length -ge 3 -and $GenericNames -notcontains $_ } | Select-Object -Unique)
    $weak = @($game.WeakTokens | ForEach-Object { Normalize $_ } | Where-Object { $_.Length -ge 5 -and $GenericNames -notcontains $_ } | Select-Object -Unique)
    $top = @($strong + $weak | Select-Object -Unique)
    if ($top.Count -gt 0) {
        foreach ($root in $ProfileRoots) {
            foreach ($d1 in @(Get-ChildItem -LiteralPath $root.Path -Directory -Force -ErrorAction SilentlyContinue)) {
                if ($top -contains (Normalize $d1.Name)) {
                    Add-Save $game $d1.FullName "이름 일치 ($($d1.Name))"
                    continue
                }
                if ($strong.Count -eq 0) { continue }
                foreach ($d2 in @(Get-ChildItem -LiteralPath $d1.FullName -Directory -Force -ErrorAction SilentlyContinue)) {
                    if ($strong -contains (Normalize $d2.Name)) {
                        Add-Save $game $d2.FullName "이름 일치 ($($d1.Name)\$($d2.Name))"
                    }
                }
            }
        }
        if ($HasRegistry) {
            foreach ($vendor in @(Get-ChildItem -LiteralPath 'HKCU:\Software' -ErrorAction SilentlyContinue)) {
                $v = $vendor.PSChildName
                if ($SystemVendors -contains $v.ToLowerInvariant()) { continue }
                if ($top -contains (Normalize $v)) {
                    Add-RegistryKey $game "Software\$v" "이름 일치 ($v)"
                    continue
                }
                if ($strong.Count -eq 0) { continue }
                foreach ($sub in @(Get-ChildItem -LiteralPath $vendor.PSPath -ErrorAction SilentlyContinue)) {
                    if ($strong -contains (Normalize $sub.PSChildName)) {
                        Add-RegistryKey $game "Software\$v\$($sub.PSChildName)" "이름 일치 ($v\$($sub.PSChildName))"
                    }
                }
            }
        }
    }
    return $game
}

# ---------------------------------------------------------------- 복사

function Copy-Tree([string]$src, [string]$dst) {
    New-Item -ItemType Directory -Force -Path $dst | Out-Null
    if (Get-Command robocopy -ErrorAction SilentlyContinue) {
        & robocopy $src $dst /E /COPY:DAT /DCOPY:T /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "복사 실패 (robocopy 종료 코드 $LASTEXITCODE): $src" }
        $global:LASTEXITCODE = 0
    } else {
        Get-ChildItem -LiteralPath $src -Force | Copy-Item -Destination $dst -Recurse -Force
    }
}

# 전송 폴더 안에서 쓸 이름: 윈도우·맥 둘 다에서 문제없게
function Get-SafeName([string]$name) {
    $safe = ($name -replace '[<>:"/\\|?*]', '_').Trim().TrimEnd('.')
    if (-not $safe) { $safe = 'game' }
    return $safe
}

# ---------------------------------------------------------------- 실행

$gameDirs = New-Object System.Collections.Generic.List[string]
foreach ($g in $Games) {
    if (-not (Test-Path -LiteralPath $g -PathType Container)) { throw "게임 폴더가 없습니다: $g" }
    $gameDirs.Add((Resolve-Path -LiteralPath $g).ProviderPath) | Out-Null
}
if ($GamesRoot) {
    if (-not (Test-Path -LiteralPath $GamesRoot -PathType Container)) { throw "폴더가 없습니다: $GamesRoot" }
    Get-ChildItem -LiteralPath $GamesRoot -Directory | ForEach-Object { $gameDirs.Add($_.FullName) | Out-Null }
}
if ($gameDirs.Count -eq 0 -and $Extra.Count -eq 0) { throw '-Games, -GamesRoot, -Extra 중 하나는 지정하세요' }

$outFull = [IO.Path]::GetFullPath($Out)
foreach ($d in $gameDirs) {
    if ($outFull.StartsWith($d.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw "전송 폴더가 게임 폴더 안에 있습니다: $outFull"
    }
}

Write-Host "사용자 폴더: $UserProfileDir"
if (-not $HasRegistry) { Write-Warning '레지스트리를 읽을 수 없어 레지스트리 세이브는 건너뜁니다' }

$usedNames = @{}
$manifestGames = New-Object System.Collections.Generic.List[object]
$totalBytes = [int64]0

$gameIndex = 0
foreach ($dir in $gameDirs) {
    $info = Get-GameInfo $dir
    $safe = Get-SafeName $info.Name
    $unique = $safe; $n = 2
    while ($usedNames.ContainsKey($unique.ToLowerInvariant())) { $unique = "$safe ($n)"; $n++ }
    $usedNames[$unique.ToLowerInvariant()] = $true
    # 세이브·레지스트리는 영문 번호 이름으로 담는다 (구글 드라이브 등이 ' 같은 문자를 바꿔도 깨지지 않게)
    $gameIndex++
    $gid = 'g{0:D2}' -f $gameIndex

    $gameBytes = if ($NoGameFiles) { [int64]0 } else { Get-FolderBytes $dir }
    $totalBytes += $gameBytes
    Write-Host ''
    Write-Host "== $($info.Title)  [$($info.Engine)]" -ForegroundColor Cyan
    Write-Host "   게임 폴더: $dir$(if ($NoGameFiles) { ' (복사 안 함)' } else { "  ($(Format-Bytes $gameBytes))" })"

    $saves = New-Object System.Collections.Generic.List[object]
    $k = 1
    foreach ($s in $info.Saves) {
        $bytes = Get-FolderBytes $s.Source
        $totalBytes += $bytes
        Write-Host "   세이브: $($s.Source)  ($(Format-Bytes $bytes)) — $($s.Reason)"
        $s.Package = "saves/$gid-$k"
        $saves.Add([ordered]@{ profilePath = $s.ProfilePath; package = $s.Package; reason = $s.Reason; bytes = $bytes }) | Out-Null
        $k++
    }
    $gameSaves = New-Object System.Collections.Generic.List[object]
    $k = 1
    foreach ($g in $info.GameSaves) {
        $bytes = if ($g.IsFile) { [int64](Get-Item -LiteralPath $g.Source).Length } else { Get-FolderBytes $g.Source }
        if ($NoGameFiles) { $totalBytes += $bytes }
        Write-Host "   게임 폴더 안 세이브: $($g.Path)  ($(Format-Bytes $bytes))"
        $g.Package = "gamesaves/$gid-$k"
        $gameSaves.Add([ordered]@{ path = $g.Path; package = $g.Package; isFile = [bool]$g.IsFile; bytes = $bytes }) | Out-Null
        $k++
    }
    $registry = New-Object System.Collections.Generic.List[object]
    $i = 1
    foreach ($r in $info.Registry) {
        Write-Host "   레지스트리: HKCU\$($r.Key) — $($r.Reason)"
        $r.File = "registry/$gid-$i.reg"
        $registry.Add([ordered]@{ key = "HKCU\$($r.Key)"; file = $r.File; reason = $r.Reason }) | Out-Null
        $i++
    }
    if ($saves.Count -eq 0 -and $registry.Count -eq 0 -and $gameSaves.Count -eq 0) {
        Write-Host '   (세이브를 찾지 못함 — 아직 플레이하지 않았거나 알 수 없는 위치. 알면 -Extra로 추가)' -ForegroundColor DarkGray
    }

    $manifestGames.Add([ordered]@{
        name       = $unique
        title      = $info.Title
        engine     = $info.Engine
        folder     = $(if ($NoGameFiles) { $null } else { "games/$unique" })
        sourcePath = $dir
        saves      = $saves.ToArray()
        gameSaves  = $gameSaves.ToArray()
        registry   = $registry.ToArray()
    }) | Out-Null

    if (-not $DryRun) {
        if (-not $NoGameFiles) {
            Write-Host '   게임 폴더 복사 중…'
            Copy-Tree $dir (Join-Path $outFull "games\$unique")
        }
        foreach ($s in $info.Saves) {
            Copy-Tree $s.Source (Join-Path $outFull ($s.Package -replace '/', '\'))
        }
        foreach ($g in $info.GameSaves) {
            $target = Join-Path $outFull ($g.Package -replace '/', '\')
            if ($g.IsFile) {
                New-Item -ItemType Directory -Force -Path (Split-Path $target -Parent) | Out-Null
                Copy-Item -LiteralPath $g.Source -Destination $target -Force
            } else {
                Copy-Tree $g.Source $target
            }
        }
        foreach ($r in $info.Registry) {
            $regDir = Join-Path $outFull 'registry'
            New-Item -ItemType Directory -Force -Path $regDir | Out-Null
            & reg.exe export "HKCU\$($r.Key)" (Join-Path $outFull ($r.File -replace '/', '\')) /y | Out-Null
            if ($LASTEXITCODE -ne 0) { Write-Warning "레지스트리 내보내기 실패: HKCU\$($r.Key)" }
        }
    }
}

$extraSaves = New-Object System.Collections.Generic.List[object]
foreach ($e in $Extra) {
    if (-not (Test-Path -LiteralPath $e -PathType Container)) { throw "폴더가 없습니다: $e" }
    $full = (Resolve-Path -LiteralPath $e).ProviderPath
    $profilePath = Get-ProfilePath $full
    if (-not $profilePath) { throw "-Extra는 사용자 폴더의 AppData, Saved Games, 문서 아래여야 합니다: $full" }
    $bytes = Get-FolderBytes $full
    $totalBytes += $bytes
    Write-Host "추가 세이브: $full  ($(Format-Bytes $bytes))"
    $extraPackage = 'saves/extra-{0}' -f ($extraSaves.Count + 1)
    $extraSaves.Add([ordered]@{ profilePath = $profilePath; package = $extraPackage; reason = '-Extra'; bytes = $bytes }) | Out-Null
    if (-not $DryRun) { Copy-Tree $full (Join-Path $outFull ($extraPackage -replace '/', '\')) }
}

Write-Host ''
Write-Host "합계: $(Format-Bytes $totalBytes)"
if ($DryRun) {
    Write-Host '(-DryRun: 복사하지 않았습니다)'
    return
}

$manifest = [ordered]@{
    format     = 'tequila-transfer'
    version    = $FormatVersion
    createdAt  = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    games      = $manifestGames.ToArray()
    extraSaves = $extraSaves.ToArray()
}
New-Item -ItemType Directory -Force -Path $outFull | Out-Null
$json = $manifest | ConvertTo-Json -Depth 8
[IO.File]::WriteAllText((Join-Path $outFull 'manifest.json'), $json, (New-Object Text.UTF8Encoding $false))

Write-Host "전송 폴더를 만들었습니다: $outFull" -ForegroundColor Green
Write-Host '이 폴더를 맥으로 옮긴 뒤:  tequila import <전송 폴더> --bottle <보틀>'
