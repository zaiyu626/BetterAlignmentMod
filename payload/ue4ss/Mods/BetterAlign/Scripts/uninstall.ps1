param([string]$GameDir)

$ErrorActionPreference = 'Stop'

function Find-Game([string]$given) {
    if ($given) {
        $given = $given.Trim('"')
        if (Test-Path (Join-Path $given 'Astro\Binaries\Win64\Astro-Win64-Shipping.exe')) {
            return (Resolve-Path $given).Path
        }
    }
    $steam = $null
    try { $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath } catch { }
    if (-not $steam) { return $null }
    $steam = $steam -replace '/', '\'
    $dirs = @()
    $dirs += (Join-Path $steam 'steamapps\common\ASTRONEER')
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) {
        $txt = Get-Content -Raw -Path $vdf
        foreach ($m in [regex]::Matches($txt, '"path"\s*"([^"]+)"')) {
            $lib = $m.Groups[1].Value -replace '\\\\', '\'
            $dirs += (Join-Path $lib 'steamapps\common\ASTRONEER')
        }
    }
    foreach ($d in $dirs) {
        if (Test-Path (Join-Path $d 'Astro\Binaries\Win64\Astro-Win64-Shipping.exe')) { return $d }
    }
    return $null
}

Write-Host '=== Better Alignment Mod uninstaller ==='

$game = Find-Game $GameDir
while (-not $game) {
    Write-Host '[!] Astroneer folder not found automatically.'
    $answer = Read-Host 'Paste Astroneer folder path (contains Astro folder), or Enter to cancel'
    if ([string]::IsNullOrWhiteSpace($answer)) { Write-Host '[X] Cancelled.'; exit 1 }
    $game = Find-Game $answer
    if (-not $game) { Write-Host '[!] Invalid path.' }
}

$win64 = Join-Path $game 'Astro\Binaries\Win64'
$dwm = Join-Path $win64 'dwmapi.dll'
$ue4ss = Join-Path $win64 'ue4ss'
$marker = Join-Path $ue4ss 'Mods\BetterAlign\dlls\BetterAlign.dll'

Write-Host "[*] Game folder: $game"

if (-not (Test-Path $marker)) {
    Write-Host '[i] Better Alignment Mod is not installed in this folder. Nothing to remove.'
    exit 0
}

$mode = 'full'
$infoFile = Join-Path $ue4ss 'Mods\BetterAlign\install_info.txt'
if (Test-Path $infoFile) {
    $t = [System.IO.File]::ReadAllText($infoFile)
    if ($t -match 'mode=merged') { $mode = 'merged' }
}
Write-Host "[*] Install mode: $mode"

try {
    if ($mode -eq 'merged') {
        Remove-Item -Recurse -Force -Path (Join-Path $ue4ss 'Mods\BetterAlign')
        $modsTxt = Join-Path $ue4ss 'Mods\mods.txt'
        $bak = Join-Path $ue4ss 'Mods\mods.txt.BetterAlign.bak'
        if (Test-Path $bak) {
            Move-Item -Force -Path $bak -Destination $modsTxt
        } elseif (Test-Path $modsTxt) {
            $mt = [System.IO.File]::ReadAllText($modsTxt)
            $mt = [regex]::Replace($mt, '(?m)^\s*BetterAlign\s*:\s*1\s*\r?\n?', '')
            [System.IO.File]::WriteAllText($modsTxt, $mt, (New-Object System.Text.UTF8Encoding($false)))
        }
    } else {
        if (Test-Path $ue4ss) { Remove-Item -Recurse -Force -Path $ue4ss }
        if (Test-Path $dwm) { Remove-Item -Force -Path $dwm }
        $logicMods = Join-Path $game 'Astro\Content\Paks\LogicMods'
        if (Test-Path $logicMods) {
            $left = @(Get-ChildItem -Force -Path $logicMods -ErrorAction SilentlyContinue)
            if ($left.Count -eq 0) { Remove-Item -Force -Path $logicMods }
        }
    }
} catch {
    Write-Host "[X] Remove failed: $($_.Exception.Message)"
    Write-Host '    Close the game, wait a few seconds, then run uninstall.bat again.'
    exit 1
}

if (Test-Path $marker) {
    Write-Host '[X] Some files could not be removed. Close the game and retry.'
    exit 1
}
# remove the uninstall bat that was dropped next to the game exe
$gameBat = Join-Path $win64 ([string][char]0x5378 + [char]0x8F7D + ' Better Alignment Mod.bat')
if (Test-Path $gameBat) { Remove-Item -Force -Path $gameBat }

Write-Host '[OK] Better Alignment Mod uninstalled. Game folder is back to clean state.'
exit 0
