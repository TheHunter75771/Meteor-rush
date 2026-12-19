<#
    Meteor Rush: one-click setup and launch (Windows).

    Run it by double-clicking start.cmd in the repo folder. Safe to run every time:
    anything already installed is skipped.

      1. Installs Rokit (the tool manager) if it is missing.
      2. Installs the pinned tools (Rojo, Wally, StyLua, Selene, luau-lsp).
      3. Downloads packages (ProfileStore) with Wally.
      4. Installs the Rojo plugin into Roblox Studio.
      5. Builds MeteorRush.rbxl the first time only (never overwrites it).
      6. Opens MeteorRush.rbxl in Roblox Studio.
      7. Starts the Rojo server. Keep this window open while you work.

    You still click Plugins > Rojo > Connect in Studio. Rojo has no auto-connect.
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

try {
    Set-Location $Repo
    Write-Host "Meteor Rush setup ($Repo)" -ForegroundColor Yellow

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

    # 5. Place file -----------------------------------------------------------
    $firstRun = -not (Test-Path $PlaceFile)
    if ($firstRun) {
        Step "Building MeteorRush.rbxl (first run only)"
        Invoke-Checked "rojo" @("build", "default.project.json", "-o", $PlaceFile)
    } else {
        Step "Using your existing MeteorRush.rbxl (Rojo will sync the latest code into it)"
    }

    # 6. Studio ---------------------------------------------------------------
    Step "Opening Roblox Studio"
    $studio = Find-Studio
    if ($studio) {
        Start-Process -FilePath $studio -ArgumentList "`"$PlaceFile`""
    } else {
        # Fall back to the .rbxl file association.
        Start-Process -FilePath $PlaceFile
    }

    if ($firstRun) {
        Write-Host ""
        Write-Host "FIRST TIME ONLY, do these in Studio once it opens:" -ForegroundColor Yellow
        Write-Host "  a. File > Publish to Roblox  (new experience named 'Meteor Rush')"
        Write-Host "  b. Home > Game Settings > Security > turn ON 'Enable Studio Access to API Services' > Save"
        Write-Host "  c. Game Settings > Places > (your place) > Edit > Max Players = 6 > Save"
        Write-Host "  d. File > Save (Ctrl+S) so MeteorRush.rbxl keeps these settings"
    }

    Write-Host ""
    Write-Host "EVERY TIME: in Studio click Plugins > Rojo > Connect, then press Play (F5)." -ForegroundColor Green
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
