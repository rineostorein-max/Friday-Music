#!/usr/bin/env python3
"""Package new Flutter AOT and assets over the verified Android shell."""

import hashlib
import os
import struct
import sys
import zipfile
from pathlib import Path

ABIS = ("arm64-v8a", "armeabi-v7a", "x86_64")
BASE_SHA256 = "8c06055c3b617f4edcb86d2dcec0af45eb77d38d9f0142765c1b302afb6865a7"
OLD_PACKAGE = "com.lokify.music.preview".encode("utf-16-le")
VARIANT = os.environ.get("FRIDAY_1413_PACKAGE", "com.lokify.music.preview")
assert VARIANT in ("com.lokify.music.preview", "com.lokify.music.sandbox")
NEW_PACKAGE = VARIANT.encode("utf-16-le")


def update_manifest(content: bytes) -> bytes:
    assert content.count(OLD_PACKAGE) == 4
    one = "14.1.1".encode("utf-16-le")
    two = "14.1.3".encode("utf-16-le")
    assert len(OLD_PACKAGE) == len(NEW_PACKAGE) and len(one) == len(two)
    assert content.count(one) == 1
    data = bytearray(content.replace(OLD_PACKAGE, NEW_PACKAGE).replace(one, two))
    offset = struct.unpack_from("<H", data, 2)[0]
    resource_ids = []
    while offset < len(data):
        kind, header_size, size = struct.unpack_from("<HHI", data, offset)
        assert size >= 8 and offset + size <= len(data)
        if kind == 0x0180:  # Binary XML resource map.
            resource_ids = [
                r[0]
                for r in struct.iter_unpack("<I", data[offset + header_size : offset + size])
            ]
        if kind == 0x0102:  # Root manifest start element.
            start, stride, count = struct.unpack_from("<HHH", data, offset + 24)
            assert stride >= 20
            for i in range(count):
                attr = offset + 16 + start + i * stride
                name = struct.unpack_from("<I", data, attr + 4)[0]
                if name >= len(resource_ids) or resource_ids[name] != 0x0101021B:
                    continue
                assert data[attr + 15] == 0x10
                assert struct.unpack_from("<I", data, attr + 16)[0] == 221
                struct.pack_into("<I", data, attr + 16, 223)
                return bytes(data)
            break
        raise_if_non_root = offset + size > len(data)
        assert not raise_if_non_root
        offset += size
    raise ValueError("No verifiable Android versionCode")


def main() -> None:
    base, assets, libs, out = map(Path, sys.argv[1:])
    assert hashlib.sha256(base.read_bytes()).hexdigest() == BASE_SHA256
    app_libraries = {}
    for abi in ABIS:
        contents = (libs / abi / "app.so").read_bytes()
        assert contents.startswith(b"\x7fELF") and len(contents) > 2_000_000
        app_libraries[f"lib/{abi}/libapp.so"] = contents

    fresh = {
        "assets/flutter_assets/" + p.relative_to(assets).as_posix(): p.read_bytes()
        for p in assets.rglob("*")
        if p.is_file() and p.name != "NativeAssetsManifest.json"
    }
    assert "assets/flutter_assets/assets/icons/friday_music_brand.png" in fresh
    assert "assets/flutter_assets/FontManifest.json" in fresh
    assert "assets/flutter_assets/AssetManifest.bin" in fresh

    with zipfile.ZipFile(base) as old, zipfile.ZipFile(out, "w", compresslevel=6) as result:
        for entry in old.infolist():
            name = entry.filename
            if name.upper().startswith("META-INF/") and name.upper().endswith(
                (".SF", ".RSA", ".DSA", ".EC", "MANIFEST.MF")
            ):
                continue
            if name == "AndroidManifest.xml":
                value = update_manifest(old.read(name))
            elif name == "resources.arsc":
                value = old.read(name)
                assert value.count(OLD_PACKAGE) == 1
                value = value.replace(OLD_PACKAGE, NEW_PACKAGE)
            elif name in app_libraries:
                value = app_libraries.pop(name)
            elif name in fresh:
                value = fresh.pop(name)
            elif name.startswith("assets/flutter_assets/") and name not in (
                "assets/flutter_assets/NativeAssetsManifest.json",
                "assets/flutter_assets/NOTICES.Z",
            ):
                continue
            else:
                value = old.read(name)
                if name.startswith("classes") and name.endswith(".dex"):
                    assert b"com.lokify.music.preview" not in value
            result.writestr(name, value, compress_type=entry.compress_type)
        assert not app_libraries
        for name, value in fresh.items():
            result.writestr(name, value, compress_type=zipfile.ZIP_DEFLATED)

    with zipfile.ZipFile(out) as result:
        assert result.testzip() is None


if __name__ == "__main__":
    main()
