# Compare the live DBY boot partitions with retained full-size images.
[CmdletBinding()]
param(
    [string]$Adb = 'D:\Program Files\platform-tools\adb.exe',
    [string]$Serial = 'YOUR_DEVICE_SERIAL',
    [string]$CandidatePath,
    [string]$CandidateSha256
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$project = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$paths = [ordered]@{
    recovery = 'outputs\flash-readiness\backup\recovery.live.img'
    recovery_ramdisk = 'outputs\baseline-20261107\recovery_ramdisk.img'
    boot = 'outputs\baseline-20261107\boot.img'
    ramdisk = 'outputs\baseline-20261107\ramdisk.img'
    dtbo = 'outputs\baseline-20261107\dtbo.img'
}
if ([bool]$CandidatePath -ne [bool]$CandidateSha256) {
    throw 'Provide both the inspected recovery_ramdisk path and its recorded SHA-256.'
}

$baseline = @{}
foreach ($name in $paths.Keys) {
    $file = Get-Item -LiteralPath (Join-Path $project $paths[$name])
    $baseline[$name] = @{
        Size = $file.Length
        Sha256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    }
}
if ($CandidatePath) {
    if ($CandidateSha256 -cnotmatch '^[a-fA-F0-9]{64}$') {
        throw 'Invalid recorded candidate SHA-256.'
    }
    $candidate = Get-Item -LiteralPath $CandidatePath
    if ($candidate.Length -ne $baseline['recovery_ramdisk'].Size) {
        throw 'Candidate byte length differs from the recovery_ramdisk baseline.'
    }
    $actual = (Get-FileHash -LiteralPath $candidate.FullName -Algorithm SHA256).Hash
    if ($actual -ine $CandidateSha256) {
        throw 'Candidate SHA-256 differs from the recorded value.'
    }
    Write-Output ("CANDIDATE {0} {1}" -f $candidate.Length, $actual.ToLowerInvariant())
}

function Invoke-AdbShell {
    param([string]$Command)
    $output = & $Adb -s $Serial shell $Command
    if ($LASTEXITCODE -ne 0) {
        throw "ADB shell exited $LASTEXITCODE."
    }
    $output
}
if ((Invoke-AdbShell 'getprop ro.product.model') -notmatch '^DBY[-_]W09$') {
    throw 'The connected device model is not DBY-W09.'
}
if ((Invoke-AdbShell 'getprop sys.boot_completed') -ne '1') {
    throw 'The DBY system has not completed its current boot.'
}

$readback = @'
set -eu
for part in recovery recovery_ramdisk boot ramdisk dtbo; do
    node=/dev/block/by-name/$part
    [ -b "$node" ]
    size=$(blockdev --getsize64 "$node")
    digest=$(sha256sum "$node")
    printf 'PART %s %s %s\n' "$part" "$size" "${digest%% *}"
done
'@
$encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($readback.Replace([string][char]13,'')))
$rows = @(Invoke-AdbShell "su --no-pty -c 'echo $encoded | base64 -d | /system/bin/sh'")

$seen = @{}
foreach ($row in $rows) {
    if ($row -cnotmatch '^PART (?<Partition>[a-z_]+) (?<Size>[0-9]+) (?<Sha256>[a-f0-9]{64})$') {
        throw 'Unexpected partition readback record.'
    }
    $name = $Matches.Partition
    if (!$baseline.ContainsKey($name) -or $seen.ContainsKey($name)) {
        throw "Unexpected or duplicate partition $name."
    }
    if ([long]$Matches.Size -ne $baseline[$name].Size -or $Matches.Sha256 -cne $baseline[$name].Sha256) {
        throw "Live partition $name differs from the retained baseline."
    }
    $seen[$name] = $true
    Write-Output $row
}
if ($seen.Count -ne $baseline.Count) {
    throw 'Missing partition readback records.'
}
Write-Output 'BASELINE_MATCH'
