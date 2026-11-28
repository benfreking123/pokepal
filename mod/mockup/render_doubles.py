"""Doubles mockup: the compact runner and the stacked fight-menu badges, drawn from the mod's own layout code
(layout.rb and moves.rb) over Ben's doubles screenshot.

python3 mod/mockup/render_doubles.py <overlay.json> <screenshot> <out.png>
"""
import json, os, subprocess, sys
sys.argv_saved = sys.argv
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from PIL import Image, ImageDraw, ImageFont
import importlib.util
spec = importlib.util.spec_from_file_location('render_single', os.path.join(HERE, 'render.py'))
src = open(os.path.join(HERE, 'render.py')).read().replace('\nmain()\n', '\n')
ns = {'__file__': os.path.join(HERE, 'render.py')}
exec(compile(src, 'render.py', 'exec'), ns)

OVERLAY, SHOT, OUT = sys.argv[1:4]
# 1x rectangles measured on the screenshot: two foe data boxes at the top edge, the party-ball bar, the battlers
RECTS = [(0, 9, 236, 54), (0, 59, 228, 56), (240, 6, 48, 124), (300, 30, 90, 150), (385, 45, 90, 130)]
base = Image.open(SHOT).convert('RGB')
gw = max(x for x in range(base.width) if base.getpixel((x, 150)) != (0, 0, 0)) + 1
sx = sy = gw / 512
oy = next(y for y in range(base.height) if base.getpixel((300, y)) != (255, 255, 255))
col = ns['colors']()
d = ImageDraw.Draw(base)

def patch(x0, y0, x1, y1, sample_x):
    for y in range(round(y0 * sy) + oy, round(y1 * sy) + oy):
        px = base.getpixel((round(sample_x * sx), y))
        for x in range(round(x0 * sx), round(x1 * sx)):
            base.putpixel((x, y), px)

# paint over Ben's old badges and details line so only the new ones show
for bx, by in ((4, 294 - 288), (192, 294 - 288), (4, 336 - 288), (192, 336 - 288)):
    patch(bx + 125, 288 + by - 6, bx + 190, 288 + by + 14, bx + 40)
patch(335, 288, 507, 305, 331)

lay = json.loads(subprocess.check_output(['ruby', '-W0', os.path.join(HERE, 'layout.rb'), OVERLAY, ns['widths'](), ';'.join(','.join(map(str, r)) for r in RECTS)]))
if lay:
    run = ns['render'](lay, col)
    big = run.resize((round(run.width * sx), round(run.height * sy)), Image.NEAREST)
    base.paste(big, (round(lay['x'] * sx), round(lay['y'] * sy) + oy))
    print('runner', lay['x'], lay['y'], lay['w'], lay['h'])
else:
    print('runner hidden')

SCALE = 4
mv = json.loads(subprocess.check_output(['ruby', '-W0', os.path.join(HERE, 'moves.rb'), json.dumps({
    'index': 2, 'marks': [['1/2', 'x1'], None, ['x2', 'x1'], ['1/2', '1/2']],
    'cues': [['Slo', 'WATER'], ['Gal', 'PSYCHIC']], 'text': 'Physical  BP 80  Acc 100'})]))
layer = Image.new('RGBA', (512 * SCALE, 104 * SCALE), (0, 0, 0, 0))
ld = ImageDraw.Draw(layer)
ld.fontmode = '1'
for op in mv['ops']:
    if op[0] == 'rect':
        _, x, y, w, h, c = op
        ld.rectangle([x * SCALE, y * SCALE, (x + w) * SCALE - 1, (y + h) * SCALE - 1], fill=tuple(c))
    else:
        _, x, y, w, h, t, a, size, c = op
        f = ImageFont.truetype(ns['FONT'], round(size * SCALE * 0.92))
        tw = f.getlength(t)
        tx = x * SCALE + (w * SCALE - tw) / 2 if a == 1 else x * SCALE
        bb = f.getbbox('Ag')
        ty = y * SCALE + (h * SCALE - (bb[3] - bb[1])) / 2 - bb[1]
        ld.text((round(tx), round(ty)), t, font=f, fill=tuple(c) + (255,))
layer = layer.resize((round(512 * sx), round(104 * sy)), Image.NEAREST)
base.paste(layer, (0, round(mv['y'] * sy) + oy), layer)
base.save(OUT)
