# Installe ou retire le mod ForzaVICE dans le lanceur Tequila / VISE.
# Ne touche ni au jeu ni aux sauvegardes. Aucune app compagnon requise.
#   installer.ps1 [-Retirer] [-Lanceur <dossier>] [-Jeu <dossier>]
#                 [-InstallVise] [-EnableOverlay] [-InstallMnk] [-InstallVfs]
param(
    [switch]$Retirer,
    [string]$Lanceur,
    [string]$Jeu,
    [switch]$InstallVise,
    [switch]$EnableOverlay,
    [switch]$InstallMnk,
    [switch]$InstallVfs
)

$ErrorActionPreference = 'Stop'

function Dire([string]$fr, [string]$en) {
    if ((Get-UICulture).TwoLetterISOLanguageName -eq 'fr') { $fr } else { $en }
}

function Normalize-PathSafe([string]$p) {
    if ([string]::IsNullOrWhiteSpace($p)) { return '' }
    return $p.Trim().TrimEnd('\', '/')
}

function Is-GameDir([string]$dir) {
    $d = Normalize-PathSafe $dir
    if (-not $d -or -not (Test-Path -LiteralPath $d -PathType Container)) { return $false }
    if (Test-Path -LiteralPath (Join-Path $d 'data\ttdb') -PathType Container) { return $true }
    if (Test-Path -LiteralPath (Join-Path $d 'game_scarlett_master.exe') -PathType Leaf) { return $true }
    return $false
}

function Has-ViseCore([string]$engineDir) {
    $d = Normalize-PathSafe $engineDir
    if (-not $d) { return $false }
    return (Test-Path -LiteralPath (Join-Path $d 'vise_core.dll') -PathType Leaf) -and
           (Test-Path -LiteralPath (Join-Path $d 'plugins\vise-luau.asi') -PathType Leaf)
}

function Test-ViseOverlayEnabled([string]$iniPath) {
    if (-not (Test-Path -LiteralPath $iniPath -PathType Leaf)) { return $false }
    $inVise = $false
    foreach ($raw in (Get-Content -LiteralPath $iniPath -Encoding UTF8)) {
        $line = $raw.Trim().TrimStart([char]0xFEFF)
        if (-not $line -or $line.StartsWith(';') -or $line.StartsWith('#')) { continue }
        if ($line -match '^\[([^\]]+)\]$') {
            $inVise = ($Matches[1].Trim().ToLowerInvariant() -eq 'vise')
            continue
        }
        if ($inVise -and $line -match '^enable_overlay\s*=\s*(.+)$') {
            $val = $Matches[1].Split(';')[0].Split('#')[0].Trim().ToLowerInvariant()
            return ($val -eq 'true' -or $val -eq '1' -or $val -eq 'yes')
        }
    }
    return $false
}

function Set-ViseOverlayEnabled([string]$iniPath) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    if (-not (Test-Path -LiteralPath $iniPath -PathType Leaf)) {
        $defaultIni = @(
            '[vise]'
            'enable_overlay = true'
            'tick_hz = 60'
            'game_tick = frame'
            'log_level = info'
            'enable_luau_watch = true'
            ''
            '[luau]'
            'max_scripts = 64'
        ) -join "`r`n"
        [System.IO.File]::WriteAllText($iniPath, $defaultIni + "`r`n", $utf8NoBom)
        return
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($l in (Get-Content -LiteralPath $iniPath -Encoding UTF8)) { $lines.Add($l) }
    $inVise = $false
    $viseIdx = -1
    $keyIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $t = $lines[$i].Trim().TrimStart([char]0xFEFF)
        if (-not $t -or $t.StartsWith(';') -or $t.StartsWith('#')) { continue }
        if ($t -match '^\[([^\]]+)\]$') {
            if ($Matches[1].Trim().ToLowerInvariant() -eq 'vise') {
                $inVise = $true
                if ($viseIdx -lt 0) { $viseIdx = $i }
            } else {
                $inVise = $false
            }
            continue
        }
        if ($inVise -and $t -match '^enable_overlay\s*=') {
            $keyIdx = $i
            break
        }
    }
    if ($keyIdx -ge 0) {
        $lines[$keyIdx] = 'enable_overlay = true'
    } elseif ($viseIdx -ge 0) {
        $lines.Insert($viseIdx + 1, 'enable_overlay = true')
    } else {
        $lines.Insert(0, '')
        $lines.Insert(0, 'enable_overlay = true')
        $lines.Insert(0, '[vise]')
    }
    [System.IO.File]::WriteAllText($iniPath, (($lines -join "`r`n") + "`r`n"), $utf8NoBom)
}

