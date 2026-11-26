# Place a stop instruction before the remount decision on a separate donor copy.
$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot 'userspace-audit\elf\system\bin\init'
$dst = Join-Path $PSScriptRoot 'wki_init_entry_copy'
$expected = 'A2D9C09EB841675C39086D7FB6F8769CC9BE13099C50C4ED6E05EB1F59C03372'
if ((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash -cne $expected) {
    throw 'Unexpected WKI init SHA-256.'
}
$bytes = [IO.File]::ReadAllBytes($src)
$offset = 0x63d34
if ([BitConverter]::ToUInt32($bytes, $offset) -ne 0x37000260) {
    throw 'Unexpected instruction before SystemInit.'
}
[Array]::Copy([byte[]](0, 0, 0x20, 0xd4), 0, $bytes, $offset, 4)
[IO.File]::WriteAllBytes($dst, $bytes)