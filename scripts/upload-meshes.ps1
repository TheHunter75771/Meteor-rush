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
      3. Uploads any file that is new or changed since the last run, 6 at a
         time. Each id is saved as soon as its upload finishes, so you can
         stop the window at any time and run it again later.
      4. Writes the model ids to meshes\uploads.json and
         src\shared\MeshUploads.luau, which the game reads. Picture ids go
         to src\first\Pictures.luau.
      5. Commits those three files. Push them in GitHub Desktop.

    Pickaxe files are named after the pickaxe id in Config.Pickaxes, for
    example meshes\pickaxes\Iron.fbx. Backpack files are named after the
    level, for example meshes\backpacks\Level3.glb. Meteor files can have
    any name. meshes\skins holds each pickaxe cut in three for the skins
    (made by scripts\make-skin-pieces.py).

    Everything is uploaded to the Roblox group in $GroupId below, because a
    group's game can only load models that the group owns. uploads.json notes
    the owner of each upload, so files uploaded to another account are uploaded
    again, after asking first.

    Run with -ResetKey to enter a new user id and API key.
    Run with -Only drones (or any folder in meshes) to upload just that folder,
    for example to try one kit before uploading everything.
#>

param([switch]$ResetKey, [string]$Only = "")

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
# The Roblox group that owns the game: Hunter Game Productions.
$GroupId = "351078463"
$Owner = "group:$GroupId"
$MaxBytes = 20MB
# Kits made by scripts have hundreds of small pieces. Each kit goes up as a few
# files that hold many pieces, so a new server asks Roblox for about 10 files
# instead of 800. A file stays well under the 20 MB upload limit.
$BundleKinds = @("item", "refinery", "village", "nature", "villagers", "rocket", "planet", "drones", "wildlife")
# 4 MB keeps each upload short, because Roblox drops an upload whose data
# arrives too slowly, and a slow home line can stall on a bigger file.
$BundleBytes = 4MB
$BundlePieces = 100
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
        403 { return "The API key isn't allowed to do this. Check it has the 'assets' API with Read and Write, and that 'Restrict IP addresses' is off or lists your IP. The key must come from the Roblox account that owns the group. ($body)" }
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

# The request that uploads one file as a Model, Audio or Image asset.
function New-UploadRequest($settings, $path, $displayName, $madeWith) {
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
    $request = @{
        assetType       = $assetType
        displayName     = $displayName
        description     = $about
        creationContext = @{ creator = @{ groupId = $GroupId } }
    } | ConvertTo-Json -Depth 5 -Compress

    $form = [System.Net.Http.MultipartFormDataContent]::new()
    $form.Add([System.Net.Http.StringContent]::new($request), "request")
    $file = [System.Net.Http.ByteArrayContent]::new([IO.File]::ReadAllBytes($path))
    $file.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse($type)
    $form.Add($file, "fileContent", [IO.Path]::GetFileName($path))

    $post = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Post, "$ApiBase/assets")
    $post.Headers.Add("x-api-key", $settings.ApiKey)
    $post.Content = $form
    return $post
}

# The request that asks Roblox whether it has finished processing an upload.
function New-CheckRequest($settings, $operationPath) {
    $get = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, "$ApiBase/$operationPath")
    $get.Headers.Add("x-api-key", $settings.ApiKey)
    return $get
}

