"""Draws the overlay panel exactly where and how mod/PokePalOverlay.rb lays it out, on top of a screenshot.

python3 mod/mockup/render.py <scenario dir> <screenshot> <out.png> [panels.png]

The geometry (every rectangle, row and pill) comes from the mod's own layout code (layout.rb). The only stand-in is
the font: Reborn's pixel font is not available here, so a plain font is drawn without anti-aliasing at the game's
512x384 size and scaled up with nearest-neighbour, the way the game window scales.
"""
import json, subprocess, sys, os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'
SIZE = 11
font = ImageFont.truetype(FONT, SIZE)
SHEET = os.environ.get('TYPE_SHEET')
# PBTypes id order on Ben's install (the mod itself reads the ids from PBTypes; this is only for the mockup)
ORDER = 'NORMAL FIGHTING FLYING POISON GROUND ROCK BUG GHOST STEEL QMARKS FIRE WATER GRASS ELECTRIC PSYCHIC ICE DRAGON DARK FAIRY SHADOW'.split()

def widths():
    w = {chr(c): font.getlength(chr(c)) for c in range(32, 127)}
    w = {k: round(v) for k, v in w.items()}
    path = '/tmp/pokepal-widths.json'
    json.dump({'w': w, 'default': 6}, open(path, 'w'))
    return path

def layout(overlay_path, free):
    out = subprocess.check_output(['ruby', '-W0', os.path.join(HERE, 'layout.rb'), overlay_path, widths(), str(free)])
    return json.loads(out)

def colors():
    src = open(os.path.join(HERE, '..', 'PokePalOverlay.rb')).read()
    import re
    block = src[src.index('COLORS = {'):src.index('}.freeze', src.index('COLORS = {'))]
    return {m.group(1): tuple(int(x) for x in m.group(2).split(',')) for m in re.finditer(r'(\w+): \[(\d+), (\d+), (\d+)\]', block.replace('[', '[').replace(']', ']')) for _ in [0]} if False else {m.group(1): (int(m.group(2)), int(m.group(3)), int(m.group(4))) for m in re.finditer(r'(\w+): \[(\d+), (\d+), (\d+)\]', block)}

def draw_text(img, d, x, y, w, h, text, align, rgb, shadow):
    tw = font.getlength(text)
    if tw > w:
        tw = w  # the game squeezes over-wide text
    tx = x + (0 if align == 0 else (w - tw) / 2 if align == 1 else w - tw)
    bbox = font.getbbox('Ag')
    ty = y + (h - (bbox[3] - bbox[1])) / 2 - bbox[1]
    for dx, dy, col in ((1, 1, shadow), (0, 0, rgb)):
        d.text((round(tx + dx), round(ty + dy)), text, font=font, fill=col)

def render(lay, col):
    img = Image.new('RGB', (lay['w'], lay['h']), (0, 0, 0))
    d = ImageDraw.Draw(img)
    d.fontmode = '1'
    for op in lay['ops']:
        if op[0] == 'rect':
            _, x, y, w, h, rgb = op
            if w > 0 and h > 0:
                d.rectangle([x, y, x + w - 1, y + h - 1], fill=tuple(rgb))
        elif op[0] == 'icon':
            i = ORDER.index(op[3])
            cell = Image.open(SHEET).convert('RGBA').crop((0, i * 12, 32, i * 12 + 12))
            img.paste(cell, (op[1], op[2]), cell)
        else:
            _, x, y, w, h, text, align, color = op
            draw_text(img, d, x, y, w, h, text, align, col[color], col['shadow'])
    return img

def clear_old_panel(base, sx, sy):
    """Paint over the old right-hand panel (from the screenshot) with the sky next to it, so only the runner shows."""
    x0, x1, y0, y1 = round(261 * sx), round(510 * sx), 0, round(99 * sy)
    for y in range(y0, y1):
        px = base.getpixel((round(511 * sx), y))
        for x in range(x0, x1):
            base.putpixel((x, y), px)

def main():
    scen, shot, out = sys.argv[1], sys.argv[2], sys.argv[3]
    free = int(os.environ.get('FREE', '31'))
    col = colors()
    base = Image.open(shot).convert('RGB')
    # screenshots can carry black margins around the game area: the scale comes from the game area itself
    gw = max(x for x in range(base.width) if base.getpixel((x, 60)) != (0, 0, 0)) + 1
    sx = sy = gw / 512
    clear_old_panel(base, sx, sy)
    lay = layout(os.path.join(scen, os.environ.get('SCENARIO', 'meowstic-prompt.json')), free)
    if lay is None:
        print('hidden: nothing fits'); return
    run = render(lay, col)
    big = run.resize((round(run.width * sx), round(run.height * sy)), Image.NEAREST)
    base.paste(big, (round(lay['x'] * sx), round(lay['y'] * sy)))
    base.save(out)
    print('runner at', lay['x'], lay['y'], 'size', lay['w'], lay['h'], 'free', free)
    if len(sys.argv) > 4:
        rows = []
        for name, f in (('meowstic-prompt', 31), ('bewear-prompt', 31), ('bewear-two-lines', 36), ('doubles', 31), ('doubles', 36)):
            l = layout(os.path.join(scen, name + '.json'), f)
            if l:
                rows.append(render(l, col))
        ph = sum(r.height for r in rows) + 8 * (len(rows) + 1)
        canvas = Image.new('RGB', (512, ph), (88, 168, 64))
        y = 8
        for r in rows:
            canvas.paste(r, (2, y))
            y += r.height + 8
        canvas.resize((canvas.width * 2, canvas.height * 2), Image.NEAREST).save(sys.argv[4])

main()
