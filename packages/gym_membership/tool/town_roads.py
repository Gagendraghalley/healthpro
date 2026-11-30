"""Builds assets/welcome/town_<key>.bin, the Welcome page's town maps.

The roads and rivers around each of Bhutan's main towns from OpenStreetMap
(© OpenStreetMap contributors, ODbL: https://www.openstreetmap.org/copyright),
simplified and packed small for the page to draw (TownMap in
lib/src/welcome/town_map.dart, which shows the town nearest the visitor).

    python3 tool/town_roads.py                 # fetches from Overpass
    python3 tool/town_roads.py saved.json      # or from a saved Overpass answer

File layout (little-endian): float64 latitude, float64 longitude (the town's
centre), uint32 line count, then per line uint8 kind, uint16 point count, and
each point as int16 x, int16 y: metres east and south of the centre. Kinds:
0 main road, 1 road, 2 street, 3 track, 4 river.
"""

import json
import math
import struct
import sys
import urllib.parse
import urllib.request
from pathlib import Path

# Key, centre (latitude, longitude) and how many km round it. Keep in step
# with MapTown.all in lib/src/welcome/town_map.dart (its test checks).
TOWNS = [
    ('bumthang', 27.549, 90.752, 5),
    ('chhukha', 27.100, 89.534, 4),
    ('phuentsholing', 26.852, 89.388, 6),
    ('gedu', 26.922, 89.523, 4),
    ('dagana', 27.067, 89.876, 4),
    ('gasa', 27.907, 89.727, 4),
    ('haa', 27.367, 89.281, 5),
    ('lhuentse', 27.667, 91.184, 4),
    ('mongar', 27.275, 91.240, 5),
    ('paro', 27.431, 89.413, 7),
    ('pemagatshel', 27.038, 91.403, 4),
    ('punakha', 27.567, 89.864, 5),
    ('samdrup_jongkhar', 26.800, 91.505, 5),
    ('samtse', 26.899, 89.099, 5),
    ('sarpang', 26.864, 90.267, 4),
    ('gelephu', 26.870, 90.486, 6),
    ('thimphu', 27.4728, 89.6393, 8),
    ('trashigang', 27.333, 91.553, 5),
    ('trashiyangtse', 27.611, 91.498, 4),
    ('trongsa', 27.500, 90.507, 4),
    ('tsirang', 27.008, 90.123, 4),
    ('wangdue', 27.486, 89.899, 5),
    ('zhemgang', 27.217, 90.658, 4),
]
OUT = Path(__file__).resolve().parent.parent / 'assets' / 'welcome'
SERVERS = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
]
KINDS = {
    0: {'motorway', 'trunk', 'primary', 'secondary', 'motorway_link', 'trunk_link', 'primary_link', 'secondary_link'},
    1: {'tertiary', 'tertiary_link', 'unclassified', 'pedestrian'},
    2: {'residential', 'living_street', 'service'},
    3: {'track'},
}
# How far a simplified line may stray, in metres, by kind.
TOLERANCE = {0: 2.0, 1: 2.5, 2: 3.0, 3: 5.0, 4: 6.0}


def box(lat, lng, km):
    """South, west, north, east."""
    dlat = km / 110.54
    dlng = km / (111.32 * math.cos(math.radians(lat)))
    return (lat - dlat, lng - dlng, lat + dlat, lng + dlng)


def fetch():
    roads = '|'.join(sorted(set().union(*KINDS.values())))
    parts = []
    for _, lat, lng, km in TOWNS:
        b = '({:.4f},{:.4f},{:.4f},{:.4f})'.format(*box(lat, lng, km))
        parts.append(f'way["highway"~"^({roads})$"]{b};way["waterway"="river"]{b};')
    query = f'[out:json][timeout:180];({"".join(parts)});out geom;'
    for server in SERVERS:
        try:
            request = urllib.request.Request(
                server, data=urllib.parse.urlencode({'data': query}).encode(), headers={'User-Agent': 'map-build/1.0'})
            with urllib.request.urlopen(request, timeout=300) as answer:
                return json.load(answer)
        except Exception as error:  # A busy server: try the next.
            print(f'{server}: {error}', file=sys.stderr)
    sys.exit('No Overpass server answered; try again later.')


def kind_of(tags):
    if tags.get('waterway') == 'river':
        return 4
    highway = tags.get('highway')
    for kind, names in KINDS.items():
        if highway in names:
            return kind
    return None


def simplify(points, tolerance):
    """Douglas-Peucker."""
    if len(points) < 3:
        return points
    (ax, ay), (bx, by) = points[0], points[-1]
    dx, dy = bx - ax, by - ay
    length = math.hypot(dx, dy)
    far, at = -1.0, 0
    for i in range(1, len(points) - 1):
        px, py = points[i]
        d = abs(dy * (px - ax) - dx * (py - ay)) / length if length else math.hypot(px - ax, py - ay)
        if d > far:
            far, at = d, i
    if far <= tolerance:
        return [points[0], points[-1]]
    return simplify(points[:at + 1], tolerance)[:-1] + simplify(points[at:], tolerance)


def build(key, lat0, lng0, km, ways):
    south, west, north, east = box(lat0, lng0, km)
    lines = []
    for kind, geometry in ways:
        if not any(south <= p['lat'] <= north and west <= p['lon'] <= east for p in geometry):
            continue
        metres = [((p['lon'] - lng0) * 111320 * math.cos(math.radians(lat0)), -(p['lat'] - lat0) * 110540)
                  for p in geometry]
        points = [(round(x), round(y)) for x, y in simplify(metres, TOLERANCE[kind])]
        points = [p for i, p in enumerate(points) if i == 0 or p != points[i - 1]]
        if len(points) >= 2 and all(abs(c) < 32000 for p in points for c in p):
            lines.append((kind, points))
    # Rivers first, main roads last: drawn in this order, the main roads on top.
    lines.sort(key=lambda line: (-line[0] if line[0] != 4 else -9))
    body = bytearray(struct.pack('<ddI', lat0, lng0, len(lines)))
    for kind, points in lines:
        body += struct.pack('<BH', kind, len(points))
        for x, y in points:
            body += struct.pack('<hh', x, y)
    (OUT / f'town_{key}.bin').write_bytes(bytes(body))
    return len(lines), len(body)


def main():
    data = json.loads(Path(sys.argv[1]).read_text()) if len(sys.argv) > 1 else fetch()
    ways = []
    for element in data.get('elements', []):
        kind = kind_of(element.get('tags', {}))
        geometry = element.get('geometry') or []
        if kind is not None and len(geometry) >= 2:
            ways.append((kind, geometry))
    total = 0
    for key, lat, lng, km in TOWNS:
        count, size = build(key, lat, lng, km, ways)
        total += size
        print(f'{key}: {count} lines, {size // 1024} KB')
    print(f'all: {total // 1024} KB')


if __name__ == '__main__':
    main()
