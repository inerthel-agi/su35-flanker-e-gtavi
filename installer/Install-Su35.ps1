[CmdletBinding()]
param([string]$Target, [switch]$VerifyOnly, [switch]$Uninstall)

$ErrorActionPreference = 'Stop'
Import-Module Microsoft.PowerShell.Utility -ErrorAction Stop
Set-StrictMode -Version Latest
$shared = @(
    'mods/platform/data/vehiclehandling.zmt'
    'mods/stream/rvr_generated/lights_and_vehicleinfo.zmt'
    'mods/stream/rvr_generated/rvr-generated.txt'
    'scripts/vehicle-workshop-identifiers.luau'
)
# Digests come from the verified five-vehicle release and this standalone build.
$upgradeKeys = @(
    'e8f7ea8f044dada0491b8d82f1c4722a08c6abb7fbe8d33c127348fc3ca433f7,f0b46548cd29d628aa50be56d4cce47bddc2f96ad3b1cde930f46a7a051bd6a3,e9f2c254e8ef6a0ece1291bd867ebd60ec5e8e021857e8822d00ab3883e95971,5316df5caf0c83acfc8b573adc035f57386329f0878ed5126a015d8590fe42a8'
    'e67a5c73d745e8fc40b78f6dd877685dd66d46efee365a9c91f90045f41fc51c,80ca60cb8cefc33dbcc883befbb65572459d1f74b4e38ce831ab3b4a41a2e2b4,ec0c1ed1621e797112e6899d78534c92efc9e1adfedeff1ba186802a6aa4db6e,bbbf227184244eb511abf075391a29b870fae1501b817fff77d9c89706dcb5f7'
)
function Get-Su35Digest([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Confirm-Su35Path([string]$Root, [string]$Relative) {
    $path = $Root
    foreach ($name in $Relative.Split('/')) {
        $path = Join-Path $path $name
        if (Test-Path -LiteralPath $path) {
            $entry = Get-Item -LiteralPath $path -Force
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Link or junction found at $path" }
        }
    }
    return $path
}
function Merge-Su35Names([string]$Path, $Patch) {
    # Insert only missing keys. Keep the original text, including BOM, escaping,
    # whitespace, arbitrary-precision numbers and every unrelated section.
    $utf8 = [Text.UTF8Encoding]::new($false,$true)
    $text = '{"schema_version":6,"vehicles":{}}'
    if ([IO.File]::Exists($Path)) { $text = $utf8.GetString([IO.File]::ReadAllBytes($Path)) }
    $json = $text.TrimStart([char]0xFEFF)
    if ($json -notmatch '^\s*\{') { throw 'Invalid Menyoo names.json root' }
    try { $doc = ConvertFrom-Json -InputObject $json -ErrorAction Stop }
    catch { throw 'Invalid Menyoo names.json. No changes were made.' }
    $section = $doc.PSObject.Properties['vehicles']
    $known = @{}
    if ($null -ne $section) {
        if ($section.Name -cne 'vehicles' -or $null -eq $section.Value -or
            $section.Value.GetType().FullName -ne 'System.Management.Automation.PSCustomObject') {
            throw 'Menyoo names.json requires a vehicles object'
        }
        foreach ($prop in $section.Value.PSObject.Properties) {
            $id = $prop.Name.Trim() -replace '^0[xX]', ''
            $known[$id] = $true
        }
    }
    $rows = @()
    foreach ($pair in $Patch.PSObject.Properties) {
        $hash = $pair.Name.Substring(2)
        $decimal = [Convert]::ToUInt64($hash,16).ToString()
        if ($known.ContainsKey($hash) -or $known.ContainsKey($decimal)) { continue }
        $rows += ('"' + $pair.Name + '": ' + (ConvertTo-Json -InputObject $pair.Value -Compress))
    }
    if ($rows.Count -eq 0) { return }
    $newline = [Environment]::NewLine
    if ($text.Contains([char]10) -and -not $text.Contains(([string][char]13+[char]10))) { $newline = [string][char]10 }
    $rowsText = $newline + '    ' + ($rows -join (','+$newline+'    '))
    if ($null -eq $section) {
        $at = $text.IndexOf('{') + 1
        $insert = $newline + '  "vehicles": {' + $rowsText + $newline + '  }'
        if (@($doc.PSObject.Properties).Count) { $insert += ',' }
    } else {
        # Quoted values may themselves contain braces or the word vehicles.
        $token = [regex]::Match($text,'"(?>[^"\\]+|\\.)*"|[{}\[\]]')
        $depth = 0
        $at = -1
        while ($token.Success) {
            $ch = $token.Value[0]
            if ($ch -eq '{' -or $ch -eq '[') { $depth++ }
            elseif ($ch -eq '}' -or $ch -eq ']') { $depth-- }
            elseif ($depth -eq 1 -and $token.Value -ceq '"vehicles"') {
                $next = $token.NextMatch()
                if ($next.Success -and $next.Value -eq '{' -and
                    $text.Substring($token.Index+$token.Length,$next.Index-$token.Index-$token.Length).Trim() -eq ':') {
                    if ($at -ge 0) { throw 'Duplicate Menyoo vehicles section' }
                    $at = $next.Index + 1
                }
            }
            $token = $token.NextMatch()
        }
        if ($at -lt 0) { throw 'Cannot locate the root Menyoo vehicles object' }
        $insert = $rowsText
        if ($known.Count) { $insert += ',' }
    }
    $result = $text.Insert($at,$insert)
    $after = ConvertFrom-Json -InputObject ($result.TrimStart([char]0xFEFF)) -ErrorAction Stop
    $oldCount = 0
    if ($null -ne $section) { $oldCount = @($section.Value.PSObject.Properties).Count }
    if (@($after.vehicles.PSObject.Properties).Count -ne ($oldCount+$rows.Count)) {
        throw 'Menyoo entry count mismatch'
    }
    return ,($utf8.GetBytes($result))
}

function Confirm-Su35Idle {
    $running = Get-Process -Name 'game_scarlett_master','darner','vodka','vodka-continued','vodka-native','hustler','hustler_game','gtavi','gta6','tequila' -ErrorAction SilentlyContinue
    foreach ($process in $running) {
        $exe = $process.Path
        if (-not $exe -or $exe.StartsWith($root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) {
            throw 'Close the selected runner and game first.'
        }
    }
}
# This resolver belongs to the embedded, SHA-256 checked aircraft package.
# The shared transaction and Menyoo merge functions come from Install-Su35.ps1.
$manifest = Join-Path $PSScriptRoot 'files.json'
$files = Get-Content -LiteralPath $manifest -Raw -Encoding UTF8 | ConvertFrom-Json
$checks = @{}
foreach ($line in Get-Content -LiteralPath (Join-Path $PSScriptRoot 'SHA256SUMS.txt')) {
    if ($line -cnotmatch '^([a-f0-9]{64})  ([a-zA-Z0-9_.\-/]+)$' -or $checks.ContainsKey($Matches[2]) -or $Matches[2].Split('/') -contains '..') {
        throw 'Invalid checksum list'
    }
    $checks[$Matches[2]]=$Matches[1]
}
if ($checks.Count -ne ($files.PSObject.Properties.Name.Count+1) -or $checks['files.json'] -cne (Get-Su35Digest $manifest)) {
    throw 'Manifest checksum mismatch'
}
foreach ($entry in $files.PSObject.Properties) {
    if ($checks[$entry.Name] -cne $entry.Value -or (Get-Su35Digest (Confirm-Su35Path $PSScriptRoot $entry.Name)) -cne $entry.Value) {
        throw "Package checksum mismatch for $($entry.Name)"
    }
}
$config=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'aircraft.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$kind=$config.kind
if ($kind -notin 'su35','su57','f16','f15e','rafaleb','maus') { throw 'Incorrect vehicle identity' }
$f16=$kind -eq 'f16'
$fleet=$false
$catalog=@{}
$catalog[$config.model]=$config.count
$cards=@{}
$cards[$config.model]=$config.card
if ($kind -eq 'maus') {
    $catalog['maus_desert']=0
    $cards['maus_desert']=$config.desertCard
}
$menuFiles=@('Menyoo/vehicles.json')
$menuPatch=(Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Menyoo/vehicles.json') -Raw -Encoding UTF8 | ConvertFrom-Json).vehicles
foreach ($card in $cards.Values) {
    $image="Menyoo/Previews/vehicles/$card.png"
    if (-not $checks.ContainsKey($image) -or $menuPatch.PSObject.Properties.Name -cnotcontains ('0x'+$card)) {
        throw 'Missing vehicle name or preview.'
    }
    $menuFiles+=$image
}
$runtime=@($files.PSObject.Properties.Name -cmatch '^(mods|scripts|plugins|menyooStuff/plugins)/')
if ($runtime.Count -ne $config.fileCount -or @($menuPatch.PSObject.Properties).Count -ne $cards.Count) {
    throw 'Incomplete vehicle package'
}
Write-Output "Verified package manifest for $($config.model)"
if ($VerifyOnly) { return }
$dest=Get-Item -LiteralPath $Target -Force
if (-not $dest.PSIsContainer -or $dest.FullName -eq $PSScriptRoot) { throw 'Select a separate runner directory.' }
for ($p=$dest; $null -ne $p; $p=$p.Parent) {
    if ($p.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Runner path contains a junction.' }
}
$root=$dest.FullName
if (-not [IO.File]::Exists((Confirm-Su35Path $root 'vise_core.dll'))) { throw 'Missing vise_core.dll' }
Confirm-Su35Idle
if (-not $Uninstall) {
    $bundle=Confirm-Su35Path $root 'vise-bundle.json'
    if (-not [IO.File]::Exists($bundle) -or (Get-Content -LiteralPath $bundle -Raw | ConvertFrom-Json).target_build -ne '1.0.2.1') {
        throw 'Select the VISE runner for GTA VI 1.0.2.1.'
    }
    $version=Confirm-Su35Path $root 'menyooStuff/version.txt'
    if (-not [IO.File]::Exists($version) -or [IO.File]::ReadAllText($version).Trim() -ne 'v4.3.2') {
        throw 'Menyoo DX12 4.3.2 is required for the vehicle menus.'
    }
}
$backupDir=".$kind-backups"
$stateFile=Confirm-Su35Path $root "$backupDir/$kind.json"
$namesKey='menyooStuff/names.json'
$paired=$false
$sources=@{}
$otherName='package installed last'
$vehicles=Confirm-Su35Path $root 'mods/stream/vehicles'
$folders=@()
if (Test-Path -LiteralPath $vehicles) {
    $folders=@(Get-ChildItem -LiteralPath $vehicles -Directory -Force | ForEach-Object {
        if ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked vehicle directory.' }
        $_.Name
    })
}
$actual=@{}
foreach ($rel in $shared) {
    $file=Confirm-Su35Path $root $rel
    if ([IO.File]::Exists($file)) { $actual[$rel]=Get-Su35Digest $file }
}
function Test-Catalog($Profile) {
    foreach ($rel in $shared) {
        if ($actual[$rel] -cne $Profile.files.$rel) {return $false}
    }
    return $true
}
function Test-PrivateFiles($Variant) {
    foreach ($entry in $Variant.PSObject.Properties) {
        $file=Confirm-Su35Path $root $entry.Name
        if (-not [IO.File]::Exists($file) -or (Get-Su35Digest $file) -cnotin @($entry.Value)) {return $false}
    }
    return $true
}
function Test-Su35ReceiptPackage([string]$Digest) {
    return ($Digest -ceq $checks['files.json'] -or $config.receipts -ccontains $Digest)
}
function Expand-AircraftCatalog([string]$Relative,[string]$Expected) {
    # The embedded index contains pairs of little-endian 32-bit offsets and lengths.
    $out=Confirm-Su35Path $PSScriptRoot $Relative
    $index=[IO.File]::ReadAllBytes((Confirm-Su35Path $PSScriptRoot ($Relative+'.index')))
    if (-not $index.Length -or $index.Length%8 -ne 0) {throw 'Invalid catalog index.'}
    $pool=[IO.File]::OpenRead((Confirm-Su35Path $PSScriptRoot 'compat/blocks.bin'))
    try {
        $stream=[IO.File]::Open($out,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        try {
            $buffer=[byte[]]::new(32768)
            for ($i=0; $i -lt $index.Length; $i+=8) {
                $offset=[BitConverter]::ToUInt32($index,$i)
                $length=[BitConverter]::ToUInt32($index,$i+4)
                if ($length -lt 1 -or $length -gt $buffer.Length -or [long]$offset+$length -gt $pool.Length) {throw 'Invalid catalog block.'}
                if ($pool.Position -ne $offset) { $pool.Position=$offset }
                if ($pool.Read($buffer,0,$length) -ne $length) {throw 'Incomplete catalog block.'}
                $stream.Write($buffer,0,$length)
            }
        } finally { $stream.Dispose() }
    } finally { $pool.Dispose() }
    if ((Get-Su35Digest $out) -cne $Expected) {throw "Catalog checksum mismatch: $Relative"}
}
$active=@()
if ($actual.Count) {
    if ($actual.Count -ne 4) {throw 'Partial shared catalog detected.'}
    $matched=@($config.catalogs | Where-Object { Test-Catalog $_ })
    if ($matched.Count -ne 1) {
        throw 'This Workshop catalog is not supported. No vehicles were replaced. Choose a compatible VISE folder.'
    }
    $profile=$matched[0]
    $active=@($profile.models)
    $foreign=@($folders | Where-Object { $_ -cnotin $active })
    if ($profile.code -eq 'fleet' -and 'f16falcon' -in $active) {
        # The old name can survive as an inactive folder beside the fleet version.
        $foreign=@($foreign | Where-Object { $_ -cne 'f16falcon_gta5' })
    }
    if ($foreign.Count -or @($active | Where-Object { $_ -cnotin $folders }).Count) {
        throw 'Workshop folders do not match the active catalog. No files were changed.'
    }
    $owns=$config.model -cin $active -or ($f16 -and 'f16falcon' -cin $active)
    $hudOnly=$false
    if ($profile.code -eq 'fleet') {
        # A larger fleet owns its own registries. Verify the requested plane only.
        if (-not $owns -or -not (Test-PrivateFiles $config.fleetFiles)) {
            throw 'The vehicle differs from the supported fleet version. The fleet was left intact.'
        }
        if ($kind -eq 'su57') {
            $hud='scripts/su57_hud.luau'
            $installed=Confirm-Su35Path $root $hud
            if ([IO.File]::Exists($installed) -and (Get-Su35Digest $installed) -cne $checks[$hud]) {
                throw 'Refusing to overwrite a modified Su-57 HUD.'
            }
            $hudOnly=$Uninstall -or -not [IO.File]::Exists($installed)
        }
        if (-not $hudOnly) {
            if ($Uninstall) {throw 'This vehicle belongs to the fleet. Use its original installer for removal.'}
            Write-Output 'Already installed. Verified the vehicle in the existing fleet. No files changed.'
            return
        }
        # The standalone installer owns only this missing HUD, never the existing plane.
        Write-Output 'HUD only. Existing fleet aircraft files are preserved.'
        $runtime=@($hud)
        $shared=@()
        $catalog=@{}
        $menuFiles=@()
        $menuPatch=[pscustomobject]@{}
    } else {
        foreach ($plane in $active) {
            $valid=$false
            foreach ($variant in $config.private.$plane) {
                if ($plane -eq 'su57' -and $variant.PSObject.Properties.Name -cnotcontains 'scripts/su57_hud.luau' -and
                    [IO.File]::Exists((Confirm-Su35Path $root 'scripts/su57_hud.luau'))) {continue}
                if ($plane -eq 'su35' -and (($profile.code.Split('-') -contains '35b') -eq
                    ($variant.PSObject.Properties.Name -contains 'scripts/su35_payloads.luau'))) {continue}
                if (Test-PrivateFiles $variant) { $valid=$true;break }
            }
            if (-not $valid) {
                if ($Uninstall -and $plane -eq $config.model) {throw "Modified since installation: $plane"}
                if ($plane -eq 'f16falcon_gta5') {throw 'Incompatible F-16 package. No changes were made.'}
                throw "Incompatible or modified vehicle files for $plane. No changes were made."
            }
        }
        $code=$profile.code
        if (-not $owns) {
            if ($Uninstall) {throw 'This vehicle is not installed.'}
            $code=(@($profile.code.Split('-')) + $config.id | Sort-Object) -join '-'
        }
        if ($owns -and -not $Uninstall) {
            Write-Output 'Already installed. Verified vehicle and active catalog. No files changed.'
            return
        }
        if ($owns -and $Uninstall -and $active.Count -gt 1 -and [IO.File]::Exists($stateFile)) {
            $state=Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json
            if (@($state.rows | Where-Object { $_.path -in $shared -and $_.after -cne $actual[$_.path] }).Count) {
                throw 'Uninstall the most recently added package first. It owns the shared catalog.'
            }
        }
        if ($code -ne $config.id) {
            if ($code -cnotin $config.outputs) {throw 'No compatible combined catalog. Existing vehicles have been preserved.'}
            $paired=$true
            $pins=$profile.files
            $selected=@($config.catalogs | Where-Object { $_.code -ceq $code })
            if ($selected.Count -ne 1) {throw 'Ambiguous catalog selection.'}
            foreach ($rel in $shared) {
                $sources[$rel]="compat/$code/$([IO.Path]::GetFileName($rel))"
                $checks[$rel]=$selected[0].files.$rel
                if ($rel.EndsWith('.zmt')) {
                    if (-not $Uninstall) { Expand-AircraftCatalog $sources[$rel] $checks[$rel] }
                } elseif ($checks[$sources[$rel]] -cne $checks[$rel]) { throw "Catalog mismatch for $rel" }
            }
        }
    }
} elseif ($folders.Count) {
    throw "Refusing foreign Workshop vehicle $($folders[0]) without a complete catalog."
}
$allowed=$runtime+@($namesKey)+@($menuFiles | Where-Object { $_ -like '*.png' } | ForEach-Object { $_.Replace('Menyoo/','menyooStuff/') })
if (-not $catalog.Count) { $allowed=$runtime }

function Restore-Su35Install($state) {
    if ($state.kind -cne $kind -or $state.id -cnotmatch '^[a-f0-9]{32}$' -or
        -not (Test-Su35ReceiptPackage $state.package)) { throw 'Wrong uninstall receipt or version' }
    if ($paired -and @($state.rows | Where-Object { $_.path -in $shared -and $_.after -cne $checks[$_.path] }).Count) {
        throw "Remove the $otherName first. The most recently added aircraft owns the shared catalog."
    }
    $seen = @{}
    foreach ($row in $state.rows) {
        $rel = $row.path
        if ($rel -cnotin $allowed -or $seen.ContainsKey($rel)) { throw 'Unexpected receipt path' }
        $seen[$rel] = $true
        $path = Confirm-Su35Path $root $rel
        if ($rel -in $runtime -and $row.after -cne $checks[$rel]) { throw "Receipt mismatch for $rel" }
        if ((Get-Su35Digest $path) -cne $row.after) { throw "Modified since installation: $rel" }
        if ($row.before) {
            if ($rel -notin $shared -and $rel -ne $namesKey) { throw 'Unexpected backup path' }
            $original = Confirm-Su35Path $root ($backupDir+'/'+$state.id+'/'+$rel)
            if ((Get-Su35Digest $original) -cne $row.before) { throw "Damaged backup for $rel" }
        }
    }
    foreach ($rel in $shared) {
        if ((Get-Su35Digest (Confirm-Su35Path $root $rel)) -cne $checks[$rel]) { throw 'A different catalog is active.' }
    }
    $undo = Confirm-Su35Path $root ($backupDir+'/'+[guid]::NewGuid().ToString('N'))
    $changed = @()
    Confirm-Su35Idle
    try {
        foreach ($row in $state.rows) {
            $rel = $row.path
            $path = Confirm-Su35Path $root $rel
            $copy = Join-Path $undo $rel
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($copy))
            [IO.File]::Move($path,$copy)
            $changed += $rel
            if ((Get-Su35Digest $copy) -cne $row.after) { throw "Concurrent change to $rel" }
            if ($row.before) {
                $original = Confirm-Su35Path $root ($backupDir+'/'+$state.id+'/'+$rel)
                [IO.File]::Copy($original,$path,$false)
                if ((Get-Su35Digest $path) -cne $row.before) { throw "Restore failed for $rel" }
            }
        }
        [IO.File]::Move($stateFile,(Join-Path $undo 'receipt.json'))
    } catch {
        foreach ($rel in $changed) {
            [IO.File]::Copy((Join-Path $undo $rel),(Confirm-Su35Path $root $rel),$true)
        }
        throw
    }
    foreach ($model in $catalog.Keys) {
        foreach ($dir in "mods/stream/vehicles/$model/addon","mods/stream/vehicles/$model","mods/textures/$model") {
            $path = Confirm-Su35Path $root $dir
            if ([IO.Directory]::Exists($path) -and -not [IO.Directory]::GetFileSystemEntries($path).Length) {
                [IO.Directory]::Delete($path,$false)
            }
        }
    }
    Write-Output "Uninstalled $kind. Recovery copy in $undo"
}
if ($Uninstall) {
    if (-not [IO.File]::Exists($stateFile)) { throw 'No installation receipt for this package' }
    Restore-Su35Install (Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json)
    return
}
$pending = @()
$previous = @{}
foreach ($rel in $runtime) {
    $path = Confirm-Su35Path $root $rel
    if (Test-Path -LiteralPath $path) {
        if (-not [IO.File]::Exists($path)) { throw "Unexpected directory at $rel" }
        $previous[$rel] = Get-Su35Digest $path
        if ($previous[$rel] -eq $checks[$rel]) { continue }
        if ($rel -notin $shared) { throw "Refusing to overwrite modified private file $rel" }
    }
    $pending += $rel
}
$runtimeCount = $pending.Count
if ($f16 -and $runtimeCount -eq 0 -and -not (Test-Path -LiteralPath $stateFile)) {
    Write-Output 'Already installed. Preserving existing F-16 files and menu entries.'
    return
}
$savePaths = @()

$namesPath = Confirm-Su35Path $root $namesKey
if (Test-Path -LiteralPath $namesPath) {
    if (-not [IO.File]::Exists($namesPath)) { throw 'Invalid Menyoo names.json path' }
    $previous[$namesKey] = Get-Su35Digest $namesPath
}
$merged = Merge-Su35Names $namesPath $menuPatch
foreach ($model in $catalog.Keys) {
    $file = "Previews/vehicles/$($cards[$model]).png"
    $key = "menyooStuff/$file"
    $preview = Confirm-Su35Path $root $key
    if (Test-Path -LiteralPath $preview) {
        if (-not [IO.File]::Exists($preview)) { throw "Invalid Menyoo preview path $key" }
        continue
    }
    $sources[$key] = "Menyoo/$file"
    $checks[$key] = $checks[$sources[$key]]
    $pending += $key
}
if ($null -ne $merged) {
    $hasher = [Security.Cryptography.SHA256]::Create()
    try { $checks[$namesKey] = [BitConverter]::ToString($hasher.ComputeHash($merged)).Replace('-','').ToLowerInvariant() }
    finally { $hasher.Dispose() }
    $pending += $namesKey
    if ($previous.ContainsKey($namesKey)) { $savePaths += $namesKey }
}
$prior = @($shared | Where-Object { $previous.ContainsKey($_) } | ForEach-Object { $previous[$_] })
if (($paired -or $prior.Count) -and $prior.Count -ne 4) { throw 'Partial shared catalog detected' }
if ($prior.Count -and @($pending | Where-Object { $_ -in $shared }).Count) {
    if ($paired) {
        foreach ($rel in $shared) {
            if ($previous[$rel] -cne $pins.$rel) { throw "$otherName catalog changed at $rel" }
        }
    } elseif (-not $fleet -or ($prior -join ',') -notin $upgradeKeys) { throw 'Refusing incompatible or modified shared catalog' }
    $savePaths += @($pending | Where-Object { $_ -in $shared })
}
if (-not $pending.Count) { Write-Output 'Already installed. No changes.'; return }
if (Test-Path -LiteralPath $stateFile) { throw 'Uninstall the existing package before repairing it.' }
$id = [guid]::NewGuid().ToString('N')
$backup = Confirm-Su35Path $root ($backupDir+'/'+$id)
[void][IO.Directory]::CreateDirectory($backup)
$rows = @(foreach ($rel in $pending) {
    [PSCustomObject]@{path=$rel; before=$previous[$rel]; after=$checks[$rel]}
})
$receipt = [PSCustomObject]@{kind=$kind; id=$id; package=$checks['files.json']; rows=$rows}
$draft = Join-Path $backup 'receipt.json'
[IO.File]::WriteAllText($draft,($receipt | ConvertTo-Json -Depth 5))
if ($savePaths.Count) {
    foreach ($rel in $savePaths) {
        $copy = Join-Path $backup $rel
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($copy))
        [IO.File]::Copy((Join-Path $root $rel), $copy, $false)
        if ((Get-Su35Digest $copy) -ne $previous[$rel]) { throw "Backup verification failed for $rel" }
    }
    Write-Output "Backup: $backup"
}
$written = @()
Confirm-Su35Idle
try {
    foreach ($rel in $pending) {
        $path = Confirm-Su35Path $root $rel
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
        $tmp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
        try {
            if ($rel -eq $namesKey) {
                $stream = [IO.File]::Open($tmp,[IO.FileMode]::CreateNew)
                try { $stream.Write($merged,0,$merged.Length) } finally { $stream.Dispose() }
            } else {
                $source = if ($sources.ContainsKey($rel)) { $sources[$rel] } else { $rel }
                [IO.File]::Copy((Join-Path $PSScriptRoot $source),$tmp,$false)
            }
            if ((Get-Su35Digest $tmp) -ne $checks[$rel]) { throw "Copy failed for $rel" }
            if ($previous.ContainsKey($rel)) {
                if (-not $backup -or (Get-Su35Digest $path) -ne $previous[$rel]) { throw "Catalog changed at $rel" }
                [IO.File]::Replace($tmp,$path,($tmp+'.old'))
            } else {
                [IO.File]::Move($tmp,$path)
            }
            $written += $rel
            if ((Get-Su35Digest $path) -ne $checks[$rel]) { throw "Write failed for $rel" }
        } finally {
            foreach ($part in @($tmp,($tmp+'.old'))) {
                if ([IO.File]::Exists($part)) { [IO.File]::Delete($part) }
            }
        }
    }
    [IO.File]::Move($draft,$stateFile)
} catch {
    foreach ($rel in $written) {
        $path = Confirm-Su35Path $root $rel
        if ($previous.ContainsKey($rel)) {
            [IO.File]::Copy((Join-Path $backup $rel),$path,$true)
        } elseif ([IO.File]::Exists($path)) {
            [IO.File]::Delete($path)
        }
    }
    throw
}
Write-Output "Menyoo catalog updated: $($null -ne $merged). New previews: $(@($sources.Keys -like 'menyooStuff/*').Count)."
Write-Output "Installed $runtimeCount changed runtime files for $($catalog.Keys -join ', ')"
