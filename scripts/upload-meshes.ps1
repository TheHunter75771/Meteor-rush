<#
    Meteor Rush: upload meshes to Roblox (Windows).

    Run it by double-clicking upload-meshes.cmd in the repo folder.

      1. The first time, asks for your Roblox user id and Open Cloud API key.
         The key is saved encrypted for your Windows account only, in
         %APPDATA%\MeteorRush\open-cloud.json. It never goes in the repo.
      2. Finds FBX or GLB files in meshes\meteors, meshes\pickaxes and
         meshes\backpacks, and in meshes\refinery, meshes\village and
         meshes\nature (the scripted kits, which come with the repo).
         The giant meteor (meshes\giant\Giant.glb) and the sound file in
         meshes\sounds are uploaded too, and so are the pictures of the
         loading page in meshes\pictures (.png or .jpg).
      3. Uploads any file that is new or changed since the last run.
      4. Writes the model ids to meshes\uploads.json and
         src\shared\MeshUploads.luau, which the game reads. Picture ids go
         to src\first\Pictures.luau.
      5. Commits those three files. Push them in GitHub Desktop.

    Pickaxe files are named after the pickaxe id in Config.Pickaxes, for
    example meshes\pickaxes\Iron.fbx. Backpack files are named after the
    level, for example meshes\backpacks\Level3.glb. Meteor files can have
    any name. meshes\skins holds each pickaxe cut in three for the skins
    (made by scripts\make-skin-pieces.py).

    Run with -ResetKey to enter a new user id and API key.
#>

param([switch]$ResetKey)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Net.Http

$Repo = Split-Path -Parent $PSScriptRoot
$MeshDir = Join-Path $Repo "meshes"
$ManifestFile = Join-Path $MeshDir "uploads.json"
$LuauFile = Join-Path $Repo "src/shared/MeshUploads.luau"
$PicturesFile = Join-Path $Repo "src/first/Pictures.luau"
$ConfigFile = Join-Path $Repo "src/shared/Config.luau"
$ApiBase = if ($env:METEOR_RUSH_API_BASE) { $env:METEOR_RUSH_API_BASE } else { "https://apis.roblox.com/assets/v1" }
$SettingsRoot = if ($env:APPDATA) { $env:APPDATA } else { $HOME }
$SettingsFile = Join-Path $SettingsRoot "MeteorRush\open-cloud.json"
$MaxBytes = 20MB
$ContentTypes = @{ ".fbx" = "model/fbx"; ".glb" = "model/gltf-binary" }
$SoundTypes = @{ ".ogg" = "audio/ogg" }
$PictureTypes = @{ ".png" = "image/png"; ".jpg" = "image/jpeg" }

function Step($text) { Write-Host "`n==> $text" -ForegroundColor Cyan }

function Confirm-Yes($question) {
    $answer = Read-Host "$question (y/n)"
    return $answer -match "^(y|yes)$"
}

# --- Settings: Roblox user id and API key ------------------------------------

function Read-Settings {
    # Environment variables win, so the key can also live outside any file.
    if ($env:METEOR_RUSH_API_KEY -and $env:METEOR_RUSH_USER_ID) {
        return @{ UserId = $env:METEOR_RUSH_USER_ID; ApiKey = $env:METEOR_RUSH_API_KEY }
    }
    if ((-not $ResetKey) -and (Test-Path $SettingsFile)) {
        $saved = Get-Content -Raw $SettingsFile | ConvertFrom-Json
        $secure = ConvertTo-SecureString $saved.ApiKey
        $key = [Net.NetworkCredential]::new("", $secure).Password
        return @{ UserId = "$($saved.UserId)"; ApiKey = $key }
    }

    Write-Host "First-time setup. See 'Uploading meshes' in README.md for how to make the key."
    do {
        $userId = (Read-Host "Your Roblox user id (the number in your profile's web address)").Trim()
    } until ($userId -match "^\d+$")
    $secure = Read-Host "Paste your Open Cloud API key (it stays hidden)" -AsSecureString
    $key = [Net.NetworkCredential]::new("", $secure).Password.Trim()
    if ($key -eq "") { throw "No API key entered." }

    # ConvertFrom-SecureString encrypts with your Windows login, so the saved
    # key only works for you on this PC.
    New-Item -ItemType Directory -Force -Path (Split-Path $SettingsFile) | Out-Null
    @{ UserId = $userId; ApiKey = (ConvertFrom-SecureString $secure) } |
        ConvertTo-Json | Set-Content -Path $SettingsFile -Encoding UTF8
    Write-Host "Saved to $SettingsFile (encrypted for your Windows account)."
    return @{ UserId = $userId; ApiKey = $key }
}

