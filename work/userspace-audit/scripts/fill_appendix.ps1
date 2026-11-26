$ErrorActionPreference = 'Stop'
$src = 'D:\MatePad11\HarmonyOS7-DBY-W09\work\userspace-audit\evidence\syscall-summary.txt'
$rep = 'D:\MatePad11\HarmonyOS7-DBY-W09\outputs\research\h7-userspace-kernel-requirements.md'
$rows = @()
foreach ($line in Get-Content $src) {
    if ($line -match '^\s*(\d+)\s+(YES|NO)\s+(\S+)\s+(.*)$') {
        $nr = [int]$matches[1]; $ok = $matches[2]; $name = $matches[3]
        $rows += [pscustomobject]@{ Nr=$nr; Ok=$ok; Name=$name }
    }
}
Write-Output "parsed rows: $($rows.Count)"
$rows = $rows | Sort-Object Nr -Unique
Write-Output "unique rows: $($rows.Count)"
# verify against expected: count of ld-musl lines
$libcCount = (Select-String -Path $src -Pattern 'ld-musl' | Where-Object { $_.Line -match '^\s+\d+' }).Count
Write-Output "libc rows in summary: $libcCount"
# build 4-column code block
$cols = 4
$per = [math]::Ceiling($rows.Count / $cols)
$lines = @()
for ($i = 0; $i -lt $per; $i++) {
    $parts = @()
    for ($c = 0; $c -lt $cols; $c++) {
        $idx = $c * $per + $i
        if ($idx -lt $rows.Count) {
            $r = $rows[$idx]
            $mark = if ($r.Ok -eq 'NO') { '!' } else { ' ' }
            $parts += ("{0,3}{1} {2,-30}" -f $r.Nr, $mark, $r.Name)
        } else { $parts += '' }
    }
    $lines += ($parts -join '| ')
}
$block = @()
$block += '共 **' + $rows.Count + '** 个编号（`.` 标记 `!` = DBY 4.19.157 缺失）。`svc` 立即数 + `syscall()` 常量站点联合统计；来源见 `evidence/syscall-summary.txt`。'
$block += ''
$block += '```'
$block += ('  Nr  name                          |   Nr  name                          |   Nr  name                          |   Nr  name')
$block += ($lines -join "`n")
$block += '```'
$blockText = ($block -join "`n")
$doc = Get-Content $rep -Raw
$doc = $doc -replace [regex]::Escape('<!-- SYSCALL_APPENDIX -->'), $blockText
Set-Content -Path $rep -Value $doc -NoNewline -Encoding UTF8
Write-Output "appendix filled; report size = $((Get-Item $rep).Length) bytes"