function Find-LauncherDir($cfgObj) {
    # 1. launcher-config.json -> paths.larpExe
    if ($cfgObj -and $cfgObj.paths -and $cfgObj.paths.larpExe) {
        $cand = Normalize-PathSafe (Split-Path -Parent ([string]$cfgObj.paths.larpExe))
        if ($cand -and (Test-Path -LiteralPath (Join-Path $cand 'tequila.exe') -PathType Leaf)) { return $cand }
    }
    # 2. Registry Uninstall entries
    foreach ($root in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*')) {
        $items = Get-ItemProperty -Path $root -ErrorAction SilentlyContinue
        foreach ($it in $items) {
            $loc = Normalize-PathSafe ([string]$it.InstallLocation)
            if ($loc -and (Test-Path -LiteralPath (Join-Path $loc 'tequila.exe') -PathType Leaf)) { return $loc }
        }
    }
    # 3. Shallow disk scan (depth 2)
    foreach ($drv in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
        $r = $drv.Root
        if (-not (Test-Path -LiteralPath $r)) { continue }
        $lvl1 = Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch '^\$' -and $_.Name -notin @('Windows','ProgramData','System Volume Information','Recovery','PerfLogs') }
        foreach ($d1 in $lvl1) {
            if (Test-Path -LiteralPath (Join-Path $d1.FullName 'tequila.exe') -PathType Leaf) { return $d1.FullName }
            $lvl2 = Get-ChildItem -LiteralPath $d1.FullName -Directory -ErrorAction SilentlyContinue
            foreach ($d2 in $lvl2) {
                if (Test-Path -LiteralPath (Join-Path $d2.FullName 'tequila.exe') -PathType Leaf) { return $d2.FullName }
            }
        }
    }
    return ''
}

function Find-GameDir([string]$launcherDir, $cfgObj, [string]$overrideJeu) {
    if ($overrideJeu) {
        $g = Normalize-PathSafe $overrideJeu
        if ($g) { return $g }
    }
    foreach ($gdFile in @((Join-Path $launcherDir 'game-dir.txt'), (Join-Path $launcherDir 'native\game-dir.txt'))) {
        if (Test-Path -LiteralPath $gdFile -PathType Leaf) {
            $txt = Normalize-PathSafe (Get-Content -LiteralPath $gdFile -Raw -Encoding UTF8)
            if (Is-GameDir $txt) { return $txt }
        }
    }
    if ($cfgObj -and $cfgObj.paths -and $cfgObj.paths.gameDir) {
        $cfgG = Normalize-PathSafe ([string]$cfgObj.paths.gameDir)
        if (Is-GameDir $cfgG) { return $cfgG }
    }
    if (Is-GameDir $launcherDir) { return $launcherDir }
    return ''
}

function Test-GameRunning([string]$launcherDir) {
    $norm = (Normalize-PathSafe $launcherDir).ToLowerInvariant()
    $procs = Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match '^tequila'
    }
    foreach ($p in $procs) {
        if ($p.ProcessName -match 'launcher') { continue }
        $path = $null
        try { $path = $p.Path } catch {}
        if (-not $path) { return $true }
        if ($norm -and $path.ToLowerInvariant().StartsWith($norm)) { return $true }
    }
    return $false
}

