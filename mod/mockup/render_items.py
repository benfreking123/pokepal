"""Hidden-item marks mockup over a synthesized Reborn-style overworld (512x384, 32 px tiles, shown at 2x).

python3 mod/mockup/render_items.py out.png

The X bitmap comes from the mod itself (items.rb records its fill_rect calls). The map is drawn here: there is no
real overworld screenshot to draw on, so tiles, trees and the player are stand-ins.
"""
import json, os, random, subprocess, sys
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
random.seed(7)
T = 32
img = Image.new('RGB', (512, 384))
d = ImageDraw.Draw(img)
for ty in range(12):
    for tx in range(16):
        x, y = tx * T, ty * T
        path = tx in (7, 8) or ty == 8
        base = (196, 170, 120) if path else (104, 176, 72)
        d.rectangle([x, y, x + T - 1, y + T - 1], fill=base)
        for _ in range(6):
            px, py = x + random.randrange(T), y + random.randrange(T)
            c = (176, 150, 104) if path else (88, 156, 60)
            d.rectangle([px, py, px + 1, py + 2], fill=c)
# tall grass patch
for tx in range(10, 15):
    for ty in range(2, 5):
        x, y = tx * T, ty * T
        for k in range(4):
            gx = x + 4 + k * 7
            d.polygon([(gx, y + 28), (gx + 3, y + 10), (gx + 6, y + 28)], fill=(56, 128, 48), outline=(32, 88, 32))
# trees along the top and left
for tx in list(range(0, 6)) + [15]:
    for ty in (0,) if tx != 15 else range(0, 12, 2):
        x, y = tx * T, ty * T
        d.rectangle([x + 13, y + 40, x + 19, y + 56], fill=(110, 72, 40))
        d.ellipse([x - 2, y - 4, x + 34, y + 44], fill=(40, 112, 56), outline=(24, 72, 40))
for ty in range(2, 7):
    x, y = 0, ty * T
    d.ellipse([x - 2, y - 4, x + 34, y + 44], fill=(40, 112, 56), outline=(24, 72, 40))
# a house
d.rectangle([64, 224, 191, 319], fill=(232, 224, 208), outline=(80, 64, 56))
d.polygon([(52, 228), (128, 176), (204, 228)], fill=(184, 72, 64), outline=(96, 40, 36))
d.rectangle([112, 272, 143, 319], fill=(120, 80, 48))
# a rock and a sign
d.ellipse([360, 290, 392, 318], fill=(150, 150, 160), outline=(80, 80, 90))
d.rectangle([296, 196, 318, 214], fill=(150, 104, 56), outline=(80, 52, 28))
# the player standing on the path
px, py = 7 * T, 6 * T
d.ellipse([px + 8, py + 26, px + 24, py + 32], fill=(60, 90, 50))
d.rectangle([px + 9, py + 10, px + 22, py + 26], fill=(220, 60, 60), outline=(60, 20, 20))
d.ellipse([px + 8, py - 2, px + 23, py + 13], fill=(250, 220, 180), outline=(80, 50, 30))
d.rectangle([px + 7, py - 4, px + 24, py + 2], fill=(40, 40, 60))

ops = json.loads(subprocess.check_output(['ruby', '-W0', os.path.join(HERE, 'items.rb')]))
mark = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
md = ImageDraw.Draw(mark)
for x, y, w, h, c in ops:
    md.rectangle([x, y, x + w - 1, y + h - 1], fill=tuple(c + [255] * (4 - len(c))))
# hidden items: in the grass, by the sign, behind the rock, on the path, by the house
for tx, ty in ((11, 3), (10, 6), (12, 9), (3, 10), (13, 6)):
    img.paste(mark, (tx * T, ty * T), mark)
img.resize((1024, 768), Image.NEAREST).save(sys.argv[1])
