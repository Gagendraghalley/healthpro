"""Builds assets/welcome/bhutan_map.json, the Welcome page's map of Bhutan.

The 20 dzongkhags from Natural Earth's admin-1 states and provinces (1:10m,
public domain, no credit required: https://www.naturalearthdata.com/about/terms-of-use/),
projected plate carrée with longitude scaled by cos(mid-latitude), about 1000
units across the country plus padding, simplified (Douglas-Peucker) and
written as relative SVG path commands with one decimal. The town streets the
map flies into are tool/town_roads.py's town_<key>.bin (OpenStreetMap, ODbL),
so the map shows "© OpenStreetMap" while they show (_Credit in
lib/src/welcome/welcome_map.dart).

    python3 tool/bhutan_map.py            # downloads Natural Earth once into tool/.cache/
    python3 tool/bhutan_map.py file.geojson

JSON layout: lng0, lat0 (the top left corner), k (units a degree of
latitude), cos (the longitude scale), w, h (the whole map, in units), and
regions: { dzongkhag: { d: path, at: [x, y] label point } }. A point is
x = (lng - lng0) * k * cos, y = (lat0 - lat) * k.
"""

import json
import math
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / 'assets' / 'welcome' / 'bhutan_map.json'
CACHE = HERE / '.cache'
SOURCE = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_admin_1_states_provinces.geojson'

# Natural Earth's spellings to the app's (dzongkhags in health_pro_core).
NAMES = {
    'Ha': 'Haa',
    'Monggar': 'Mongar',
    'Trashi Yangste': 'Trashiyangtse',
    'Trashi Yangtse': 'Trashiyangtse',
    'Tashi Yangtse': 'Trashiyangtse',
    'Chukha': 'Chhukha',
    'Wangdi Phodrang': 'Wangdue Phodrang',
    'Pemagatsel': 'Pemagatshel',
    'Lhuntse': 'Lhuentse',
    'Lhuntshi': 'Lhuentse',
    'Tashigang': 'Trashigang',
    'Samchi': 'Samtse',
    'Chirang': 'Tsirang',
    'Daga': 'Dagana',
    'Geylegphug': 'Sarpang',
    'Shemgang': 'Zhemgang',
    'Tongsa': 'Trongsa',
    'Thimphu': 'Thimphu',
}
APP = [
    'Bumthang', 'Chhukha', 'Dagana', 'Gasa', 'Haa', 'Lhuentse', 'Mongar', 'Paro', 'Pemagatshel', 'Punakha',
    'Samdrup Jongkhar', 'Samtse', 'Sarpang', 'Thimphu', 'Trashigang', 'Trashiyangtse', 'Trongsa', 'Tsirang',
    'Wangdue Phodrang', 'Zhemgang',
]

WIDTH = 1000.0  # units across the country
PAD = 24.0  # units round it
TOLERANCE = 0.55  # Douglas-Peucker, in units (about 190 m)

# Label points moved (in units) where names would run into each other.
NUDGE = {
    'Thimphu': (6, 6),
    'Paro': (-4, 4),
    'Haa': (-2, 8),
    'Punakha': (4, -2),
    'Wangdue Phodrang': (14, 36),
    'Chhukha': (0, 4),
    'Pemagatshel': (-8, -12),
    'Samdrup Jongkhar': (16, 8),
    'Trashiyangtse': (-6, 0),
}


def load(path):
    if path:
        return json.loads(Path(path).read_text())
    CACHE.mkdir(exist_ok=True)
    cached = CACHE / 'ne_10m_admin_1_states_provinces.geojson'
    if not cached.exists():
        print('downloading', SOURCE)
        request = urllib.request.Request(SOURCE, headers={'User-Agent': 'health-pro-map-builder'})
        with urllib.request.urlopen(request, timeout=600) as answer:
            cached.write_bytes(answer.read())
    return json.loads(cached.read_text())


def rings(geometry):
    if geometry['type'] == 'Polygon':
        return [geometry['coordinates']]
    return list(geometry['coordinates'])


def simplify(points, tolerance):
    """Douglas-Peucker. A closed ring (first point = last) measures from that
    point itself, not from a zero-length segment."""
    if len(points) < 3:
        return points
    keep = [False] * len(points)
    keep[0] = keep[-1] = True
    stack = [(0, len(points) - 1)]
    while stack:
        first, last = stack.pop()
        ax, ay = points[first]
        bx, by = points[last]
        dx, dy = bx - ax, by - ay
        length = math.hypot(dx, dy)
        far, at = -1.0, -1
        for i in range(first + 1, last):
            px, py = points[i]
            if length == 0:
                d = math.hypot(px - ax, py - ay)
            else:
                d = abs(dy * px - dx * py + bx * ay - by * ax) / length
            if d > far:
                far, at = d, i
        if at >= 0 and far > tolerance:
            keep[at] = True
            stack.append((first, at))
            stack.append((at, last))
    return [p for p, k in zip(points, keep) if k]


