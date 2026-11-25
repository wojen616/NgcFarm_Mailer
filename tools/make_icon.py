"""Make the Mailer textures from the NgcFarm logo: python tools/make_icon.py <NgcFarm>/curseforge/logo.png
Media/mailer.tga (64 px: tab and module icon) and Media/mailer_logo.tga (128 px: frame header) =
the original logo with a small white envelope in the bottom-right corner."""
import sys
from PIL import Image, ImageDraw
src = Image.open(sys.argv[1]).convert('RGBA')
S = 512
base = src.resize((S, S), Image.LANCZOS)
d = ImageDraw.Draw(base)
# white envelope, bottom-right corner, with a dark outline so it reads on the gold ring
w, h = 180, 124
x1, y1 = S - w - 8, S - h - 8
x2, y2 = S - 8, S - 8
o = 12
d.rounded_rectangle((x1 - o, y1 - o, x2 + o, y2 + o), radius=30, fill=(20, 20, 20, 255))
d.rounded_rectangle((x1, y1, x2, y2), radius=18, fill=(250, 250, 250, 255))
lw = 12
cx, cy = (x1 + x2) // 2, y1 + int(h * 0.58)
d.line([(x1 + 10, y1 + 10), (cx, cy), (x2 - 10, y1 + 10)], fill=(20, 20, 20, 255), width=lw, joint='curve')
import pathlib
ROOT = pathlib.Path(__file__).resolve().parent.parent
for size, out in ((64, 'mailer.tga'), (128, 'mailer_logo.tga')):
    base.resize((size, size), Image.LANCZOS).save(ROOT / 'Media' / out)