# Reads a finished request: @{ Data } on success, or @{ Error; Busy; Retry }.
function Read-Response($task) {
    if ($task.IsFaulted -or $task.IsCanceled) {
        $why = if ($task.Exception) { $task.Exception.GetBaseException().Message } else { "it timed out" }
        return @{ Error = "Could not reach Roblox: $why"; Retry = $true }
    }
    $response = $task.Result
    $body = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    $status = [int]$response.StatusCode
    $response.Dispose()
    if ($status -lt 200 -or $status -ge 300) {
        # An HTML page instead of Roblox's JSON comes from a server in front of
        # Roblox, not from the upload service itself. Keep only its text.
        $html = $body -match "<html"
        if ($html) { $body = (($body -replace "<[^>]+>", " ") -replace "\s+", " ").Trim() }
        # Roblox drops an upload whose data arrives too slowly (MinRequestBodyDataRate),
        # and the HTML 400 page has been seen for the same thing.
        $slow = ($status -eq 400) -and ($html -or $body -match "too slowly|MinRequestBodyDataRate|request body")
        $message = if ($slow) { "Your internet was too slow for Roblox to take this file in time. Uploads need a steady connection: try again when it's faster, or closer to the router." } else { Get-FriendlyError $status $body }
        return @{ Error = $message; Status = $status; Slow = $slow; Busy = ($status -eq 429); Retry = ($status -ge 500) }
    }
    return @{ Data = ($body | ConvertFrom-Json) }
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
                $row = [ordered]@{ kind = $_.kind; name = $_.name; file = $_.file; hash = $_.hash; modelId = $_.modelId; owner = "$($_.owner)" }
                if ($_.bundle) { $row.bundle = "$($_.bundle)" }
                $row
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
    foreach ($kit in @("backpack", "skin", "item", "refinery", "village", "nature", "villagers", "rocket", "planet", "giant", "drones", "wildlife", "sound")) {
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
        # Nothing to do when the id files already match the last commit.
        if (-not (& $git status --porcelain -- @files)) { return }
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

# --- Kit files ---------------------------------------------------------------

# Reads a .glb file: its JSON part (as objects) and its binary part (as bytes).
function Read-Glb($path) {
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -lt 20 -or [Text.Encoding]::ASCII.GetString($bytes, 0, 4) -ne "glTF") {
        throw "$path is not a .glb file."
    }
    $jsonLength = [BitConverter]::ToUInt32($bytes, 12)
    $json = [Text.Encoding]::UTF8.GetString($bytes, 20, $jsonLength) | ConvertFrom-Json
    $bin = [byte[]]@()
    $at = 20 + $jsonLength
    if ($at + 8 -le $bytes.Length) {
        $binLength = [BitConverter]::ToUInt32($bytes, $at)
        $bin = [byte[]]::new($binLength)
        [Array]::Copy($bytes, $at + 8, $bin, 0, $binLength)
    }
    return @{ Json = $json; Bin = $bin }
}

function Get-List($object, $name) {
    if ($null -eq $object -or -not ($object.PSObject.Properties.Name -contains $name)) { return @() }
    return @($object.$name)
}

function Set-Field($object, $name, $value) {
    if ($object.PSObject.Properties.Name -contains $name) { $object.$name = $value }
    else { $object | Add-Member -NotePropertyName $name -NotePropertyValue $value }
}

# Joins kit pieces into one .glb. Each piece keeps its own mesh, colors and
# picture, and its node and mesh take the piece's name, so the Roblox importer
# makes one MeshPart per piece, named after it. Nothing is moved, turned or
# scaled: each piece stands exactly where it stood in its own file.
function Join-Glb($pieces, $outPath) {
    $out = @{ bufferViews = @(); accessors = @(); meshes = @(); nodes = @(); materials = @(); textures = @(); images = @(); samplers = @() }
    $roots = @()
    $bin = [IO.MemoryStream]::new()
    foreach ($piece in $pieces) {
        $glb = Read-Glb $piece.path
        $j = $glb.Json
        # Every block of data starts on a 4-byte boundary, as glTF asks.
        while ($bin.Length % 4 -ne 0) { $bin.WriteByte(0) }
        $base = $bin.Length
        $bin.Write($glb.Bin, 0, $glb.Bin.Length)
        $bv0 = $out.bufferViews.Count; $acc0 = $out.accessors.Count; $mesh0 = $out.meshes.Count
        $node0 = $out.nodes.Count; $mat0 = $out.materials.Count; $tex0 = $out.textures.Count
        $img0 = $out.images.Count; $smp0 = $out.samplers.Count

        foreach ($v in Get-List $j "bufferViews") {
            $offset = if ($v.PSObject.Properties.Name -contains "byteOffset") { [long]$v.byteOffset } else { 0 }
            Set-Field $v "buffer" 0
            Set-Field $v "byteOffset" ($offset + $base)
            $out.bufferViews += $v
        }
        foreach ($a in Get-List $j "accessors") {
            if ($a.PSObject.Properties.Name -contains "bufferView") { $a.bufferView = $a.bufferView + $bv0 }
            $out.accessors += $a
        }
        foreach ($i in Get-List $j "images") {
            if ($i.PSObject.Properties.Name -contains "bufferView") { $i.bufferView = $i.bufferView + $bv0 }
            $out.images += $i
        }
        foreach ($x in Get-List $j "samplers") { $out.samplers += $x }
        foreach ($t in Get-List $j "textures") {
            if ($t.PSObject.Properties.Name -contains "sampler") { $t.sampler = $t.sampler + $smp0 }
            if ($t.PSObject.Properties.Name -contains "source") { $t.source = $t.source + $img0 }
            $out.textures += $t
        }
        foreach ($m in Get-List $j "materials") {
            $holders = @($m)
            if ($m.PSObject.Properties.Name -contains "pbrMetallicRoughness") { $holders += $m.pbrMetallicRoughness }
            foreach ($h in $holders) {
                foreach ($slot in @("baseColorTexture", "metallicRoughnessTexture", "normalTexture", "occlusionTexture", "emissiveTexture")) {
                    if ($h.PSObject.Properties.Name -contains $slot) { $h.$slot.index = $h.$slot.index + $tex0 }
                }
            }
            $out.materials += $m
        }
        $meshes = @(Get-List $j "meshes")
        foreach ($m in $meshes) {
            if ($meshes.Count -eq 1) { Set-Field $m "name" $piece.name }
            foreach ($p in $m.primitives) {
                foreach ($attr in @($p.attributes.PSObject.Properties)) { $attr.Value = $attr.Value + $acc0 }
                if ($p.PSObject.Properties.Name -contains "indices") { $p.indices = $p.indices + $acc0 }
                if ($p.PSObject.Properties.Name -contains "material") { $p.material = $p.material + $mat0 }
                if ($p.PSObject.Properties.Name -contains "targets") { throw "$($piece.file) has morph targets, which a kit file can't hold." }
            }
            $out.meshes += $m
        }
        foreach ($n in Get-List $j "nodes") {
            if ($n.PSObject.Properties.Name -contains "skin") { throw "$($piece.file) has a skin, which a kit file can't hold." }
            if ($n.PSObject.Properties.Name -contains "mesh") { $n.mesh = $n.mesh + $mesh0 }
            if ($n.PSObject.Properties.Name -contains "children") { $n.children = @($n.children | ForEach-Object { $_ + $node0 }) }
            $out.nodes += $n
        }
        $scene = @(Get-List $j "scenes")[0]
        $sceneRoots = @(Get-List $scene "nodes" | ForEach-Object { $_ + $node0 })
        if ($sceneRoots.Count -eq 1) {
            # The usual case: one node, which becomes the piece.
            Set-Field $out.nodes[$sceneRoots[0]] "name" $piece.name
            $roots += $sceneRoots[0]
        } else {
            # Several nodes: an empty node named after the piece holds them.
            $roots += $out.nodes.Count
            $out.nodes += [pscustomobject]@{ name = $piece.name; children = $sceneRoots }
        }
    }
    while ($bin.Length % 4 -ne 0) { $bin.WriteByte(0) }
    $doc = [ordered]@{
        asset       = @{ version = "2.0"; generator = "Meteor Rush upload-meshes.cmd" }
        scene       = 0
        scenes      = @(@{ nodes = $roots })
        nodes       = $out.nodes
        meshes      = $out.meshes
        accessors   = $out.accessors
        bufferViews = $out.bufferViews
        buffers     = @(@{ byteLength = $bin.Length })
    }
    foreach ($name in @("materials", "textures", "images", "samplers")) {
        if ($out[$name].Count -gt 0) { $doc[$name] = $out[$name] }
    }
    $jsonBytes = [Text.Encoding]::UTF8.GetBytes(($doc | ConvertTo-Json -Depth 30 -Compress))
    $jsonPad = (4 - $jsonBytes.Length % 4) % 4
    $jsonLength = $jsonBytes.Length + $jsonPad
    $binBytes = $bin.ToArray()
    $total = 12 + 8 + $jsonLength + 8 + $binBytes.Length
    $file = [IO.File]::Create($outPath)
    try {
        $w = [IO.BinaryWriter]::new($file)
        $w.Write([Text.Encoding]::ASCII.GetBytes("glTF")); $w.Write([uint32]2); $w.Write([uint32]$total)
        $w.Write([uint32]$jsonLength); $w.Write([uint32]0x4E4F534A); $w.Write($jsonBytes)
        for ($k = 0; $k -lt $jsonPad; $k++) { $w.Write([byte]0x20) }
        $w.Write([uint32]$binBytes.Length); $w.Write([uint32]0x004E4942); $w.Write($binBytes)
        $w.Flush()
    } finally {
        $file.Dispose()
    }
}

# Splits a kit's pieces into files of at most $BundleBytes and $BundlePieces.
# A piece's file depends only on its name, so adding one piece changes one file.
function Split-Kit($kind, $pieces) {
    $bytes = 0
    foreach ($p in $pieces) { $bytes += $p.bytes }
    $count = [Math]::Max([Math]::Ceiling($bytes / $BundleBytes), [Math]::Ceiling($pieces.Count / $BundlePieces))
    $count = [Math]::Max(1, [int]$count)
    while ($true) {
        $groups = @(1..$count | ForEach-Object { , [System.Collections.ArrayList]::new() })
        foreach ($p in $pieces) {
            $sum = 0
            foreach ($c in [Text.Encoding]::UTF8.GetBytes($p.name)) { $sum = ($sum * 31 + $c) % 1000003 }
            [void]$groups[$sum % $count].Add($p)
        }
        $fits = $true
        foreach ($g in $groups) {
            $size = 0
            foreach ($p in $g) { $size += $p.bytes }
            if ($size -gt $BundleBytes -or $g.Count -gt $BundlePieces) { $fits = $false }
        }
        if ($fits -or $count -ge $pieces.Count) { break }
        $count++
    }
    $files = @()
    for ($i = 0; $i -lt $count; $i++) {
        $group = @($groups[$i] | Sort-Object name)
        if ($group.Count -eq 0) { continue }
        $lines = @("$kind $($i + 1)/$count") + @($group | ForEach-Object { "$($_.name)=$($_.hash)" })
        $sha = [Security.Cryptography.SHA256]::Create()
        $key = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($lines -join "`n")) | ForEach-Object { $_.ToString("x2") })
        $sha.Dispose()
        $files += [pscustomobject]@{ kind = $kind; part = $i + 1; parts = $count; pieces = $group; key = $key.Substring(0, 16) }
    }
    return $files
}

