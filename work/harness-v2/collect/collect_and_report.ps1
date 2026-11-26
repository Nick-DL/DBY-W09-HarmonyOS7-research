# harness-v2 one-shot evidence collector + analyzer (run by the Lead, never by the builder).
#
# What it does:
#   1. waits for Android to come back (short 1.5 s polling instead of 3 s), then
#   2. pulls /cache/h7-bringup in ONE adb round-trip (tar stream via adb exec-out,
#      binary-safe through Start-Process redirection; falls back to per-file cat),
#   3. pulls misc-stage ring, device properties, ls -la, optional param readback,
#   4. runs collect/analyze_evidence.py (WSL python3) to produce report.md +
#      findings.json + screen.png + procs.csv + kmsg-events.txt + summary.txt.
#
# It only READS from the device (adb shell getprop / ls / dd of misc / param get /
# tar of /cache). It never flashes, reboots, pushes or writes any partition.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File work\harness-v2\collect\collect_and_report.ps1 -Tag h7-mp1
#   powershell -ExecutionPolicy Bypass -File ...\collect_and_report.ps1 -Tag h7-mp1 -Image <img> -BootWaitSec 120
#   # offline re-analysis of already-pulled evidence:
#   powershell ... -Tag old-ds59 -SkipPull -RawDir outputs\candidate-h7-ds59
#
param(
    [Parameter(Mandatory = $true)][string]$Tag,
    [string]$Image = "",
    [string]$Serial = 'YOUR_DEVICE_SERIAL',
    [string]$OutDir = "",
    [string]$RawDir = "",
    [switch]$SkipPull,
    [int]$BootWaitSec = 150,
    [string[]]$ParamKeys = @('persist.init.bootevent.enable', 'bootevent.boot.completed', 'h7.start.samgr', 'h7.start.probeA'),
    [string]$Adb = 'D:\Program Files\platform-tools\adb.exe',
    [string]$WslDistro = 'Ubuntu'
)
$ErrorActionPreference = 'Continue'
$Proj = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
if (-not $OutDir) { $OutDir = Join-Path $Proj "work\harness-v2\runs\$Tag" }
$Raw = if ($RawDir) { (Resolve-Path $RawDir).Path } else { Join-Path $OutDir 'raw' }
New-Item -ItemType Directory -Force -Path $OutDir, $Raw | Out-Null
$PullLog = Join-Path $OutDir 'pull.log'
$AnalyzeLog = Join-Path $OutDir 'analyze.log'

