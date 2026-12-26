import json
import os
import sys

import numpy as np
from PIL import Image

SCALE = 0.75
GRID = 4
CANVAS = (1024, 1126)
MOODS = ('calm', 'smile', 'proud', 'worried')
COLOUR_QUALITY = 88
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../App/Ledger/Resources/Content/art/character')

source = sys.argv[1]
layers_dir = os.path.join(source, 'layers')
drawn = json.load(open(os.path.join(layers_dir, 'layers.json')))
wanted = json.load(open(os.path.join(source, 'SET.json')))


def exists(name):
    return os.path.exists(os.path.join(layers_dir, name + '.png'))


def is_data(name):
    head = name.split('.')[0]
    if head == 'hair':
        return not name.endswith('.shade')
    if head == 'beard':
        return not name.endswith('.shade')
    return name.endswith(('.bodymask', '.inner', '.brows', '.lens'))


def pack(name):
    image = Image.open(os.path.join(layers_dir, name + '.png')).convert('RGBA')
    pixels = np.asarray(image)
    if name.endswith('.arm') and name.startswith('glasses.'):
        image.save(os.path.join(OUT, name + '.webp'), 'WEBP', lossless=True, exact=True)
        return [0, 0, image.width, image.height]
    seen = pixels[..., :3].max(-1) > 0 if name.endswith('.lens') else pixels[..., 3] > 0
    rows, cols = np.where(seen.any(1))[0], np.where(seen.any(0))[0]
    if len(rows) == 0:
        return None
    x0, y0 = max(int(cols[0]) - 2, 0) // GRID * GRID, max(int(rows[0]) - 2, 0) // GRID * GRID
    x1 = min(-(-(int(cols[-1]) + 3) // GRID) * GRID, CANVAS[0])
    y1 = min(-(-(int(rows[-1]) + 3) // GRID) * GRID, CANVAS[1])
    pad_w, pad_h = -(-(x1 - x0) // GRID) * GRID, -(-(y1 - y0) // GRID) * GRID
    crop = np.zeros((pad_h, pad_w, 4), np.float32)
    crop[:y1 - y0, :x1 - x0] = pixels[y0:y1, x0:x1].astype(np.float32) / 255.0
    size = (int(pad_w * SCALE), int(pad_h * SCALE))

    def shrink(plane):
        return np.asarray(Image.fromarray(plane.astype(np.float32), 'F').resize(size, Image.BOX))

    if is_data(name):
        weight = crop[..., 3] if not name.endswith('.lens') else np.ones_like(crop[..., 3])
    else:
        weight = crop[..., 3]
    alpha = shrink(crop[..., 3])
    norm = shrink(weight)
    rgb = np.dstack([shrink(crop[..., i] * weight) / np.maximum(norm, 1e-6) for i in range(3)])
    out = (np.clip(np.dstack([rgb, alpha]), 0, 1) * 255 + 0.5).astype(np.uint8)
    path = os.path.join(OUT, name + '.webp')
    if is_data(name):
        Image.fromarray(out, 'RGBA').save(path, 'WEBP', lossless=True, exact=True, method=6)
    else:
        Image.fromarray(out, 'RGBA').save(path, 'WEBP', quality=COLOUR_QUALITY, alpha_quality=100, method=6)
    return [x0, y0, size[0], size[1]]


def resolved(layer):
    return layer if exists(layer) or layer[-2:] not in ('.f', '.m') else layer[:-2]


def cuts(outfit):
    return {cut: resolved(layer) for cut, layer in outfit['layers'].items()}


def needed():
    names = []
    for person in wanted['people']:
        for mood in MOODS:
            base = '%s.%s' % (person['key'], mood)
            names += [base, base + '.brows']
    for hair in wanted['hair']:
        if hair.get('layer'):
            names += [hair['layer'] + part for part in ('', '.back', '.shade')]
    for mood in ('', '.smile', '.proud'):
        names += ['beard.trimmed' + mood, 'beard.trimmed' + mood + '.shade']
    for item in wanted['head_items']:
        layer = item['layer']
        if item['rule'] == 'glasses':
            names += [layer, layer + '.lens', layer + '.arm']
        elif item['rule'] == 'mask':
            names += [layer, layer + '.over']
        elif item['rule'] in ('scarf', 'neck'):
            names += [layer]
        else:
            names += [layer, layer + '.back']
    for outfit in wanted['outfits']:
        for layer in cuts(outfit).values():
            names += [layer + part for part in ('', '.back', '.bodymask', '.inner')]
    return sorted(set(names))


def anchors(name):
    entry = drawn.get(name, {})
    out = {}
    for key in ('build', 'collar_lift', 'cut', 'anchors', 'arm', 'rule', 'brim_line', 'neckwear'):
        if key in entry:
            out[key] = entry[key]
    return out


def carried():
    over = wanted['carry_over']
    faces = dict(over['faces']['map'])
    for retired, first in over['faces']['retired_ids_first_become'].items():
        faces.setdefault(retired, faces[first])
    return {'faces': faces, 'stand_in': over['outfits']['stand_in']}


def main():
    os.makedirs(OUT, exist_ok=True)
    for old in os.listdir(OUT):
        os.remove(os.path.join(OUT, old))
    boxes, entries, missing = {}, {}, []
    for name in needed():
        if not exists(name):
            missing.append(name)
            continue
        box = pack(name)
        if box:
            boxes[name] = box
        info = anchors(name)
        if info:
            entries[name] = info
    manifest = {'canvas': list(CANVAS), 'scale': SCALE, 'layers': boxes, 'entries': entries,
                'outfits': {o['key']: cuts(o) for o in wanted['outfits']},
                'hair': {h['key']: h.get('layer') for h in wanted['hair']},
                'head': {h['key']: {'layer': h['layer'], 'rule': h['rule'], 'rarity': h['rarity'], 'source': h['source']} for h in wanted['head_items']}}
    manifest.update(carried())
    json.dump(manifest, open(os.path.join(OUT, 'characters.json'), 'w'), separators=(',', ':'), sort_keys=True)
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    print('layers %d, total %.1f MB' % (len(boxes), total / 1e6))
    print('not drawn:', ' '.join(n for n in missing if not n.endswith(('.back', '.shade', '.over', '.inner', '.brows'))))


if __name__ == '__main__':
    main()
