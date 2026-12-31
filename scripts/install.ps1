param([string]$GameDir)

$ErrorActionPreference = 'Stop'

function Resolve-GameDir([string]$given) {
    if ($given) {
        $given = $given.Trim('"')
        if (Test-Path (Join-Path $given 'Astro\Binaries\Win64\Astro-Win64-Shipping.exe')) {
            return (Resolve-Path $given).Path
        }
    }
    $candidates = @()
    try {
        $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath
        if ($steam) {
            $steam = $steam -replace '/', '\'
            $candidates += (Join-Path $steam 'steamapps\common\ASTRONEER')
            $lf = Join-Path $steam 'steamapps\libraryfolders.vdf'
            if (Test-Path $lf) {
                $txt = Get-Content -Raw -Path $lf
                foreach ($m in [regex]::Matches($txt, '"path"\s*"([^"]+)"')) {
                    $lib = $m.Groups[1].Value -replace '\\\\', '\'
                    $candidates += (Join-Path $lib 'steamapps\common\ASTRONEER')
                }
            }
        }
    } catch { }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path (Join-Path $c 'Astro\Binaries\Win64\Astro-Win64-Shipping.exe'))) {
            return $c
        }
    }
    return $null
}

Write-Host '=== Better Alignment Mod installer ==='

$game = Resolve-GameDir $GameDir
while (-not $game) {
    Write-Host '[!] Astroneer folder not found automatically.'
    $answer = Read-Host 'Please paste the Astroneer folder path (the one containing Astro folder), or press Enter to cancel'
    if ([string]::IsNullOrWhiteSpace($answer)) { Write-Host '[X] Cancelled.'; exit 1 }
    $game = Resolve-GameDir $answer
    if (-not $game) { Write-Host '[!] Invalid path: Astro\Binaries\Win64\Astro-Win64-Shipping.exe not found there.' }
}

$win64 = Join-Path $game 'Astro\Binaries\Win64'
Write-Host "[*] Game folder: $game"

$verFile = Join-Path $game 'build.version'
if (Test-Path $verFile) {
    $ver = (Get-Content -Raw -Path $verFile).Trim()
    Write-Host "[*] Game version: $ver"
    if ($ver -notmatch '^1\.47\.12\.0') {
        Write-Host '[!] This mod was built for Astroneer 1.47.12.0. Installing anyway; the mod self-checks before patching.'
    }
}

$payload = Join-Path $PSScriptRoot '..\payload'
# decode base64-shipped binaries (GitHub-friendly distribution; real files are gitignored-style payloads)
$bins = @(
    @{ b64 = 'dwmapi.dll.b64'; out = 'dwmapi.dll' },
    @{ b64 = 'ue4ss\Mods\BetterAlign\dlls\BetterAlign.dll.b64'; out = 'ue4ss\Mods\BetterAlign\dlls\BetterAlign.dll' },
    @{ b64 = 'ue4ss\UE4SS.dll.b64.part*'; out = 'ue4ss\UE4SS.dll' }
)
foreach ($b in $bins) {
    $outPath = Join-Path $payload $b.out
    if (Test-Path $outPath) { continue }
    $parts = @(Get-ChildItem -Path (Join-Path $payload $b.b64) -ErrorAction SilentlyContinue | Sort-Object Name)
    if ($parts.Count -eq 0) { continue }
    $sb = New-Object System.Text.StringBuilder
    foreach ($p2 in $parts) { [void]$sb.Append([System.IO.File]::ReadAllText($p2.FullName)) }
    [System.IO.File]::WriteAllBytes($outPath, [Convert]::FromBase64String($sb.ToString()))
}

$dwm = Join-Path $win64 'dwmapi.dll'
$ue4ss = Join-Path $win64 'ue4ss'
$ourMod = Join-Path $ue4ss 'Mods\BetterAlign'
$marker = Join-Path $ourMod 'dlls\BetterAlign.dll'
$mode = 'full'

