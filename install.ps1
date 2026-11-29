#Requires -Version 5.1
# PurpleSquared - a LibreWolf/Firefox theme
# Copyright (C) 2026 Ash1421
#
# This program is free software: you can redistribute it and/or modify it under
# the terms of the GNU General Public License as published by the Free Software
# Foundation, either version 3 of the License, or (at your option) any later
# version. It is distributed WITHOUT ANY WARRANTY; without even the implied
# warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
# See <https://www.gnu.org/licenses/> for the full license text.
<#
.SYNOPSIS
    Installs (or removes) the PurpleSquared theme for LibreWolf / Firefox.

.DESCRIPTION
    Copies chrome\userChrome.css and chrome\userContent.css into a browser
    profile, backing up whatever was there first, and makes sure the profile
    has toolkit.legacyUserProfileCustomizations.stylesheets enabled.

    The profile is found through profiles.ini (the [Install...] default, then
    a profile marked Default=1, then *.default-release). Use -ProfilePath to
    target a specific one.

    Can also be run straight from the internet:
        irm https://raw.githubusercontent.com/Ash1421/PurpleSquared.LibreWolf/main/install.ps1 | iex

.PARAMETER ProfilePath
    Profile folder to install into. Accepts a full path or a profile name.

.PARAMETER Force
    Overwrite existing userChrome.css / userContent.css. A backup is still
    written either way.

.PARAMETER Uninstall
    Restore the newest backup (or remove the theme files if there is none).

.PARAMETER BrowserPath
    LibreWolf data folder. Defaults to %APPDATA%\librewolf (or LibreWolf).

.PARAMETER Repo
    owner/repo used to download the CSS when it is not next to this script.

.EXAMPLE
    .\install.ps1

.EXAMPLE
    .\install.ps1 -ProfilePath "$env:APPDATA\librewolf\Profiles\abcd1234.default-release"

.EXAMPLE
    .\install.ps1 -Uninstall
