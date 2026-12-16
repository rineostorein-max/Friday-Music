#!/usr/bin/env python3
"""Assemble Friday Music Dart AOT outputs into its verified shell without changing its native runtime."""
import hashlib
import struct
import sys
import zipfile
from pathlib import Path
base, artifacts, dest = map(Path, sys.argv[1:])
abis = ('armeabi-v7a', 'arm64-v8a', 'x86_64')
base_hash = 'e8a1dde1847fc98f640e04f70cd9fa1989103b91ecfa7ca47006239f1daccc4d'
assert hashlib.sha256(base.read_bytes()).hexdigest() == base_hash, 'Wrong base APK'
def patch_manifest(data):
    data = bytearray(data)
    v1 = '12.6.0'.encode('utf-16-le')
    v2 = '14.0.9'.encode('utf-16-le')
    assert data.count(v1) == 1
    data = data.replace(v1,v2)
    header = struct.unpack_from('<H', data, 2)[0]
    ids = None
    flag = False
    off = header
    while off + 8 <= len(data):
        kind, chunk_header, size = struct.unpack_from('<HHI',data,off)
        assert size >= 8
        if kind == 0x0180:  # resource IDs corresponding to XML string indices
            ids = list(struct.unpack_from('<'+'I'*((size-chunk_header)//4),data,off+chunk_header))
        if kind == 0x0102:  # root element
            assert ids is not None
            attr_start, attr_size, attr_count = struct.unpack_from('<HHH',data,off+24)
            for i in range(attr_count):
                attr_off = off + 16 + attr_start + i * attr_size
                name_index = struct.unpack_from('<I',data,attr_off+4)[0]
                if name_index >= len(ids) or ids[name_index] != 0x0101021b:
                    continue
                assert data[attr_off+15] == 0x10
                assert struct.unpack_from('<I',data,attr_off+16)[0] == 199
                struct.pack_into('<I',data,attr_off+16,219)
                flag = True
                break
            break
        off += size
    assert flag, 'versionCode not patched'
    # The base manifest uses an unstyled UTF-16 string pool. Replace its
    # application label in-place by growing this chunk and shifting offsets.
    pool = header
    kind, ph, size, count, styles, flags, start, style_start = struct.unpack_from(
        '<HHIIIIII', data, pool)
    assert (kind, ph, styles, flags, style_start) == (1, 28, 0, 0, 0)
    offsets = [struct.unpack_from('<I', data, pool+ph+i*4)[0] for i in range(count)]
    old = struct.pack('<H', 6) + 'Lokify'.encode('utf-16-le') + b'\0\0'
    label = 'Friday Music'
    new = struct.pack('<H', len(label)) + label.encode('utf-16-le') + b'\0\0'
    indices = [i for i,o in enumerate(offsets)
               if data[pool+start+o:pool+start+o+len(old)] == old]
    assert len(indices) == 1
    old_offset = offsets[indices[0]]
    location = pool+start+old_offset
    growth = len(new)-len(old)
    assert growth % 4 == 0
    data[location:location+len(old)] = new
    for i,o in enumerate(offsets):
        if o > old_offset:
            struct.pack_into('<I', data, pool+ph+i*4, o+growth)
    struct.pack_into('<I',data,pool+4,size+growth)
    struct.pack_into('<I',data,4,len(data))
    return data

def patch_splash_theme(original):
    """Only the Android 12+ launch theme's light/dark background values."""
    data = bytearray(original)
    for color in (0xfff9fafd, 0xff151515):
        # A ResTable_map entry has the framework attribute id, a Res_value
        # of size 8 and a color data type (RGB8 or ARGB8), then the color.
        for dtype in (0x1c, 0x1d):
            old = struct.pack('<IHBBI', 0x0101062c, 8, 0, dtype, color)
            if data.count(old) == 1:
                data = data.replace(old, struct.pack('<IHBBI', 0x0101062c, 8, 0, dtype, 0xff000000))
                break
        else:
            raise AssertionError(f'Splash theme color {color:08x} not found uniquely')
    old = struct.pack('<HBBI', 8, 0, 0x1d, 0xff080b30)
    assert data.count(old) == 1, 'launcher background not found uniquely'
    return data.replace(old, struct.pack('<HBBI', 8, 0, 0x1d, 0xff000000))

resroot = Path(__file__).resolve().parent.parent / 'android/app/src/main/res'
icons = {
    'res/rW.png': resroot/'drawable/background.png',
    'res/y_.png': resroot/'drawable-night/background.png',
}
for density, legacy, adaptive, mono in zip(
    ('mdpi','hdpi','xhdpi','xxhdpi','xxxhdpi'),
    ('9w','yn','FS','RJ','o-'),
    ('1M','VU','tc','S2','8O'),
    ('bB','yi','tP','BM','CH'),
):
    icons['res/'+legacy+'.png'] = resroot/f'mipmap-{density}/ic_launcher.png'
    icons['res/'+adaptive+'.png'] = resroot/f'mipmap-{density}/ic_launcher_adaptive_fore.png'
    icons['res/'+mono+'.png'] = resroot/f'drawable-{density}/ic_launcher_foreground.png'

lib_map={}
for abi in abis:
    path=artifacts/abi/'app.so'
    blob=path.read_bytes()
    assert blob[:4] == b'\x7fELF' and len(blob)>2_000_000, path
    lib_map[f'lib/{abi}/libapp.so']=blob
assets=artifacts/'flutter_assets'
assert (assets/'FontManifest.json').is_file()
new_assets={ 'assets/flutter_assets/'+f.relative_to(assets).as_posix():f.read_bytes()
            for f in assets.rglob('*') if f.is_file()
            and f.name not in ('NOTICES.Z','NativeAssetsManifest.json') }
# Keep precisely the old native asset manifest (system libz and identical native
# plugins), fonts and shaders rebuilt by the same Flutter tool. Keep the same
# application ID and native code; replace the visible launcher and splash artwork.
with zipfile.ZipFile(base) as src, zipfile.ZipFile(dest,'w',compresslevel=6) as out:
    assert 'classes2.dex' not in src.namelist()
    for ent in src.infolist():
        name=ent.filename
        if name.startswith('META-INF/') and name.upper().endswith(('.SF','.RSA','.DSA','.EC','MANIFEST.MF')):
            continue
        if name in lib_map:
            data=lib_map.pop(name)
        elif name in new_assets:
            data=new_assets.pop(name)
        elif name == 'resources.arsc':
            data = patch_splash_theme(src.read(name))
        elif name in icons:
            data = icons[name].read_bytes()
        elif name=='AndroidManifest.xml':
            data=patch_manifest(src.read(name))
        else:
            data=src.read(name)
        out.writestr(name, data, compress_type=ent.compress_type)
    assert not lib_map, lib_map.keys()
    for name, data in new_assets.items():
        out.writestr(name, data, compress_type=zipfile.ZIP_DEFLATED)
with zipfile.ZipFile(dest) as z:
    assert z.testzip() is None
print(dest, dest.stat().st_size)