function Install-ViseBundle([string]$srcDeps, [string]$targetDir, [bool]$withCore, [bool]$withMnk, [bool]$withVfs) {
    if (-not (Test-Path -LiteralPath $srcDeps -PathType Container)) {
        throw (Dire "Dossier des dépendances VISE introuvable : $srcDeps. Utilisez ForzaVICE-Setup-v2.0.0.exe." "Bundled VISE dependencies not found at: $srcDeps. Use ForzaVICE-Setup-v2.0.0.exe.")
    }
    if ($withCore) {
        foreach ($f in @('xinput1_4.dll', 'vise_core.dll', 'ViceHook.dll', 'vise-bundle.json')) {
            $sf = Join-Path $srcDeps $f
            if (Test-Path -LiteralPath $sf -PathType Leaf) {
                Copy-Item -LiteralPath $sf -Destination (Join-Path $targetDir $f) -Force
            }
        }
        $vhIniSrc = Join-Path $srcDeps 'ViceHook.ini'
        $vhIniDst = Join-Path $targetDir 'ViceHook.ini'
        if ((Test-Path -LiteralPath $vhIniSrc -PathType Leaf) -and -not (Test-Path -LiteralPath $vhIniDst -PathType Leaf)) {
            Copy-Item -LiteralPath $vhIniSrc -Destination $vhIniDst
        }
        $pluginsDst = Join-Path $targetDir 'plugins'
        New-Item -ItemType Directory -Force $pluginsDst | Out-Null
        $luauSrc = Join-Path $srcDeps 'plugins\vise-luau.asi'
        if (Test-Path -LiteralPath $luauSrc -PathType Leaf) {
            Copy-Item -LiteralPath $luauSrc -Destination (Join-Path $pluginsDst 'vise-luau.asi') -Force
        }
        foreach ($sub in @('profiles', 'scripts\lib')) {
            $sDir = Join-Path $srcDeps $sub
            if (Test-Path -LiteralPath $sDir -PathType Container) {
                $dDir = Join-Path $targetDir $sub
                New-Item -ItemType Directory -Force $dDir | Out-Null
                Copy-Item -Path (Join-Path $sDir '*') -Destination $dDir -Recurse -Force
            }
        }
    }
    if ($withMnk) {
        $src = Join-Path $srcDeps 'plugins\vise-mnk.asi'
        if (Test-Path -LiteralPath $src -PathType Leaf) {
            New-Item -ItemType Directory -Force (Join-Path $targetDir 'plugins') | Out-Null
            Copy-Item -LiteralPath $src -Destination (Join-Path $targetDir 'plugins\vise-mnk.asi') -Force
        }
    }
    if ($withVfs) {
        $src = Join-Path $srcDeps 'plugins\vise-vfs.asi'
        if (Test-Path -LiteralPath $src -PathType Leaf) {
            New-Item -ItemType Directory -Force (Join-Path $targetDir 'plugins') | Out-Null
            Copy-Item -LiteralPath $src -Destination (Join-Path $targetDir 'plugins\vise-vfs.asi') -Force
        }
    }
}