#>
[CmdletBinding()]
param(
    [string]$ProfilePath,
    [string]$BrowserPath,
    [string]$Repo = 'Ash1421/PurpleSquared.LibreWolf',
    [switch]$Force,
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'

$ThemeFiles = @('userChrome.css', 'userContent.css')
$PrefName   = 'toolkit.legacyUserProfileCustomizations.stylesheets'

function Get-ThemeSource([string]$name) {
    if ($PSScriptRoot) {
        $local = Join-Path $PSScriptRoot "chrome\$name"
        if (Test-Path $local) { return $local }
    }
    $dir = Join-Path ([System.IO.Path]::GetTempPath()) 'PurpleSquared'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $dest = Join-Path $dir $name
    $url = "https://raw.githubusercontent.com/$Repo/main/chrome/$name"
    Write-Host "Downloading $url"
    Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing
    return $dest
}

function Find-BrowserDir {
    if ($BrowserPath) {
        if (-not (Test-Path $BrowserPath)) { throw "Browser folder not found: $BrowserPath" }
        return (Resolve-Path $BrowserPath).Path
    }
    foreach ($candidate in @('librewolf', 'LibreWolf')) {
        $p = Join-Path $env:APPDATA $candidate
        if (Test-Path (Join-Path $p 'profiles.ini')) { return $p }
    }
    throw "No LibreWolf/Firefox profile data found in %APPDATA%. Pass -BrowserPath."
}

function Read-ProfilesIni([string]$path) {
    $profiles = @()
    $installDefault = $null
    $section = ''
    $current = $null
    foreach ($line in Get-Content $path) {
        $t = $line.Trim()
        if ($t -match '^\[(.+)\]$') {
            if ($current -and $current.Path) { $profiles += [pscustomobject]$current }
            $section = $Matches[1]
            $current = [pscustomobject]@{ Section = $section; Name = ''; Path = ''; IsRelative = 1; Default = 0 }
            continue
        }
        if ($t -match '^([^=]+)=(.*)$') {
            $k = $Matches[1].Trim(); $v = $Matches[2].Trim()
            switch ($k) {
                'Name'       { $current.Name = $v }
                'Path'       { $current.Path = $v }
                'IsRelative' { $current.IsRelative = [int]$v }
                'Default'    {
                    if ($section -like 'Install*') { $installDefault = $v }
                    else { $current.Default = [int]$v }
                }
            }
        }
    }
    if ($current -and $current.Path) { $profiles += [pscustomobject]$current }
    [pscustomobject]@{ Profiles = $profiles; InstallDefault = $installDefault }
}

function Resolve-Profile([string]$browserDir) {
    $ini = Join-Path $browserDir 'profiles.ini'
    if (-not (Test-Path $ini)) { throw "profiles.ini not found in $browserDir" }

    $data = Read-ProfilesIni $ini
    $resolved = @()
    foreach ($p in $data.Profiles) {
        $full = if ($p.IsRelative) { Join-Path $browserDir ($p.Path -replace '/', '\') } else { $p.Path }
        if (Test-Path $full) { $resolved += [pscustomobject]@{ Name = $p.Name; Path = $full; Default = $p.Default } }
    }
    if (-not $resolved) { throw "No existing profile folders found in $browserDir" }

    if ($data.InstallDefault) {
        $rel = $data.InstallDefault -replace '/', '\'
        $full = Join-Path $browserDir $rel
        $hit = $resolved | Where-Object { $_.Path -eq $full } | Select-Object -First 1
        if ($hit) { return $hit }
    }
    $hit = $resolved | Where-Object { $_.Default -eq 1 } | Select-Object -First 1
    if ($hit) { return $hit }
    $hit = $resolved | Where-Object { $_.Path -like '*.default-release' } | Select-Object -First 1
    if ($hit) { return $hit }
    if ($resolved.Count -eq 1) { return $resolved[0] }

    $names = ($resolved | ForEach-Object { "  $($_.Name) -> $($_.Path)" }) -join "`n"
    throw "Several profiles found; pick one with -ProfilePath:`n$names"
}

function Test-ProfileInUse([string]$profileDir) {
    # parent.lock is held open by the running browser for this profile only,
    # so a second browser instance on another profile does not count.
    $lock = Join-Path $profileDir 'parent.lock'
    if (-not (Test-Path $lock)) { return $false }
    try {
        $fs = [System.IO.File]::Open($lock, 'Open', 'ReadWrite', 'None')
        $fs.Close()
        return $false
    } catch {
        return $true
    }
}

function Enable-StylesheetsPref([string]$profileDir) {
    $prefs = Join-Path $profileDir 'prefs.js'
    $pattern = 'user_pref\("' + [regex]::Escape($PrefName) + '",\s*(true|false)\);'

    if ((Test-Path $prefs) -and -not (Test-ProfileInUse $profileDir)) {
        $text = [System.IO.File]::ReadAllText($prefs)
        if ($text -match $pattern) {
            if ($Matches[1] -eq 'true') { return 'already enabled' }
            $text = [regex]::Replace($text, $pattern, "user_pref(`"$PrefName`", true);")
            [System.IO.File]::WriteAllText($prefs, $text, (New-Object System.Text.UTF8Encoding($false)))
            return 'set in prefs.js'
        }
        $text = $text.TrimEnd() + "`r`nuser_pref(`"$PrefName`", true);`r`n"
        [System.IO.File]::WriteAllText($prefs, $text, (New-Object System.Text.UTF8Encoding($false)))
        return 'added to prefs.js'
    }

    $userJs = Join-Path $profileDir 'user.js'
    $line = "user_pref(`"$PrefName`", true);"
    if ((Test-Path $userJs) -and ((Get-Content $userJs -Raw) -match [regex]::Escape($PrefName))) {
        return 'already enabled (user.js)'
    }
    Add-Content -Path $userJs -Value $line -Encoding UTF8
    return 'written to user.js (close the browser for it to apply)'
}

$browserDir = Find-BrowserDir

if ($ProfilePath) {
    if (Test-Path $ProfilePath) {
        $profileDir = (Resolve-Path $ProfilePath).Path
    } else {
        $match = (Read-ProfilesIni (Join-Path $browserDir 'profiles.ini')).Profiles |
            Where-Object { $_.Name -eq $ProfilePath } | Select-Object -First 1
        if (-not $match) { throw "Profile not found: $ProfilePath" }
        $profileDir = Join-Path $browserDir ($match.Path -replace '/', '\')
    }
} else {
    $profileDir = (Resolve-Profile $browserDir).Path
}

$chromeDir = Join-Path $profileDir 'chrome'
Write-Host "Profile: $profileDir"

if ($Uninstall) {
    $backups = @(Get-ChildItem $chromeDir -Directory -Filter 'backup-*' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending)
    if ($backups.Count -gt 0) {
        $latest = $backups[0]
        foreach ($f in $ThemeFiles) {
            $src = Join-Path $latest.FullName $f
            $dst = Join-Path $chromeDir $f
            if (Test-Path $src) { Copy-Item $src $dst -Force; Write-Host "Restored $f from $($latest.Name)" -ForegroundColor Green }
        }
        Write-Host "Restart the browser to apply."
        return
    }

    $removed = 0
    foreach ($f in $ThemeFiles) {
        $dst = Join-Path $chromeDir $f
        if (-not (Test-Path $dst)) { continue }
        $theme = Get-ThemeSource $f
        if ((Get-FileHash $dst).Hash -eq (Get-FileHash $theme).Hash) {
            Remove-Item $dst -Force
            Write-Host "Removed $f" -ForegroundColor Green
            $removed++
        } else {
            Write-Warning "$f was edited locally, leaving it alone: $dst"
        }
    }
    if ($removed -eq 0) { Write-Host "PurpleSquared is not installed in $chromeDir" -ForegroundColor Yellow }
    Write-Host "Restart the browser to apply."
    return
}

New-Item -ItemType Directory -Path $chromeDir -Force | Out-Null

$sources = @{}
foreach ($f in $ThemeFiles) { $sources[$f] = Get-ThemeSource $f }

$conflicts = @()
foreach ($f in $ThemeFiles) {
    $dst = Join-Path $chromeDir $f
    if ((Test-Path $dst) -and ((Get-FileHash $dst).Hash -ne (Get-FileHash $sources[$f]).Hash)) { $conflicts += $f }
}
if ($conflicts.Count -gt 0 -and -not $Force) {
    Write-Warning "These files already exist and differ from the theme: $($conflicts -join ', ')"
    Write-Host "Re-run with -Force to replace them (a backup is taken first)."
    return
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupDir = Join-Path $chromeDir "backup-$stamp"
$existing = $ThemeFiles | Where-Object { Test-Path (Join-Path $chromeDir $_) }
if ($existing) {
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    foreach ($f in $existing) { Copy-Item (Join-Path $chromeDir $f) (Join-Path $backupDir $f) -Force }
    Write-Host "Backed up existing files -> $backupDir"
}

foreach ($f in $ThemeFiles) {
    Copy-Item $sources[$f] (Join-Path $chromeDir $f) -Force
    Write-Host "Installed $f"
}

$prefResult = Enable-StylesheetsPref $profileDir
Write-Host "Stylesheets pref: $prefResult"

if (Test-ProfileInUse $profileDir) {
    Write-Warning "The browser is running - restart it to see the theme."
} else {
    Write-Host "Start the browser to see the theme." -ForegroundColor Green
}
