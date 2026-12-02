# Builds PortKnocker.app for macOS (Apple Silicon and Intel) from Windows or any machine with the .NET SDK,
# and zips each one with the executable bit set so it launches after unzipping on a Mac.
#
#   powershell -ExecutionPolicy Bypass -File mac\build-mac.ps1
#
# Output: mac\dist\PortKnocker-<version>-macOS-AppleSilicon.zip and ...-macOS-Intel.zip
# The app is not signed with an Apple Developer ID; see mac\README.md for how to open it the first time.
param([string[]]$Runtimes = @("osx-arm64", "osx-x64"))
$ErrorActionPreference = "Stop"

$root    = $PSScriptRoot
$project = Join-Path $root "PortKnocker.Mac\PortKnocker.Mac.csproj"
$dist    = Join-Path $root "dist"
$work    = Join-Path $root "obj-pack"
$version = ([xml](Get-Content $project)).Project.PropertyGroup.Version | Where-Object { $_ } | Select-Object -First 1

Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $dist, $work | Out-Null

# ---- App icon (.icns made of PNGs) ----
$iconDir = Join-Path $work "icon"
& (Join-Path $root "tools\make-icon.ps1") -OutDir $iconDir
$icns = Join-Path $work "PortKnocker.icns"
$entries = [ordered]@{ icp4 = 16; icp5 = 32; ic11 = 32; ic12 = 64; ic07 = 128; ic13 = 256; ic08 = 256; ic14 = 512; ic09 = 512; ic10 = 1024 }
$ms = New-Object System.IO.MemoryStream
function Write-BE([System.IO.Stream]$s, [int]$v) { $b = [BitConverter]::GetBytes($v); [Array]::Reverse($b); $s.Write($b, 0, 4) }
$body = New-Object System.IO.MemoryStream
foreach ($k in $entries.Keys) {
    $png = [IO.File]::ReadAllBytes((Join-Path $iconDir "icon_$($entries[$k]).png"))
    $t = [Text.Encoding]::ASCII.GetBytes($k); $body.Write($t, 0, 4)
    Write-BE $body ($png.Length + 8); $body.Write($png, 0, $png.Length)
}
$m = [Text.Encoding]::ASCII.GetBytes("icns"); $ms.Write($m, 0, 4)
Write-BE $ms ($body.Length + 8); $body.WriteTo($ms)
[IO.File]::WriteAllBytes($icns, $ms.ToArray())

$plist = @"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>PortKnocker</string>
    <key>CFBundleDisplayName</key><string>PortKnocker</string>
    <key>CFBundleIdentifier</key><string>com.manuelmode.portknocker</string>
    <key>CFBundleExecutable</key><string>PortKnocker</string>
    <key>CFBundleIconFile</key><string>PortKnocker.icns</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>12.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>manuelmode</string>
</dict>
</plist>
"@

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

# macOS only honors the permission bits in a zip entry when the entry says it was made on Unix.
# .NET on Windows writes "made by MS-DOS", so patch the "version made by" host byte to 3 (Unix)
# in every central directory record.
function Set-ZipMadeByUnix([string]$path) {
    $b = [IO.File]::ReadAllBytes($path)
    $eocd = -1
    for ($i = $b.Length - 22; $i -ge 0; $i--) {
        if ($b[$i] -eq 0x50 -and $b[$i+1] -eq 0x4B -and $b[$i+2] -eq 5 -and $b[$i+3] -eq 6) { $eocd = $i; break }
    }
    if ($eocd -lt 0) { throw "Not a zip file: $path" }
    $count = [BitConverter]::ToUInt16($b, $eocd + 10)
    $pos = [BitConverter]::ToUInt32($b, $eocd + 16)
    for ($n = 0; $n -lt $count; $n++) {
        if ([BitConverter]::ToUInt32($b, $pos) -ne 0x02014b50) { throw "Bad central directory in $path" }
        $b[$pos + 5] = 3
        $pos += 46 + [BitConverter]::ToUInt16($b, $pos + 28) + [BitConverter]::ToUInt16($b, $pos + 30) + [BitConverter]::ToUInt16($b, $pos + 32)
    }
    [IO.File]::WriteAllBytes($path, $b)
}

foreach ($rid in $Runtimes) {
    $label = if ($rid -eq "osx-arm64") { "AppleSilicon" } else { "Intel" }
    $pub = Join-Path $work "publish-$rid"
    dotnet publish $project -c Release -r $rid --self-contained true -p:PublishSingleFile=false -p:UseAppHost=true -o $pub
    if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed for $rid" }

    # Assemble PortKnocker.app
    $app = Join-Path $work "$rid\PortKnocker.app"
    $macos = Join-Path $app "Contents\MacOS"; $res = Join-Path $app "Contents\Resources"
    New-Item -ItemType Directory -Force $macos, $res | Out-Null
    Copy-Item "$pub\*" $macos -Recurse -Exclude "*.pdb"
    Copy-Item $icns $res
    Set-Content -Path (Join-Path $app "Contents\Info.plist") -Value $plist -Encoding UTF8

    # Zip with Unix permissions (rwxr-xr-x for the executable, rw-r--r-- for everything else)
    $zip = Join-Path $dist "PortKnocker-$version-macOS-$label.zip"
    Remove-Item $zip -ErrorAction SilentlyContinue
    $archive = [IO.Compression.ZipFile]::Open($zip, "Create")
    try {
        $base = Split-Path $app
        foreach ($f in Get-ChildItem $app -Recurse -File) {
            $rel = $f.FullName.Substring($base.Length + 1).Replace('\', '/')
            $entry = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $f.FullName, $rel, "Optimal")
            $mode = if ($rel -eq "PortKnocker.app/Contents/MacOS/PortKnocker" -or $f.Name -eq "createdump") { 0x81ED } else { 0x81A4 }
            $entry.ExternalAttributes = $mode -shl 16
        }
    } finally { $archive.Dispose() }
    Set-ZipMadeByUnix $zip
    "Built $zip ($([math]::Round((Get-Item $zip).Length / 1MB)) MB)"
}