function Log([string]$m) {
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m
    Write-Host $line
    Add-Content -Path $PullLog -Value $line
}
function To-WslPath([string]$p) {
    $full = [System.IO.Path]::GetFullPath($p)
    $d = $full.Substring(0, 1).ToLower()
    $rest = $full.Substring(2) -replace '\\', '/'
    return "/mnt/$d$rest"
}
function AdbText([string]$args) {
    $out = & $Adb -s $Serial @($args.Split(' ', 2)[0..1]) 2>&1 | Out-String
    return $out
}
function Run-Adb([string[]]$argArr) {
    return (& $Adb -s $Serial @argArr 2>&1 | Out-String)
}
function Pull-ExecOut([string]$remoteCmd, [string]$dst) {
    # binary-safe: redirect the child process stdout straight to a file
    $errFile = "$dst.err"
    $p = Start-Process -FilePath $Adb -ArgumentList (@('-s', $Serial, 'exec-out') + $remoteCmd.Split(' ', 1)) `
        -RedirectStandardOutput $dst -RedirectStandardError $errFile -NoNewWindow -PassThru -Wait
    $size = if (Test-Path $dst) { (Get-Item $dst).Length } else { 0 }
    return @{ exit = $p.ExitCode; size = $size; err = $(if (Test-Path $errFile) { (Get-Content $errFile -Raw) } else { '' }) }
}
function Pull-FileFallback([string]$name) {
    $dst = Join-Path $Raw (Join-Path 'cache-h7-bringup' $name)
    New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
    $r = Pull-ExecOut "su --no-pty -c 'cat /cache/h7-bringup/$name'" $dst
    return $r
}

# ------------------------------------------------------------------ 1) wait + pull
$t0 = Get-Date
if (-not $SkipPull) {
    Log "collect tag=$Tag serial=$Serial image=$Image"
    if (-not (Test-Path $Adb)) { Log "ABORT: adb not found: $Adb"; exit 2 }
    $deadline = $t0.AddSeconds($BootWaitSec)
    $booted = $false
    while ((Get-Date) -lt $deadline) {
        $dev = Run-Adb @('devices')
        if ($dev -match "$Serial\s+device") {
            $bc = (Run-Adb @('shell', 'getprop', 'sys.boot_completed')).Trim()
            if ($bc -eq '1') { $booted = $true; break }
        }
        Start-Sleep -Milliseconds 1500
    }
    $waitS = [int]((Get-Date) - $t0).TotalSeconds
    Log "android boot_completed=$booted after ${waitS}s"
    if (-not $booted) {
        Log "WARN: Android not confirmed booted; will still try to pull (device may be in fastboot/recovery)"
    } else {
        # ONE round-trip: stream a tar of /cache/h7-bringup through adb exec-out
        $tar = Join-Path $Raw 'h7-bringup.tar'
        $r = Pull-ExecOut "su --no-pty -c 'tar cf - -C /cache h7-bringup'" $tar
        Log "tar pull: exit=$($r.exit) size=$($r.size) err=$($r.err.Trim())"
        $ok = ($r.size -gt 1024)
        if ($ok) {
            $wslTar = To-WslPath $tar
            $wslRaw = To-WslPath $Raw
            $ex = & wsl -d $WslDistro -u root -- tar -xf $wslTar -C $wslRaw 2>&1 | Out-String
            $list = & wsl -d $WslDistro -u root -- tar -tf $wslTar 2>&1 | Out-String
            Log "tar extract: $($ex.Trim()) ; entries=$(@($list -split "`n").Count)"
            if ($ex -match 'error|cannot') { $ok = $false }
        }
        if (-not $ok) {
            Log "tar pull failed -> per-file fallback"
            $names = @('h7-kmsg-ds.txt', 'h7-snap-ds.txt', 'preinit-status.txt', 'hilog.bin', 'hilog.txt',
                'fb-snap.ppm', 'diag.txt', 'h7-ds.log', 'h7hook.log')
            $names += (Run-Adb @('shell', "su --no-pty -c 'ls /cache/h7-bringup 2>/dev/null'")) -split "`n" |
                Where-Object { $_ -match '^(param-|probe-)' } | ForEach-Object { $_.Trim() }
            foreach ($n in ($names | Select-Object -Unique)) {
                if (-not $n) { continue }
                $rr = Pull-FileFallback $n
                Log ("  fallback {0}: exit={1} size={2}" -f $n, $rr.exit, $rr.size)
            }
        }
        # text extras
        $misc = Run-Adb @('shell', "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=16 count=8 2>/dev/null | strings'")
        Set-Content -Path (Join-Path $Raw 'misc-strings.txt') -Value $misc
        $ls = Run-Adb @('shell', "su --no-pty -c 'ls -la /cache/h7-bringup /data/h7-bringup 2>&1'")
        Set-Content -Path (Join-Path $Raw 'device-ls.txt') -Value $ls
        $props = Run-Adb @('shell', 'getprop sys.boot_completed; getprop ro.build.version.release; date')
        Set-Content -Path (Join-Path $Raw 'bootprops.txt') -Value $props
        # optional param readback (read-only queries)
        if ($ParamKeys.Count -gt 0) {
            $pr = @()
            foreach ($k in $ParamKeys) {
                $v = Run-Adb @('shell', "su --no-pty -c 'param get $k 2>&1'")
                $pr += "$k = $($v.Trim())"
            }
            Set-Content -Path (Join-Path $Raw 'param-readback.txt') -Value ($pr -join "`n")
        }
        Log "pull phase done in $([int]((Get-Date)-$t0).TotalSeconds)s"
    }
} else {
    Log "SkipPull: analyzing existing evidence at $Raw"
}

# ------------------------------------------------------------------ 2) analyze
$an = Join-Path $Proj 'work\harness-v2\collect\analyze_evidence.py'
$testLog = Join-Path $Proj "outputs\flash-readiness\test-$Tag.log"
$anArgs = @('--evidence', (To-WslPath $Raw), '--out', (To-WslPath $OutDir), '--tag', $Tag)
if ($Image) { $anArgs += @('--image', (To-WslPath $Image)) }
if (Test-Path $testLog) { $anArgs += @('--test-log', (To-WslPath $testLog)) }
    else { Log "note: test-runner log not found: $testLog" }
$cmd = 'python3 ' + (To-WslPath $an) + ' ' + (($anArgs | ForEach-Object { if ($_ -match '\s') { "'$_'" } else { $_ } }) -join ' ')
Log "analyze: wsl python3 $($anArgs -join ' ')"
$anOut = & wsl -d $WslDistro -u root -- bash -lc $cmd 2>&1 | Out-String
Set-Content -Path $AnalyzeLog -Value $anOut
Write-Host $anOut

$report = Join-Path $OutDir 'report.md'
$summary = Join-Path $OutDir 'summary.txt'
if (Test-Path $summary) { Write-Host "`n===== summary ====="; Get-Content $summary | Write-Host }
Write-Host "`nreport : $report"
Write-Host "screen : $(Join-Path $OutDir 'screen.png')"
Write-Host "raw    : $Raw"
Write-Host "pull   : $PullLog"
exit 0
