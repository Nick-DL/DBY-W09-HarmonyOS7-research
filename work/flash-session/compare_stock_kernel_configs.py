"""Compare embedded Kconfig data in the retained DBY boot and recovery images."""
import gzip
import hashlib
from pathlib import Path
import struct
import zlib


def read_config(path):
    image = path.read_bytes()
    if image[:8] != b"ANDROID!":
        raise ValueError(f"{path}: unexpected boot image magic")
    size = struct.unpack_from("<I", image, 8)[0]
    page = struct.unpack_from("<I", image, 36)[0]
    if not 0 < page < page + size <= len(image):
        raise ValueError(f"{path}: invalid kernel segment bounds")
    kernel = image[page:page + size]
    decoder = zlib.decompressobj(31)
    payload = decoder.decompress(kernel)
    if not decoder.eof:
        raise ValueError(f"{path}: incomplete kernel gzip member")
    begin = payload.find(b"IKCFG_ST")
    end = payload.find(b"IKCFG_ED", begin + 8)
    if begin < 0 or end < 0:
        raise ValueError(f"{path}: missing embedded Kconfig")
    config = gzip.decompress(payload[begin + 8:end])
    print(f"{path.name} kernel_sha256={hashlib.sha256(kernel).hexdigest()}")
    print(f"{path.name} config_sha256={hashlib.sha256(config).hexdigest()}")
    return set(config.decode("utf-8").splitlines())


def main():
    project = Path(__file__).resolve().parents[2]
    boot = read_config(project / "outputs/baseline-20261107/boot.img")
    recovery = read_config(project / "outputs/flash-readiness/backup/recovery.live.img")
    for label, lines in (("common IPC options", boot & recovery),
                         ("boot only", boot - recovery),
                         ("recovery only", recovery - boot)):
        print(f"[{label}]")
        for line in sorted(lines):
            if label != "common IPC options" or any(term in line for term in (
                "ACCESS_TOKEN", "ANDROID_BINDER", "HDF",
            )):
                print(line)


if __name__ == "__main__":
    main()
