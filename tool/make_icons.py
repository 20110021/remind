"""Draws the launcher PNGs and the Windows icon: a ring with a dot.

Needs only Python. The same shape is in the ic_*.xml drawables, so change both.
Run from the project root: python3 tool/make_icons.py
"""
import math
import struct
import zlib

LIGHT, INK = (0xFA, 0xF9, 0xF5), (0x2B, 0x2A, 0x27)
RING, STROKE = 24, 6.5  # around the middle of a 100 x 100 square
DOT, DOT_RADIUS = (19, -19), 7.5
GAP = -82, -8  # degrees, clockwise from the right


def glyph(x, y):
    """Distance from the shape's edge; negative inside."""
    angle = math.degrees(math.atan2(y, x))
    if GAP[0] < angle < GAP[1]:
        ends = [(RING * math.cos(math.radians(a)), RING * math.sin(math.radians(a))) for a in GAP]
        ring = min(math.hypot(x - a, y - b) for a, b in ends)
    else:
        ring = abs(math.hypot(x, y) - RING)
    dot = math.hypot(x - DOT[0], y - DOT[1]) - DOT_RADIUS
    return min(ring - STROKE / 2, dot)


def tile(x, y, radius):
    """Distance from the edge of the rounded 100 x 100 square."""
    a, b = abs(x) - 50 + radius, abs(y) - 50 + radius
    return math.hypot(max(a, 0), max(b, 0)) + min(max(a, b), 0) - radius


def draw(size, zoom):
    """Rows of RGBA pixels."""
    unit = 100 / size
    cover = lambda d: min(max(0.5 - d / unit, 0), 1)
    rows = []
    for j in range(size):
        row = []
        for i in range(size):
            x, y = (i + 0.5) * unit - 50, (j + 0.5) * unit - 50
            ink = cover(glyph(x / zoom, y / zoom) * zoom)
            color = [round(a + (b - a) * ink) for a, b in zip(LIGHT, INK)]
            row.append((*color, round(255 * cover(tile(x, y, 22)))))
        rows.append(row)
    return rows


def png(rows):
    size = len(rows)
    raw = b''.join(b'\0' + bytes(v for p in row for v in p) for row in rows)
    chunk = lambda kind, data: (struct.pack('>I', len(data)) + kind + data
                                + struct.pack('>I', zlib.crc32(kind + data)))
    return (b'\x89PNG\r\n\x1a\n'
            + chunk(b'IHDR', struct.pack('>2I5B', size, size, 8, 6, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))


def bmp(rows):
    size = len(rows)
    pixels = b''.join(bytes((b, g, r, a)) for row in reversed(rows) for r, g, b, a in row)
    mask = bytes((size + 31) // 32 * 4 * size)
    return struct.pack('<IiiHHIIiiII', 40, size, size * 2, 1, 32, 0, len(pixels), 0, 0, 0, 0) + pixels + mask


def ico(sizes):
    images = []
    for size in sizes:
        # Small sizes need a larger shape to stay readable.
        rows = draw(size, 1.4 if size <= 24 else 1.3 if size <= 48 else 1.15)
        images.append(png(rows) if size == 256 else bmp(rows))
    offset = 6 + 16 * len(sizes)
    head = struct.pack('<3H', 0, 1, len(sizes))
    for size, image in zip(sizes, images):
        head += struct.pack('<4B2H2I', size % 256, size % 256, 0, 0, 1, 32, len(image), offset)
        offset += len(image)
    return head + b''.join(images)


for folder, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    with open(f'android/app/src/main/res/mipmap-{folder}/ic_launcher.png', 'wb') as f:
        f.write(png(draw(size, 1.15)))
with open('windows/runner/resources/app_icon.ico', 'wb') as f:
    f.write(ico([16, 20, 24, 32, 40, 48, 64, 256]))