if (Test-Path $marker) {
    $oldMode = 'full'
    $oldInfo = Join-Path $ourMod 'install_info.txt'
    if (Test-Path $oldInfo) {
        $t = [System.IO.File]::ReadAllText($oldInfo)
        if ($t -match 'mode=merged') { $oldMode = 'merged' }
    }
    if ($oldMode -eq 'merged') {
        $mode = 'merged'
        Write-Host '[*] Existing Better Alignment Mod (merged with UE4SS) detected, updating mod files...'
        Remove-Item -Recurse -Force -Path $ourMod
    } else {
        Write-Host '[*] Existing Better Alignment Mod install detected, replacing it...'
        Remove-Item -Recurse -Force -Path $ue4ss -ErrorAction SilentlyContinue
        Remove-Item -Force -Path $dwm -ErrorAction SilentlyContinue
    }
} elseif ((Test-Path $dwm) -or (Test-Path $ue4ss)) {
    if ((Test-Path $ue4ss) -and (Test-Path $dwm)) {
        Write-Host '[*] Existing UE4SS detected. Merging Better Alignment Mod into it (other mods untouched)...'
        $mode = 'merged'
    } else {
        Write-Host '[X] Incomplete or unknown UE4SS / dwmapi.dll already exists in the game folder.'
        Write-Host '    To avoid conflicts the installation was cancelled.'
        exit 1
    }
}

try {
    if ($mode -eq 'full') {
        Copy-Item -Force -Path (Join-Path $payload 'dwmapi.dll') -Destination $dwm
        Copy-Item -Recurse -Force -Path (Join-Path $payload 'ue4ss') -Destination $ue4ss
    } else {
        $modsDir = Join-Path $ue4ss 'Mods'
        if (-not (Test-Path $modsDir)) { New-Item -ItemType Directory -Force -Path $modsDir | Out-Null }
        Copy-Item -Recurse -Force -Path (Join-Path $payload 'ue4ss\Mods\BetterAlign') -Destination $ourMod
    }
} catch {
    Write-Host "[X] Copy failed: $($_.Exception.Message)"
    Write-Host '    Make sure the game is closed, then run install.bat again.'
    exit 1
}

$modsTxt = Join-Path $ue4ss 'Mods\mods.txt'
if ($mode -eq 'merged') {
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    if (Test-Path $modsTxt) {
        $mt = [System.IO.File]::ReadAllText($modsTxt)
        if ($mt -notmatch '(?m)^\s*BetterAlign\s*:\s*1') {
            Copy-Item -Force -Path $modsTxt -Destination (Join-Path $ue4ss 'Mods\mods.txt.BetterAlign.bak') -ErrorAction SilentlyContinue
            [System.IO.File]::AppendAllText($modsTxt, "`r`nBetterAlign : 1`r`n", $utf8)
        }
    } else {
        [System.IO.File]::WriteAllText($modsTxt, "BetterAlign : 1`r`n", $utf8)
    }
}

$dllPath = ($win64 -replace '\\', '/') + '/ue4ss/Mods/BetterAlign/dlls/BetterAlign.dll'
$tplPath = Join-Path $ue4ss 'Mods\BetterAlign\Scripts\main.lua.template'
$luaPath = Join-Path $ue4ss 'Mods\BetterAlign\Scripts\main.lua'
$tpl = [System.IO.File]::ReadAllText($tplPath, [System.Text.Encoding]::UTF8)
$lua = $tpl.Replace('__DLL_PATH__', $dllPath)
[System.IO.File]::WriteAllText($luaPath, $lua, (New-Object System.Text.UTF8Encoding($false)))
Remove-Item -Force -Path $tplPath -ErrorAction SilentlyContinue

# drop an uninstall bat next to the game exe so players can uninstall from there
$gameBat = Join-Path $win64 ([string][char]0x5378 + [char]0x8F7D + ' Better Alignment Mod.bat')
Copy-Item -Force -Path (Join-Path $ourMod 'Scripts\uninstall-game.bat') -Destination $gameBat

$info = @(
    'Better Alignment Mod 1.0',
    "game=$game",
    "mode=$mode",
    "dll=$dllPath"
) -join "`r`n"
[System.IO.File]::WriteAllText((Join-Path $ue4ss 'Mods\BetterAlign\install_info.txt'), $info, (New-Object System.Text.UTF8Encoding($false)))

Write-Host ('[OK] Better Alignment Mod installed (mode=' + $mode + ').')
Write-Host '     Start the game, equip the Alignment Mod on the Terrain Tool and use Flatten.'
Write-Host '     Press F8 in game to toggle the mod on/off.'
exit 0