# --- Main --------------------------------------------------------------------

Step "Checking the meshes folder"
New-Item -ItemType Directory -Force -Path (Join-Path $MeshDir "meteors"), (Join-Path $MeshDir "pickaxes"), (Join-Path $MeshDir "backpacks"), (Join-Path $MeshDir "skins"), (Join-Path $MeshDir "items"), (Join-Path $MeshDir "refinery"), (Join-Path $MeshDir "village"), (Join-Path $MeshDir "nature"), (Join-Path $MeshDir "villagers"), (Join-Path $MeshDir "rocket"), (Join-Path $MeshDir "planet"), (Join-Path $MeshDir "giant"), (Join-Path $MeshDir "drones"), (Join-Path $MeshDir "wildlife"), (Join-Path $MeshDir "sounds"), (Join-Path $MeshDir "pictures") | Out-Null
$pickaxeIds = Get-PickaxeIds
$entries = [System.Collections.ArrayList]@(Read-Manifest)

$found = @()
$folders = @{ meteor = "meteors"; pickaxe = "pickaxes"; backpack = "backpacks"; skin = "skins"; item = "items"; refinery = "refinery"; village = "village"; nature = "nature"; villagers = "villagers"; rocket = "rocket"; planet = "planet"; giant = "giant"; drones = "drones"; wildlife = "wildlife"; sound = "sounds"; picture = "pictures" }
foreach ($kind in @("meteor", "pickaxe", "backpack", "skin", "item", "refinery", "village", "nature", "villagers", "rocket", "planet", "giant", "drones", "wildlife", "sound", "picture")) {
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
        } elseif ($kind -in @("skin", "item", "refinery", "village", "nature", "villagers", "rocket", "planet", "giant", "drones", "wildlife", "sound", "picture")) {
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
if ($Only) {
    # Accept the folder name or the kind (pickaxes or pickaxe).
    $onlyKind = $folders.Keys | Where-Object { $_ -ieq $Only -or $folders[$_] -ieq $Only } | Select-Object -First 1
    if (-not $onlyKind) {
        Write-Host "There is no meshes folder called $Only. Use one of: $(($folders.Values | Sort-Object) -join ', ')." -ForegroundColor Red
        exit 1
    }
    $found = @($found | Where-Object { $_.kind -eq $onlyKind })
    Write-Host "Only uploading meshes\$($folders[$onlyKind])." -ForegroundColor Yellow
}
$extensions = ($ContentTypes.Keys | Sort-Object) -join " or "
Write-Host "Found $($found.Count) file(s) ($extensions, .ogg for sounds, .png or .jpg for pictures)."

# Hashing every file each run is slow, so remember each file's hash on this PC
# and only hash it again when its size or date changes.
$HashCacheFile = Join-Path $SettingsRoot "MeteorRush\hash-cache.json"
$hashCache = @{}
if (Test-Path $HashCacheFile) {
    try {
        $saved = Get-Content -Raw $HashCacheFile | ConvertFrom-Json
        foreach ($p in $saved.PSObject.Properties) { $hashCache[$p.Name] = $p.Value }
    } catch {
        $hashCache = @{}
    }
}
function Get-CachedHash($path) {
    $info = Get-Item -LiteralPath $path
    $stamp = "$($info.Length)|$($info.LastWriteTimeUtc.Ticks)"
    $cached = $hashCache[$path]
    if ($cached -and $cached.stamp -eq $stamp) { return $cached.hash }
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash.ToLower()
    $hashCache[$path] = [pscustomobject]@{ stamp = $stamp; hash = $hash }
    return $hash
}

# Look entries up by kind and name instead of searching the whole list each time.
$byKey = @{}
foreach ($entry in $entries) { $byKey["$($entry.kind)|$($entry.name)"] = $entry }

$pending = [System.Collections.ArrayList]::new()
$skipped = 0
$moving = 0 # files that didn't change but belong to another account
$kitPieces = @{}
foreach ($item in $found) {
    $hash = Get-CachedHash $item.path
    if ($item.kind -in $BundleKinds -and $item.path.ToLower().EndsWith(".glb")) {
        # Kit pieces go up together, in kit files (below).
        if (-not $kitPieces[$item.kind]) { $kitPieces[$item.kind] = [System.Collections.ArrayList]::new() }
        [void]$kitPieces[$item.kind].Add([pscustomobject]@{
                kind = $item.kind; name = $item.name; path = $item.path; file = $item.file; hash = $hash
                bytes = (Get-Item -LiteralPath $item.path).Length
            })
        continue
    }
    $existing = $byKey["$($item.kind)|$($item.name)"]
    if ($existing -and $existing.hash -eq $hash) {
        if ($existing.owner -eq $Owner) {
            $skipped++
            continue
        }
        $moving++
    }
    [void]$pending.Add([pscustomobject]@{
            Item = $item; Hash = $hash; Pieces = $null; Tries = 0; NotBefore = [DateTime]::MinValue; Started = [DateTime]::MinValue
            Phase = ""; Task = $null; Operation = ""; NextCheck = [DateTime]::MinValue; Checks = 0
        })
}
# A kit file is up to date when every piece in it was uploaded in that same
# file (same pieces, same contents) and belongs to the group.
foreach ($kind in $BundleKinds) {
    if (-not $kitPieces[$kind]) { continue }
    foreach ($kitFile in Split-Kit $kind @($kitPieces[$kind])) {
        $current = $true
        $otherOwner = $false
        foreach ($p in $kitFile.pieces) {
            $existing = $byKey["$($p.kind)|$($p.name)"]
            if ($existing -and $existing.owner -ne $Owner) { $otherOwner = $true }
            if (-not ($existing -and $existing.hash -eq $p.hash -and $existing.bundle -eq $kitFile.key -and $existing.owner -eq $Owner)) { $current = $false }
        }
        if ($current) {
            $skipped += $kitFile.pieces.Count
            continue
        }
        # Pieces that are in the game under another account move to the group too.
        if ($otherOwner) { $moving++ }
        $label = if ($kitFile.parts -gt 1) { "$($kitFile.kind) kit, file $($kitFile.part) of $($kitFile.parts)" } else { "$($kitFile.kind) kit" }
        $item = [pscustomobject]@{
            kind = $kitFile.kind; name = "$($kitFile.kind)$($kitFile.part)"; path = $null
            file = "$label ($($kitFile.pieces.Count) pieces)"
        }
        [void]$pending.Add([pscustomobject]@{
                Item = $item; Hash = $kitFile.key; Pieces = $kitFile.pieces; Tries = 0; NotBefore = [DateTime]::MinValue; Started = [DateTime]::MinValue
                Phase = ""; Task = $null; Operation = ""; NextCheck = [DateTime]::MinValue; Checks = 0
            })
    }
}
New-Item -ItemType Directory -Force -Path (Split-Path $HashCacheFile) | Out-Null
$hashCache | ConvertTo-Json -Depth 3 -Compress | Set-Content -Path $HashCacheFile -Encoding UTF8
if ($skipped -gt 0) { Write-Host "$skipped file(s) are already uploaded." }

# Several uploads run at once. Roblox allows 120 uploads and 300 checks a
# minute, so 6 at a time with a check every 2 seconds stays well under both.
$Workers = 6
$CheckSeconds = 2
$changes = @()
$failed = 0
$unsaved = $false
$lastSave = Get-Date

# Saves the ids right away, so a stopped run never has to upload them again.
function Save-Ids {
    Write-Manifest $entries
    [void](Write-Luau $entries)
    [void](Write-Pictures $entries)
    $script:unsaved = $false
    $script:lastSave = Get-Date
}

function Get-MadeWith($kind) {
    if ($kind -in @("refinery", "village", "villagers", "rocket", "drones")) { return "Blender" }
    if ($kind -in @("nature", "planet", "wildlife", "sound")) { return "Python" }
    return "Meshy"
}

# Puts a job back in line after a short wait, or gives up after a few tries.
function Retry-Later($job, $problem, $maxTries, $active) {
    [void]$active.Remove($job)
    if ($job.Tries -lt $maxTries) {
        $why = if ($problem -like "Your internet was too slow*") { "the internet was too slow" } else { "Roblox had a hiccup" }
        Write-Host "  $($job.Item.file): $why, trying again in 20 seconds." -ForegroundColor DarkYellow
        $job.NotBefore = (Get-Date).AddSeconds(20)
        [void]$pending.Add($job)
    } else {
        Write-Host "  $($job.Item.file): failed." -ForegroundColor Red
        Write-Host "    $problem" -ForegroundColor Red
        $script:failed++
    }
}

if ($moving -gt 0) {
    Step "Moving models to the group"
    Write-Host "$moving file(s) belong to another Roblox account and need to be uploaded again for the group."
    Write-Host "Until the game itself is moved to the group, it can't load the new copies and shows plain shapes instead." -ForegroundColor Yellow
    if (-not (Confirm-Yes "Upload them to the group now?")) {
        Write-Host "Nothing was uploaded."
        exit 0
    }
}

$BundleDir = Join-Path ([IO.Path]::GetTempPath()) "MeteorRush-kits"
New-Item -ItemType Directory -Force -Path $BundleDir | Out-Null

if ($pending.Count -gt 0) {
    Step "Signing in to Roblox Open Cloud"
    $settings = Read-Settings
    $total = $pending.Count
    Step "Uploading $total file(s), $Workers at a time"
    Write-Host "You can stop it at any time (Ctrl+C or close the window). Finished uploads are saved as they go."
    $client = [System.Net.Http.HttpClient]::new()
    $client.Timeout = [TimeSpan]::FromMinutes(5)
    $active = [System.Collections.ArrayList]::new()
    $done = 0
    try {
        while ($pending.Count -gt 0 -or $active.Count -gt 0) {
            $now = Get-Date

            # Start new uploads while there is room.
            while ($active.Count -lt $Workers) {
                $next = $pending | Where-Object { $_.NotBefore -le $now } | Select-Object -First 1
                if (-not $next) { break }
                [void]$pending.Remove($next)
                $next.Tries++
                $next.Checks = 0
                if ($next.Pieces) {
                    # Join the kit's pieces into one file just before it goes up.
                    $next.Item.path = Join-Path $BundleDir "$($next.Item.name).glb"
                    try {
                        Join-Glb $next.Pieces $next.Item.path
                    } catch {
                        Write-Host "  $($next.Item.file): could not join the pieces." -ForegroundColor Red
                        Write-Host "    $($_.Exception.Message)" -ForegroundColor Red
                        $failed++
                        continue
                    }
                    if ((Get-Item -LiteralPath $next.Item.path).Length -gt $MaxBytes) {
                        Write-Host "  $($next.Item.file): the joined file is over 20 MB. Lower BundleBytes in upload-meshes.ps1." -ForegroundColor Red
                        $failed++
                        continue
                    }
                }
                $request = New-UploadRequest $settings $next.Item.path "Meteor Rush $($next.Item.kind) $($next.Item.name)" (Get-MadeWith $next.Item.kind)
                $next.Task = $client.SendAsync($request)
                $next.Phase = "upload"
                $next.Started = Get-Date
                [void]$active.Add($next)
            }

            foreach ($job in @($active)) {
                if ($job.Phase -eq "wait") {
                    if ($now -lt $job.NextCheck) { continue }
                    if ($job.Checks -ge 60) {
                        Retry-Later $job "Roblox is still processing the file after 2 minutes. Run upload-meshes.cmd again later." 0 $active
                        continue
                    }
                    $job.Checks++
                    $job.Task = $client.SendAsync((New-CheckRequest $settings $job.Operation))
                    $job.Phase = "check"
                    continue
                }
                if (-not $job.Task.IsCompleted) { continue }

                $result = Read-Response $job.Task
                $job.Task = $null
                if ($result.Error) {
                    # Say what failed and where, so a problem can be told apart from a slow line. Never the key.
                    $mb = "{0:N1} MB" -f ((Get-Item -LiteralPath $job.Item.path).Length / 1MB)
                    $step = if ($job.Phase -eq "check") { "checking on the upload" } else { "sending the file" }
                    $code = if ($result.Status) { "HTTP $($result.Status)" } else { "no answer" }
                    $secs = [int]((Get-Date) - $job.Started).TotalSeconds
                    $result.Error = "$($result.Error) [$code while $step; $mb; $secs s after it started; try $($job.Tries)]"
                    if ($job.Phase -eq "check" -and ($result.Busy -or $result.Retry)) {
                        # A failed check doesn't lose the upload: just check again a bit later.
                        $job.Phase = "wait"
                        $job.NextCheck = $now.AddSeconds(10)
                    } elseif ($result.Slow) {
                        if ($Workers -gt 1) {
                            Write-Host "  The internet is too slow for $Workers uploads at once. Going on one file at a time." -ForegroundColor DarkYellow
                            $Workers = 1
                        }
                        Retry-Later $job $result.Error 4 $active
                    } elseif ($result.Busy) {
                        Retry-Later $job $result.Error 5 $active
                    } elseif ($result.Retry) {
                        Retry-Later $job $result.Error 3 $active
                    } else {
                        Retry-Later $job $result.Error 0 $active
                    }
                    continue
                }

                $operation = $result.Data
                if ($job.Phase -eq "upload") { $job.Operation = $operation.path }
                if (-not $operation.done) {
                    $job.Phase = "wait"
                    $job.NextCheck = $now.AddSeconds($CheckSeconds)
                    continue
                }
                if (-not ($operation.response -and $operation.response.assetId)) {
                    $problem = "Roblox could not process the file: $($operation | ConvertTo-Json -Depth 5 -Compress)"
                    # Now and then Roblox fails to process a good file, and the next try works.
                    $tries = if ($problem -like '*"message":"Unknown Error"*') { 3 } else { 0 }
                    Retry-Later $job $problem $tries $active
                    continue
                }

                $modelId = "$($operation.response.assetId)"
                $item = $job.Item
                if ($job.Pieces) {
                    # Every piece of a kit file shares its id; the game finds each by name.
                    foreach ($p in $job.Pieces) {
                        $key = "$($p.kind)|$($p.name)"
                        $existing = $byKey[$key]
                        if ($existing) { $entries.Remove($existing) }
                        $entry = [pscustomobject]@{ kind = $p.kind; name = $p.name; file = $p.file; hash = $p.hash; modelId = $modelId; owner = $Owner; bundle = $job.Hash }
                        [void]$entries.Add($entry)
                        $byKey[$key] = $entry
                    }
                    Remove-Item -LiteralPath $item.path -ErrorAction SilentlyContinue
                } else {
                    $key = "$($item.kind)|$($item.name)"
                    $existing = $byKey[$key]
                    if ($existing) { $entries.Remove($existing) }
                    $entry = [pscustomobject]@{ kind = $item.kind; name = $item.name; file = $item.file; hash = $job.Hash; modelId = $modelId; owner = $Owner }
                    [void]$entries.Add($entry)
                    $byKey[$key] = $entry
                }
                $changes += "$($item.kind) $($item.name)"
                $unsaved = $true
                [void]$active.Remove($job)
                $done++
                Write-Host "  [$done/$total] $($item.file): done ($modelId)." -ForegroundColor Green
            }

            if ($unsaved -and ((Get-Date) - $lastSave).TotalSeconds -ge 3) { Save-Ids }
            Start-Sleep -Milliseconds 200
        }
    } finally {
        # Runs even when the window is stopped with Ctrl+C, so finished ids are kept.
        if ($unsaved) { Save-Ids }
        $client.Dispose()
    }
    if ($failed -gt 0) {
        Write-Host "`n$failed file(s) failed. Run upload-meshes.cmd again to retry them." -ForegroundColor Yellow
    }
}

# Meshes whose file is gone from this PC stay in the game unless Noah says so,
# so cloning the repo on a new PC doesn't wipe them.
$foundKeys = @{}
foreach ($item in $found) { $foundKeys["$($item.kind)|$($item.name)"] = $true }
foreach ($entry in @($entries)) {
    if ($Only) { break } # the other folders weren't looked at
    if (-not $foundKeys["$($entry.kind)|$($entry.name)"]) {
        if (Confirm-Yes "$($entry.file) is no longer in the meshes folder. Take it out of the game?") {
            $entries.Remove($entry)
            $changes += "removed $($entry.kind) $($entry.name)"
        }
    }
}

# Anything the group doesn't own by now either failed or has no file on this PC.
$left = @($entries | Where-Object { $_.owner -ne $Owner -and ((-not $Only) -or $_.kind -eq $onlyKind) })
if ($left.Count -gt 0) {
    Write-Host "`n$($left.Count) model(s) in the game don't belong to the group yet:" -ForegroundColor Yellow
    foreach ($entry in $left) { Write-Host "  $($entry.file)" -ForegroundColor Yellow }
}

if ($changes.Count -eq 0) {
    if ($failed -gt 0) {
        Write-Host "`nNothing was uploaded." -ForegroundColor Yellow
    } else {
        Write-Host "`nNothing new to upload." -ForegroundColor Green
    }
    # The game files are always rebuilt from uploads.json, so they can't stay
    # broken or behind. This also commits ids saved by a run that was stopped.
    [void](Write-Luau $entries)
    [void](Write-Pictures $entries)
    Save-ToGit "save the ids from an earlier run"
    exit 0
}

Step "Saving the ids"
Save-Ids
Write-Host "Updated meshes/uploads.json, src/shared/MeshUploads.luau and src/first/Pictures.luau."
$summary = if ($changes.Count -gt 6) { "$($changes.Count) files" } else { $changes -join ", " }
Save-ToGit $summary
Write-Host "`nIf Rojo is running, the game picks up the new meshes the next time you press Play."