# --- Open Cloud upload -------------------------------------------------------

function Get-FriendlyError($status, $body) {
    switch ($status) {
        400 { return "Roblox rejected the file or request: $body" }
        401 { return "The API key was not accepted. Check it was copied fully, or run upload-meshes.cmd -ResetKey." }
        403 { return "The API key isn't allowed to do this. Check it has the 'assets' API with Read and Write, and that 'Restrict IP addresses' is off or lists your IP. ($body)" }
        429 { return "Roblox says too many uploads. Wait a minute and run it again." }
        default { return "Roblox returned error $status`: $body" }
    }
}

function Send-Request($client, $request) {
    $response = $client.SendAsync($request).GetAwaiter().GetResult()
    $body = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    if (-not $response.IsSuccessStatusCode) {
        throw (Get-FriendlyError ([int]$response.StatusCode) $body)
    }
    return $body | ConvertFrom-Json
}

# Uploads one file as a Model, Audio or Image asset and returns its asset id.
function Publish-Mesh($settings, $path, $displayName, $madeWith) {
    $client = [System.Net.Http.HttpClient]::new()
    $client.Timeout = [TimeSpan]::FromMinutes(5)
    $extension = [IO.Path]::GetExtension($path).ToLower()
    if ($SoundTypes.ContainsKey($extension)) {
        $assetType = "Audio"
        $type = $SoundTypes[$extension]
        $about = "Meteor Rush sounds, uploaded by upload-meshes.cmd. Made with $madeWith."
    } elseif ($PictureTypes.ContainsKey($extension)) {
        $assetType = "Image"
        $type = $PictureTypes[$extension]
        $about = "Meteor Rush picture, uploaded by upload-meshes.cmd."
    } else {
        $assetType = "Model"
        $type = $ContentTypes[$extension]
        $about = "Meteor Rush mesh, uploaded by upload-meshes.cmd. 3D model created with $madeWith."
    }
    try {
        $request = @{
            assetType       = $assetType
            displayName     = $displayName
            description     = $about
            creationContext = @{ creator = @{ userId = $settings.UserId } }
        } | ConvertTo-Json -Depth 5 -Compress

        $form = [System.Net.Http.MultipartFormDataContent]::new()
        $form.Add([System.Net.Http.StringContent]::new($request), "request")
        $file = [System.Net.Http.ByteArrayContent]::new([IO.File]::ReadAllBytes($path))
        $file.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse($type)
        $form.Add($file, "fileContent", [IO.Path]::GetFileName($path))

        $post = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Post, "$ApiBase/assets")
        $post.Headers.Add("x-api-key", $settings.ApiKey)
        $post.Content = $form
        $operation = Send-Request $client $post

        # Roblox processes the upload in the background. Check until it's done.
        for ($i = 0; $i -lt 60; $i++) {
            if ($operation.done) {
                if ($operation.response -and $operation.response.assetId) {
                    return "$($operation.response.assetId)"
                }
                throw "Roblox could not process the file: $($operation | ConvertTo-Json -Depth 5 -Compress)"
            }
            Start-Sleep -Seconds 2
            $get = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, "$ApiBase/$($operation.path)")
            $get.Headers.Add("x-api-key", $settings.ApiKey)
            $operation = Send-Request $client $get
        }
        throw "Roblox is still processing the file after 2 minutes. Run upload-meshes.cmd again later."
    } finally {
        $client.Dispose()
    }
}

# --- Manifest and game file --------------------------------------------------

function Read-Manifest {
    if (-not (Test-Path $ManifestFile)) { return @() }
    $data = Get-Content -Raw $ManifestFile | ConvertFrom-Json
    return @($data.uploads | Where-Object { $_ })
}

function Write-Utf8($path, $text) {
    [IO.File]::WriteAllText($path, $text, [Text.UTF8Encoding]::new($false))
}

