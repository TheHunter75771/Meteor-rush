<#
    Meteor Rush: one-click setup and launch (Windows).

    Run it by double-clicking start.cmd in the repo folder. Safe to run every time:
    anything already installed is skipped.

      1. Installs Rokit (the tool manager) if it is missing.
      2. Installs the pinned tools (Rojo, Wally, StyLua, Selene, luau-lsp).
      3. Downloads packages (ProfileStore) with Wally.
      4. Installs the Rojo plugin into Roblox Studio.
      0. Checks you are on 'main' with the latest code (offers to switch and pull).
      5. First run only: builds MeteorRush.rbxl so you can publish it.
      6. Opens Roblox Studio. After the first publish, you open the PUBLISHED
         game (local files can't use DataStores, so saves wouldn't work).
      7. Starts the Rojo server. Keep this window open while you work.

    You still click Plugins > Rojo > Connect in Studio. Until it says Connected,
    Studio runs whatever old code the place had.
#>

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # makes downloads much faster in Windows PowerShell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$RokitVersion = "1.2.0"
$Repo = Split-Path -Parent $PSScriptRoot
$PlaceFile = Join-Path $Repo "MeteorRush.rbxl"
$RokitBin = Join-Path $HOME ".rokit\bin"

function Step($text) { Write-Host "`n==> $text" -ForegroundColor Cyan }

function Invoke-Checked {
    param([string]$Exe, [string[]]$Arguments)
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "'$Exe $($Arguments -join ' ')' failed (exit code $LASTEXITCODE)."
    }
}

function Find-Studio {
    $roots = @("$env:LOCALAPPDATA\Roblox\Versions", "${env:ProgramFiles(x86)}\Roblox\Versions", "$env:ProgramFiles\Roblox\Versions")
    foreach ($root in $roots) {
        if (Test-Path $root) {
            $exe = Get-ChildItem -Path $root -Filter "RobloxStudioBeta.exe" -Recurse -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($exe) { return $exe.FullName }
        }
    }
    return $null
}

function Find-Git {
    $cmd = Get-Command git -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    # GitHub Desktop ships its own copy of Git.
    $desktop = Get-ChildItem -Path "$env:LOCALAPPDATA\GitHubDesktop" -Filter "git.exe" -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -like "*\cmd\git.exe" } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($desktop) { return $desktop.FullName }
    return $null
}

function Confirm-Yes($question) {
    $answer = Read-Host "$question (y/n)"
    return $answer -match "^(y|yes)$"
}

# Makes sure you are testing the latest code on main. Never fatal: if Git is
# missing or something fails, it warns and carries on.
function Test-LatestCode {
    $git = Find-Git
    if (-not $git) {
        Write-Host "Git not found, skipping the branch check. In GitHub Desktop, make sure you're on 'main' and click Pull." -ForegroundColor Yellow
        return
    }
    try {
        $branch = (& $git rev-parse --abbrev-ref HEAD).Trim()
        if ($branch -ne "main") {
            Write-Host "You are on branch '$branch', not 'main'." -ForegroundColor Yellow
            Write-Host "That's fine when testing a pull request. Otherwise you may be missing merged work."
            if (Confirm-Yes "Switch to 'main' and get the latest code now?") {
                & $git checkout main
                if ($LASTEXITCODE -ne 0) {
                    Write-Host "Couldn't switch (you may have unsaved changes). Use GitHub Desktop to switch to main." -ForegroundColor Yellow
                    return
                }
                $branch = "main"
            } else {
                return
            }
        }
        & $git fetch --quiet origin $branch
        $behind = [int]((& $git rev-list --count "HEAD..origin/$branch").Trim())
        if ($behind -gt 0) {
            Write-Host "Your copy of '$branch' is $behind commit(s) behind GitHub." -ForegroundColor Yellow
            if (Confirm-Yes "Download the latest code now?") {
                & $git pull --ff-only origin $branch
                if ($LASTEXITCODE -ne 0) {
                    Write-Host "Pull failed. Use GitHub Desktop: Fetch origin, then Pull origin." -ForegroundColor Yellow
                }
            }
        } else {
            Write-Host "On '$branch' and up to date with GitHub."
        }
    } catch {
        Write-Host "Branch check skipped: $_" -ForegroundColor Yellow
    }
}

