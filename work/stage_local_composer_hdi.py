import hashlib
import pathlib
import sys

root = pathlib.Path(__file__).resolve().parents[1]
name = 'libdisplay_composer_hdi_impl_1.5.z.so'
source = root / 'work/userspace-audit/elf/system/lib64' / name
binary = bytearray(source.read_bytes())
expected = 'c745a264c86731d448fe2ec982b2e4f0babc7eaa3642715838e2330df5a106fe'
if hashlib.sha256(binary).hexdigest() != expected:
    raise SystemExit('Unexpected WKI HDI build')

# GetInterface's Get(bool) call at VA 0x2327c unconditionally receives false.
# PT_LOAD maps this executable segment at VA = file offset + 0x1000.
offset = 0x22278
if binary[offset:offset + 4] != bytes.fromhex('e0031f2a'):
    raise SystemExit('Unexpected Get argument instruction')
binary[offset:offset + 4] = bytes.fromhex('20008052')  # mov w0, #1
if '--trace-smq' in sys.argv:
    offset = 0x22960  # Return from virtual service InitSMQInfo call.
    if binary[offset:offset + 4] != bytes.fromhex('e00d0035'):
        raise SystemExit('Unexpected SMQ result check')
    binary[offset:offset + 4] = bytes.fromhex('000020d4')  # brk #0
    name = 'diagnostic-' + name
elif '--trace-queue-init' in sys.argv:
    offset = 0x225f4
    if binary[offset:offset + 4] != bytes.fromhex('60040035'):
        raise SystemExit('Unexpected queue initialization result check')
    binary[offset:offset + 4] = bytes.fromhex('000020d4')
    name = 'queue-diagnostic-' + name
elif '--local-no-death-recipient' in sys.argv:
    # This copy constructs its composer in-process. It has no remote death notification.
    offset = 0x23ef8
    if binary[offset:offset + 8] != bytes.fromhex('cf0000f0ef2542f9'):
        raise SystemExit('Unexpected AddDeathRecipient entry')
    binary[offset:offset + 8] = bytes.fromhex('e0031f2ac0035fd6')  # return false
    name = 'local-' + name
stage = root / 'work/composer-probe-root/lib64'
stage.mkdir(parents=True, exist_ok=True)
(stage / name).write_bytes(binary)
print(hashlib.sha256(binary).hexdigest(), name)
