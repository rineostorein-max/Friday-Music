#!/usr/bin/env python3
"""Resize the owner's supplied square logo; do not redraw it."""
from pathlib import Path
from PIL import Image, ImageChops
import sys

root = Path(__file__).resolve().parent.parent
res = root/'android/app/src/main/res'
img = Image.open(sys.argv[1]).convert('RGB')
assert img.width == img.height and img.width >= 432
black = Image.new('RGB', img.size)
# Ignore faint compression artifacts when finding the artwork bounds.
mask = ImageChops.difference(img, black).convert('L').point(lambda x: 255 if x > 14 else 0)
mark = img.crop(mask.getbbox())
def fitted(mark, edge):
    shape = (round(mark.width*edge/max(mark.size)), round(mark.height*edge/max(mark.size)))
    return mark.resize(shape, Image.Resampling.LANCZOS)
def canvas(size, fill, mode='RGB'):
    art = fitted(mark, round(size*fill))
    c = Image.new(mode, (size,size))
    pos = ((size-art.width)//2, (size-art.height)//2)
    c.paste(art, pos)
    return c
for d, unit in zip(('mdpi','hdpi','xhdpi','xxhdpi','xxxhdpi'),(1,1.5,2,3,4)):
    folder = res/f'mipmap-{d}'
    legacy = int(48*unit)
    adaptive = int(108*unit)
    canvas(legacy,.82).save(folder/'ic_launcher.png',optimize=True)
    # 52% fits safely inside Android's adaptive icon and splash masks.
    canvas(adaptive,.52,'RGBA').save(folder/'ic_launcher_adaptive_fore.png',optimize=True)
    # Android 13 monochrome themed icon uses the recognizable music-note mark.
    a = canvas(int(24*unit),.80).convert('L').point(lambda x: 255 if x > 175 else 0)
    m = Image.new('RGBA',a.size,'white')
    m.putalpha(a)
    m.save(res/f'drawable-{d}'/'ic_launcher_foreground.png',optimize=True)
for d in ('drawable','drawable-v21','drawable-night','drawable-night-v21'):
    Image.new('RGB',(1,1),'black').save(res/d/'background.png')
for f in ('assets/icons/musify_icon.png','assets/icons/ic_launcher.png'):
    canvas(432,.82).save(root/f,optimize=True)
img.save(root/'assets/icons/friday_music_brand.png',optimize=True)
old = root/'assets/icons/lokify_brand.png'
if old.exists():
    old.unlink()