function Write-Manifest($entries) {
    $sorted = @($entries | Sort-Object kind, name)
    $json = [ordered]@{
        note    = "Written by upload-meshes.cmd. Remove an entry to take that mesh out of the game."
        uploads = @($sorted | ForEach-Object {
                [ordered]@{ kind = $_.kind; name = $_.name; file = $_.file; hash = $_.hash; modelId = $_.modelId }
            })
    } | ConvertTo-Json -Depth 5
    Write-Utf8 $ManifestFile (($json -replace "`r`n", "`n") + "`n")
}

# Builds src/shared/MeshUploads.luau, formatted the way StyLua expects.
# Returns true if the file on disk was out of date (or had merge conflict marks in it).
function Write-Luau($entries) {
    $meteors = @($entries | Where-Object { $_.kind -eq "meteor" } | Sort-Object name)
    $pickaxes = @($entries | Where-Object { $_.kind -eq "pickaxe" } | Sort-Object name)
    $lines = @(
        "--!strict"
        "-- Written by upload-meshes.cmd from meshes/uploads.json. Don't edit by hand:"
        "-- a change here from anyone else causes a merge conflict on the uploading PC."
        "-- Model ids of the meshes uploaded to Roblox through Open Cloud."
        ""
        "return {"
    )
    if ($meteors.Count -eq 0) {
        $lines += "`tMeteors = {} :: { string },"
    } else {
        $lines += "`tMeteors = {"
        foreach ($m in $meteors) { $lines += "`t`t`"$($m.modelId)`", -- $($m.file)" }
        $lines += "`t} :: { string },"
    }
    if ($pickaxes.Count -eq 0) {
        $lines += "`tPickaxes = {} :: { [string]: string },"
    } else {
        $lines += "`tPickaxes = {"
        foreach ($p in $pickaxes) { $lines += "`t`t$($p.name) = `"$($p.modelId)`", -- $($p.file)" }
        $lines += "`t} :: { [string]: string },"
    }
    # Backpacks and the scripted kits, one table each.
    foreach ($kit in @("backpack", "skin", "item", "refinery", "village", "nature", "villagers", "rocket", "planet", "giant", "drones", "sound")) {
        $title = if ($kit -eq "backpack") { "Backpacks" } elseif ($kit -eq "item") { "Items" } else { $kit.Substring(0, 1).ToUpper() + $kit.Substring(1) }
        $pieces = @($entries | Where-Object { $_.kind -eq $kit } | Sort-Object name)
        if ($pieces.Count -eq 0) {
            $lines += "`t$title = {} :: { [string]: string },"
        } else {
            $lines += "`t$title = {"
            foreach ($r in $pieces) { $lines += "`t`t$($r.name) = `"$($r.modelId)`", -- $($r.file)" }
            $lines += "`t} :: { [string]: string },"
        }
    }
    $lines += "}"
    $text = ($lines -join "`n") + "`n"
    $old = if (Test-Path $LuauFile) { [IO.File]::ReadAllText($LuauFile).Replace("`r`n", "`n") } else { "" }
    if ($old -ceq $text) { return $false }
    Write-Utf8 $LuauFile $text
    return $true
}