def centroid(ring):
    """The area centroid of a closed ring."""
    a = cx = cy = 0.0
    for (x0, y0), (x1, y1) in zip(ring, ring[1:]):
        cross = x0 * y1 - x1 * y0
        a += cross
        cx += (x0 + x1) * cross
        cy += (y0 + y1) * cross
    if a == 0:
        return ring[0]
    return cx / (3 * a), cy / (3 * a)


def area(ring):
    return abs(sum(x0 * y1 - x1 * y0 for (x0, y0), (x1, y1) in zip(ring, ring[1:]))) / 2


def num(tenths):
    """A number of tenths, short: 12, 1.5, .5, -.5."""
    s = f'{tenths / 10:.1f}'
    if s.endswith('.0'):
        s = s[:-2]
    if s.startswith('0.'):
        s = s[1:]
    elif s.startswith('-0.'):
        s = '-' + s[2:]
    return s


def join(numbers):
    """Numbers one after another, a space only where no minus parts them."""
    out = ''
    for n in numbers:
        out += n if (not out or n.startswith('-')) else ' ' + n
    return out


def path(polygons):
    """Relative SVG commands, one decimal, from points rounded first so the
    steps add up to them exactly."""
    out = []
    for polygon in polygons:
        for ring in polygon:
            pts = [(round(x * 10), round(y * 10)) for x, y in ring]
            # Drop repeats the rounding made, and the closing point (z closes it).
            clean = [pts[0]]
            for p in pts[1:]:
                if p != clean[-1]:
                    clean.append(p)
            if len(clean) > 1 and clean[-1] == clean[0]:
                clean.pop()
            if len(clean) < 3:
                continue
            x, y = clean[0]
            steps = []
            for px, py in clean[1:]:
                steps += [num(px - x), num(py - y)]
                x, y = px, py
            out.append(f'M{join([num(clean[0][0]), num(clean[0][1])])}l{join(steps)}z')
    return ''.join(out)


def main():
    data = load(sys.argv[1] if len(sys.argv) > 1 else None)
    shapes = {}
    for f in data['features']:
        p = f['properties']
        if p.get('iso_a2') != 'BT' and p.get('adm0_a3') != 'BTN':
            continue
        name = NAMES.get(p['name'], p['name'])
        shapes.setdefault(name, []).extend(rings(f['geometry']))
    missing = sorted(set(APP) - set(shapes))
    extra = sorted(set(shapes) - set(APP))
    if missing or extra:
        sys.exit(f'names to map: missing {missing}, unknown {extra}')

    lngs = [x for polys in shapes.values() for poly in polys for ring in poly for x, _ in ring]
    lats = [y for polys in shapes.values() for poly in polys for ring in poly for _, y in ring]
    cos = math.cos(math.radians((min(lats) + max(lats)) / 2))
    k = WIDTH / ((max(lngs) - min(lngs)) * cos)
    lng0 = min(lngs) - PAD / (k * cos)
    lat0 = max(lats) + PAD / k
    w = WIDTH + 2 * PAD
    h = (max(lats) - min(lats)) * k + 2 * PAD

    def project(lng, lat):
        return (lng - lng0) * k * cos, (lat0 - lat) * k

    regions = {}
    for name in APP:
        polygons = []
        biggest, best = None, -1
        for poly in shapes[name]:
            projected = [simplify([project(*pt) for pt in ring], TOLERANCE) for ring in poly]
            projected = [r for r in projected if len(r) >= 4]
            if not projected:
                continue
            polygons.append(projected)
            if area(projected[0]) > best:
                best, biggest = area(projected[0]), projected[0]
        cx, cy = centroid(biggest)
        nx, ny = NUDGE.get(name, (0, 0))
        regions[name] = {'d': path(polygons), 'at': [round(cx + nx, 1), round(cy + ny, 1)]}

    out = {
        'source': 'Natural Earth admin-1 (public domain), tool/bhutan_map.py',
        'lng0': round(lng0, 6),
        'lat0': round(lat0, 6),
        'k': round(k, 4),
        'cos': round(cos, 6),
        'w': round(w, 1),
        'h': round(h, 1),
        'regions': regions,
    }
    OUT.write_text(json.dumps(out, separators=(',', ':')))
    print(f'{OUT.name}: {OUT.stat().st_size} bytes, {len(regions)} dzongkhags, {w:.0f} x {h:.0f} units')


if __name__ == '__main__':
    main()