try {
    Set-Location $Repo
    Write-Host "Meteor Rush setup ($Repo)" -ForegroundColor Yellow

    # 0. Latest code ----------------------------------------------------------
    Step "Checking you have the latest code"
    Test-LatestCode

    # 1. Rokit ------------------------------------------------------------
    Step "Checking Rokit"
    $env:Path = "$RokitBin;$env:Path"   # so this window finds Rokit right after installing it
    if (-not (Get-Command rokit -ErrorAction SilentlyContinue)) {
        Write-Host "Rokit not found. Installing Rokit $RokitVersion..."
        $tmp = Join-Path $env:TEMP "rokit-install"
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        $zip = Join-Path $tmp "rokit.zip"
        $url = "https://github.com/rojo-rbx/rokit/releases/download/v$RokitVersion/rokit-$RokitVersion-windows-x86_64.zip"
        Invoke-WebRequest -Uri $url -OutFile $zip
        Expand-Archive -Path $zip -DestinationPath $tmp -Force
        Invoke-Checked (Join-Path $tmp "rokit.exe") @("self-install")
        Remove-Item -Recurse -Force $tmp
    } else {
        Write-Host "Rokit is installed."
    }

    # 2. Tools --------------------------------------------------------------
    Step "Installing project tools (rokit.toml)"
    Invoke-Checked "rokit" @("install", "--no-trust-check")

    # 3. Packages -----------------------------------------------------------
    Step "Downloading packages (wally install)"
    Invoke-Checked "wally" @("install")

    # 4. Rojo plugin ----------------------------------------------------------
    Step "Installing the Rojo plugin into Studio"
    Invoke-Checked "rojo" @("plugin", "install")

    # 5. Place file (first run only) -----------------------------------------
    # MeteorRush.rbxl is only a starting point for publishing. Local place files
    # can't use DataStores, so after the first publish you work in the
    # PUBLISHED place and Rojo syncs the code into it.
    $firstRun = -not (Test-Path $PlaceFile)
    if ($firstRun) {
        Step "Building MeteorRush.rbxl (first run only, used once to publish)"
        Invoke-Checked "rojo" @("build", "default.project.json", "-o", $PlaceFile)
    }

    # 6. Studio ---------------------------------------------------------------
    Step "Opening Roblox Studio"
    $studio = Find-Studio
    if ($firstRun) {
        if ($studio) {
            Start-Process -FilePath $studio -ArgumentList "`"$PlaceFile`""
        } else {
            Start-Process -FilePath $PlaceFile
        }
        Write-Host ""
        Write-Host "FIRST TIME ONLY, do these in Studio once it opens:" -ForegroundColor Yellow
        Write-Host "  a. File > Publish to Roblox  (new experience named 'Meteor Rush')"
        Write-Host "  b. Home > Game Settings > Security > turn ON 'Enable Studio Access to API Services' > Save"
        Write-Host "  c. Game Settings > Places > (your place) > Edit > Max Players = 6 > Save"
        Write-Host "  d. Close Studio. From now on, run start.cmd and open the PUBLISHED game (see below)."
    } else {
        if ($studio) {
            Start-Process -FilePath $studio
        } else {
            Write-Host "Could not find Roblox Studio automatically. Please open it yourself." -ForegroundColor Yellow
        }
        Write-Host ""
        Write-Host "In Studio, open your PUBLISHED 'Meteor Rush' (Home screen > Recent, or My Games)." -ForegroundColor Yellow
        Write-Host "Do NOT open MeteorRush.rbxl: it is an old local copy, and saves don't work in local files."
        Write-Host "(Never published? Open MeteorRush.rbxl once and do File > Publish to Roblox.)"
    }

    Write-Host ""
    Write-Host "==================================================================" -ForegroundColor Green
    Write-Host "  EVERY TIME: in Studio click  Plugins > Rojo > Connect" -ForegroundColor Green
    Write-Host "  Until Rojo says 'Connected', Studio runs OLD code." -ForegroundColor Green
    Write-Host "  Then press Play (F5). The Output should say:" -ForegroundColor Green
    Write-Host "    'Roblox API services available - data will be saved'" -ForegroundColor Green
    Write-Host "==================================================================" -ForegroundColor Green
    Write-Host "Keep this window open. Close it (or press Ctrl+C) when you are done."

    # 7. Rojo server ------------------------------------------------------------
    Step "Starting Rojo server"
    Invoke-Checked "rojo" @("serve", "default.project.json")
}
catch {
    Write-Host "`nSetup stopped: $_" -ForegroundColor Red
    Write-Host "Copy the red text above and send it to Claude if you get stuck."
    exit 1
}