# Builds src/first/Pictures.luau the same way. The loading page needs its own file,
# because it shows before the rest of the game has arrived.
function Write-Pictures($entries) {
    $pictures = @($entries | Where-Object { $_.kind -eq "picture" } | Sort-Object name)
    $lines = @(
        "--!strict"
        "-- Written by upload-meshes.cmd from meshes/uploads.json. Don't edit by hand."
        "-- Image ids for the loading page. They are here because nothing else has arrived yet."
        ""
    )
    if ($pictures.Count -eq 0) {
        $lines += "return {} :: { [string]: string }"
    } else {
        $lines += "return {"
        foreach ($p in $pictures) { $lines += "`t$($p.name) = `"$($p.modelId)`", -- $($p.file)" }
        $lines += "} :: { [string]: string }"
    }
    $text = ($lines -join "`n") + "`n"
    $old = if (Test-Path $PicturesFile) { [IO.File]::ReadAllText($PicturesFile).Replace("`r`n", "`n") } else { "" }
    if ($old -ceq $text) { return $false }
    Write-Utf8 $PicturesFile $text
    return $true
}

# The pickaxe ids in Config.Pickaxes, so a misspelled file name is caught.
function Get-PickaxeIds {
    $text = Get-Content -Raw $ConfigFile
    $start = $text.IndexOf("Config.Pickaxes = {")
    $end = $text.IndexOf(":: { [string]: PickaxeConfig }", $start)
    if ($start -lt 0 -or $end -lt 0) { return @() }
    $block = $text.Substring($start, $end - $start)
    return @([regex]::Matches($block, 'Id = "(\w+)"') | ForEach-Object { $_.Groups[1].Value })
}

# --- Git ---------------------------------------------------------------------

function Find-Git {
    $cmd = Get-Command git -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    if ($env:LOCALAPPDATA) {
        $desktop = Get-ChildItem -Path "$env:LOCALAPPDATA\GitHubDesktop" -Filter "git.exe" -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -like "*\cmd\git.exe" } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($desktop) { return $desktop.FullName }
    }
    return $null
}

function Save-ToGit($summary) {
    $git = Find-Git
    if (-not $git) {
        Write-Host "Git not found. Commit meshes/uploads.json, src/shared/MeshUploads.luau and src/first/Pictures.luau in GitHub Desktop." -ForegroundColor Yellow
        return
    }
    $files = @("meshes/uploads.json", "src/shared/MeshUploads.luau", "src/first/Pictures.luau")
    Push-Location $Repo
    try {
        & $git add -- @files
        & $git commit --quiet -m "Upload meshes: $summary" -- @files
        if ($LASTEXITCODE -eq 0) {
            Write-Host "Committed. In GitHub Desktop, click Push origin to share it." -ForegroundColor Green
        } else {
            Write-Host "Commit failed. Commit the three files in GitHub Desktop instead." -ForegroundColor Yellow
        }
    } finally {
        Pop-Location
    }
}

# --- Main --------------------------------------------------------------------

Step "Checking the meshes folder"
New-Item -ItemType Directory -Force -Path (Join-Path $MeshDir "meteors"), (Join-Path $MeshDir "pickaxes"), (Join-Path $MeshDir "backpacks"), (Join-Path $MeshDir "skins"), (Join-Path $MeshDir "items"), (Join-Path $MeshDir "refinery"), (Join-Path $MeshDir "village"), (Join-Path $MeshDir "nature"), (Join-Path $MeshDir "villagers"), (Join-Path $MeshDir "rocket"), (Join-Path $MeshDir "planet"), (Join-Path $MeshDir "giant"), (Join-Path $MeshDir "drones"), (Join-Path $MeshDir "sounds"), (Join-Path $MeshDir "pictures") | Out-Null
$pickaxeIds = Get-PickaxeIds
$entries = [System.Collections.ArrayList]@(Read-Manifest)

$found = @()
$folders = @{ meteor = "meteors"; pickaxe = "pickaxes"; backpack = "backpacks"; skin = "skins"; item = "items"; refinery = "refinery"; village = "village"; nature = "nature"; villagers = "villagers"; rocket = "rocket"; planet = "planet"; giant = "giant"; drones = "drones"; sound = "sounds"; picture = "pictures" }
foreach ($kind in @("meteor", "pickaxe", "backpack", "skin", "item", "refinery", "village", "nature", "villagers", "rocket", "planet", "giant", "drones", "sound", "picture")) {
    $folderName = $folders[$kind]
    $folder = Join-Path $MeshDir $folderName
    $types = if ($kind -eq "sound") { $SoundTypes } elseif ($kind -eq "picture") { $PictureTypes } else { $ContentTypes }
    $files = @(Get-ChildItem -Path $folder -File | Where-Object { $types.ContainsKey($_.Extension.ToLower()) } | Sort-Object Name)
    foreach ($f in $files) {
        $name = [IO.Path]::GetFileNameWithoutExtension($f.Name)
        if ($kind -eq "pickaxe") {
            $match = $pickaxeIds | Where-Object { $_ -ieq $name } | Select-Object -First 1
            if (-not $match) {
                Write-Host "Skipping pickaxes\$($f.Name): name it after a pickaxe id ($($pickaxeIds -join ', '))." -ForegroundColor Yellow
                continue
            }
            $name = $match
        } elseif ($kind -eq "backpack") {
            if ($name -notmatch "^Level([1-9]\d*)$") {
                Write-Host "Skipping backpacks\$($f.Name): name it after its level (Level1, Level2 and so on)." -ForegroundColor Yellow
                continue
            }
            $name = "Level$($Matches[1])"
        } elseif ($kind -in @("skin", "item", "refinery", "village", "nature", "villagers", "rocket", "planet", "giant", "drones", "sound", "picture")) {
            if ($name -notmatch "^[A-Za-z]\w*$") {
                Write-Host "Skipping $folderName\$($f.Name): use only letters and numbers in the name." -ForegroundColor Yellow
                continue
            }
        } elseif ($name -notmatch "^[\w\- ]+$") {
            Write-Host "Skipping meteors\$($f.Name): use only letters, numbers, spaces, - and _ in the name." -ForegroundColor Yellow
            continue
        }
        if ($f.Length -gt $MaxBytes) {
            Write-Host "Skipping $folderName\$($f.Name): it's over 20 MB, the Roblox upload limit." -ForegroundColor Yellow
            continue
        }
        $found += [pscustomobject]@{ kind = $kind; name = $name; path = $f.FullName; file = "$folderName/$($f.Name)" }
    }
}
$extensions = ($ContentTypes.Keys | Sort-Object) -join " or "
Write-Host "Found $($found.Count) file(s) ($extensions, .ogg for sounds, .png or .jpg for pictures)."

$settings = $null
$changes = @()
foreach ($item in $found) {
    $hash = (Get-FileHash -Algorithm SHA256 -Path $item.path).Hash.ToLower()
    $existing = $entries | Where-Object { $_.kind -eq $item.kind -and $_.name -eq $item.name } | Select-Object -First 1
    if ($existing -and $existing.hash -eq $hash) {
        Write-Host "  $($item.file): already uploaded ($($existing.modelId))."
        continue
    }
    if (-not $settings) {
        Step "Signing in to Roblox Open Cloud"
        $settings = Read-Settings
    }
    Write-Host "  $($item.file): uploading..." -NoNewline
    try {
        $madeWith = if ($item.kind -in @("refinery", "village", "villagers", "rocket", "drones")) { "Blender" } elseif ($item.kind -in @("nature", "planet", "sound")) { "Python" } else { "Meshy" }
        # Roblox limits uploads per minute, so wait and try again when it says so.
        for ($try = 1; $true; $try++) {
            try {
                $modelId = Publish-Mesh $settings $item.path "Meteor Rush $($item.kind) $($item.name)" $madeWith
                break
            } catch {
                $problem = "$($_.Exception.Message)"
                $busy = $problem -like "*too many uploads*"
                # Now and then Roblox fails to process a good file, and the next try works.
                $hiccup = $problem -like '*"message":"Unknown Error"*'
                if (-not (($busy -and $try -lt 5) -or ($hiccup -and $try -lt 3))) { throw }
                Write-Host " waiting for Roblox..." -NoNewline
                Start-Sleep -Seconds 20
            }
        }
    } catch {
        Write-Host " failed." -ForegroundColor Red
        Write-Host "    $($_.Exception.Message)" -ForegroundColor Red
        continue
    }
    Write-Host " done ($modelId)." -ForegroundColor Green
    if ($existing) { $entries.Remove($existing) }
    [void]$entries.Add([pscustomobject]@{ kind = $item.kind; name = $item.name; file = $item.file; hash = $hash; modelId = $modelId })
    $changes += "$($item.kind) $($item.name)"
}

# Meshes whose file is gone from this PC stay in the game unless Noah says so,
# so cloning the repo on a new PC doesn't wipe them.
foreach ($entry in @($entries)) {
    $present = $found | Where-Object { $_.kind -eq $entry.kind -and $_.name -eq $entry.name }
    if (-not $present) {
        if (Confirm-Yes "$($entry.file) is no longer in the meshes folder. Take it out of the game?") {
            $entries.Remove($entry)
            $changes += "removed $($entry.kind) $($entry.name)"
        }
    }
}

if ($changes.Count -eq 0) {
    Write-Host "`nNothing new to upload." -ForegroundColor Green
    # The game file is always rebuilt from uploads.json, so it can't stay broken or behind.
    $meshesChanged = Write-Luau $entries
    $picturesChanged = Write-Pictures $entries
    if ($meshesChanged -or $picturesChanged) {
        Write-Host "Rebuilt the files with the ids from meshes/uploads.json."
        Save-ToGit "rebuild the id files"
    }
    exit 0
}

Step "Saving the ids"
Write-Manifest $entries
[void](Write-Luau $entries)
[void](Write-Pictures $entries)
Write-Host "Updated meshes/uploads.json, src/shared/MeshUploads.luau and src/first/Pictures.luau."
Save-ToGit ($changes -join ", ")
Write-Host "`nIf Rojo is running, the game picks up the new meshes the next time you press Play."