try {
    $config = Join-Path $env:APPDATA 'app.tequila.launcher\launcher-config.json'
    $cfgObj = $null
    if (Test-Path -LiteralPath $config -PathType Leaf) {
        try { $cfgObj = Get-Content -LiteralPath $config -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
    }

    if (-not $Lanceur) {
        $Lanceur = Find-LauncherDir $cfgObj
        if (-not $Lanceur) {
            throw (Dire "Lanceur Tequila introuvable. Passez -Lanceur <dossier> ou ouvrez le lanceur une fois." "Tequila launcher not found. Pass -Lanceur <folder> or open the launcher once.")
        }
    } else {
        $Lanceur = Normalize-PathSafe $Lanceur
        $leaf = (Split-Path -Leaf $Lanceur).ToLowerInvariant()
        if ($leaf -in @('packages', 'plugins', 'mods', 'scripts')) { $Lanceur = Split-Path -Parent $Lanceur }
        elseif ($leaf -eq 'native' -and (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $Lanceur) 'tequila.exe'))) {
            $Lanceur = Split-Path -Parent $Lanceur
        }
    }

    $nativeDir = Join-Path $Lanceur 'native'
    $hasNativeFolder = Test-Path -LiteralPath $nativeDir -PathType Container
    $hasClassicVise = Has-ViseCore $Lanceur
    $hasNativeVise = $hasNativeFolder -and (Has-ViseCore $nativeDir)
    $hasOverlayClassic = Test-ViseOverlayEnabled (Join-Path $Lanceur 'vise.ini')
    $hasOverlayNative = $hasNativeFolder -and (Test-ViseOverlayEnabled (Join-Path $nativeDir 'vise.ini'))
    $hasOverlay = ($hasClassicVise -and $hasOverlayClassic) -or ($hasNativeVise -and $hasOverlayNative) -or ($hasOverlayClassic -or $hasOverlayNative)
    $hasMnk = (Test-Path -LiteralPath (Join-Path $Lanceur 'plugins\vise-mnk.asi')) -or ($hasNativeFolder -and (Test-Path -LiteralPath (Join-Path $nativeDir 'plugins\vise-mnk.asi')))
    $hasVfs = (Test-Path -LiteralPath (Join-Path $Lanceur 'plugins\vise-vfs.asi')) -or ($hasNativeFolder -and (Test-Path -LiteralPath (Join-Path $nativeDir 'plugins\vise-vfs.asi')))
    $gameDir = Find-GameDir $Lanceur $cfgObj $Jeu
    $gameValid = Is-GameDir $gameDir

    # Clear status report for Launcher, Game zone & Dependencies
    Write-Host ("=== ForzaVICE ===")
    Write-Host ((Dire "Lanceur : " "Launcher: ") + $Lanceur)
    if ($gameValid) {
        Write-Host ((Dire "Zone du jeu : " "Game dir: ") + $gameDir + " [OK]")
    } elseif ($gameDir) {
        Write-Host ((Dire "Zone du jeu : " "Game dir: ") + $gameDir + (Dire " [INCOMPLET - data\ttdb introuvable]" " [INCOMPLETE - data\ttdb missing]"))
    } else {
        Write-Host (Dire "Zone du jeu : [NON DÉTECTÉE]" "Game dir: [NOT DETECTED]")
    }
    $stVise = if ($hasClassicVise -or $hasNativeVise) { Dire "[PRÉSENT]" "[PRESENT]" } else { Dire "[MANQUANT]" "[MISSING]" }
    $stOv   = if ($hasOverlay) { Dire "[ACTIVÉ]" "[ENABLED]" } else { Dire "[INACTIF / MANQUANT]" "[DISABLED / MISSING]" }
    $stMnk  = if ($hasMnk) { Dire "[PRÉSENT]" "[PRESENT]" } else { Dire "[ABSENT - optionnel]" "[ABSENT - optional]" }
    $stVfs  = if ($hasVfs) { Dire "[PRÉSENT]" "[PRESENT]" } else { Dire "[ABSENT - optionnel]" "[ABSENT - optional]" }
    Write-Host ("  VISE Runtime & Luau      : $stVise")
    Write-Host ("  VISE Overlay HUD         : $stOv")
    Write-Host ("  VISE Clavier/Souris (mnk): $stMnk")
    Write-Host ("  VISE VFS (vfs)           : $stVfs")

    if (-not (Test-Path -LiteralPath (Join-Path $Lanceur 'tequila.exe') -PathType Leaf)) {
        throw (Dire "Pas de tequila.exe dans « $Lanceur »." "No tequila.exe in `"$Lanceur`".")
    }
    if (Test-GameRunning $Lanceur) {
        throw (Dire "Le jeu tourne. Fermez-le, puis recommencez." "The game is running. Close it, then try again.")
    }

    $depsSrc = Join-Path $PSScriptRoot '_deps_vise'
    if (-not $Retirer) {
        # Optional dependency installation if explicitly requested
        $targetsForDeps = @()
        if ($hasNativeFolder -and ($hasNativeVise -or -not $hasClassicVise)) { $targetsForDeps += $nativeDir }
        if ($hasClassicVise -or -not $hasNativeFolder) { $targetsForDeps += $Lanceur }
        if ($InstallVise -or $InstallMnk -or $InstallVfs) {
            foreach ($td in ($targetsForDeps | Select-Object -Unique)) {
                Install-ViseBundle $depsSrc $td ([bool]$InstallVise) ([bool]$InstallMnk) ([bool]$InstallVfs)
                Write-Host ((Dire "Dépendances VISE mises à jour dans : " "VISE dependencies updated in: ") + $td)
            }
            $hasClassicVise = Has-ViseCore $Lanceur
            $hasNativeVise = $hasNativeFolder -and (Has-ViseCore $nativeDir)
        }
        if ($EnableOverlay) {
            foreach ($td in ($targetsForDeps | Select-Object -Unique)) {
                $iniP = Join-Path $td 'vise.ini'
                Set-ViseOverlayEnabled $iniP
                Write-Host ((Dire "Overlay activé dans : " "Overlay enabled in: ") + $iniP)
            }
        }
    }

    $moteurs = @()
    if ($hasClassicVise) { $moteurs += $Lanceur }
    if ($hasNativeVise)  { $moteurs += $nativeDir }
    if (-not $moteurs) {
        if ($Retirer) {
            Write-Host (Dire "Aucun moteur VISE trouvé : rien à retirer." "No VISE engine found: nothing to remove.")
            exit 0
        }
        throw (Dire "VISE n'est pas installé dans « $Lanceur ». Utilisez ForzaVICE-Setup-v2.0.0.exe ou passez -InstallVise." "VISE is not installed in `"$Lanceur`". Use ForzaVICE-Setup-v2.0.0.exe or pass -InstallVise.")
    }

    $places = @($moteurs | ForEach-Object { Join-Path $_ 'packages\forzavice' })
    # Validate before touching anything
    foreach ($la in $places) {
        if (-not (Test-Path -LiteralPath $la)) { continue }
        $fiche = Join-Path $la 'vise.mod.json'
        $valid = $false
        if (Test-Path -LiteralPath $fiche -PathType Leaf) {
            try { $valid = ((Get-Content -LiteralPath $fiche -Raw -Encoding UTF8 | ConvertFrom-Json).id -eq 'forzavice') } catch {}
        }
        if (-not $valid) {
            throw (Dire "« $la » n'est pas ForzaVICE. Rien n'a été changé." "`"$la`" is not ForzaVICE. Nothing was changed.")
        }
    }

    $modSrc = Join-Path $PSScriptRoot 'mod\forzavice'
    if (-not $Retirer -and -not (Test-Path -LiteralPath (Join-Path $modSrc 'vise.mod.json') -PathType Leaf)) {
        throw (Dire "Sources du mod introuvables dans « $modSrc »." "Mod files not found in `"$modSrc`".")
    }

    foreach ($la in $places) {
        if (Test-Path -LiteralPath $la) { Remove-Item -LiteralPath $la -Recurse -Force }
        if ($Retirer) {
            Write-Host ((Dire "Retiré : " "Removed: ") + $la)
            continue
        }
        New-Item -ItemType Directory -Force (Split-Path -Parent $la) | Out-Null
        Copy-Item -LiteralPath $modSrc -Destination $la -Recurse
        Write-Host ((Dire "Installé : " "Installed: ") + $la)
    }

    # Write game-dir.txt ONLY if missing and gameDir is valid & distinct from launcher dir
    if (-not $Retirer -and $gameValid -and -not (Is-GameDir $Lanceur)) {
        $gdFile = Join-Path $Lanceur 'game-dir.txt'
        if (-not (Test-Path -LiteralPath $gdFile -PathType Leaf)) {
            [System.IO.File]::WriteAllText($gdFile, $gameDir, (New-Object System.Text.UTF8Encoding($false)))
            Write-Host ((Dire "Zone du jeu enregistrée : " "Saved game dir: ") + $gdFile)
        }
    }

    if ($Retirer) {
        Write-Host (Dire "ForzaVICE retiré. VISE et vos autres mods n'ont pas été touchés." "ForzaVICE removed. VISE and your other mods were untouched.")
    } else {
        Write-Host (Dire "C'est prêt ! Lancez le jeu avec JOUER : O (ON/OFF, reconfigurable), téléphone en jeu -> appli Horizon." "Ready! Start the game with PLAY: O (ON/OFF, rebindable), in-game phone -> Horizon app.")
    }
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    exit 1
}
