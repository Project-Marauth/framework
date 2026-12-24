"""Reads a title PNG and prints the intro's header band and draw-on strokes as Lua config.

Usage: python strokes.py <title.png> <prefix>

The art's two text rows are found from its alpha. Each connected piece of the lower row becomes a stroke, wiped along its long axis. A piece that is a whole glyph is split into two columns wiped in opposite directions, which reads as two pen strokes meeting.
"""
import sys
from collections import deque

import numpy as np
from PIL import Image

PADDING = 3
GLYPH_MIN = 60


def components(mask, top, bottom):
    height, width = mask.shape
    seen = np.zeros(mask.shape, bool)
    found = []
    ys, xs = np.where(mask[top:bottom + 1])

    for y0, x0 in zip(ys + top, xs):
        if seen[y0, x0]:
            continue

        queue = deque([(y0, x0)])
        seen[y0, x0] = True
        left = right = x0
        high = low = y0
        count = 0

        while queue:
            y, x = queue.popleft()
            count += 1
            left, right, high, low = min(left, x), max(right, x), min(high, y), max(low, y)

            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                ny, nx = y + dy, x + dx
                if top <= ny <= bottom and 0 <= nx < width and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    queue.append((ny, nx))

        if count > 30:
            found.append((int(left), int(high), int(right), int(low)))

    return sorted(found)


def strokes_for(parts):
    strokes = []
    flip = False

    for left, top, right, bottom in parts:
        width, height = right - left, bottom - top

        if width > GLYPH_MIN and height > GLYPH_MIN:
            middle = (left + right) // 2
            strokes.append((left, top, middle, bottom, "down"))
            strokes.append((middle, top, right, bottom, "up"))
        elif width >= height:
            strokes.append((left, top, right, bottom, "left" if flip else "right"))
        else:
            strokes.append((left, top, right, bottom, "up" if flip else "down"))

        flip = not flip

    return strokes


def main():
    image = Image.open(sys.argv[1]).convert("RGBA")
    prefix = sys.argv[2]
    width, height = image.size
    mask = np.array(image)[:, :, 3] > 40

    rows = np.where(mask.any(axis=1))[0]
    bands = []
    start = previous = rows[0]
    for row in rows[1:]:
        if row != previous + 1:
            bands.append((int(start), int(previous)))
            start = row
        previous = row
    bands.append((int(start), int(previous)))

    header, body = bands[0], bands[-1]

    print(f"{prefix}_LOGO_ASPECT = {width / height:.4f}")
    print(f"{prefix}_LOGO_HEADER = {{{(header[0] - PADDING) / height:.4f}, {(header[1] + PADDING) / height:.4f}}}")
    print(f"{prefix}_LOGO_STROKES = {{")

    for left, top, right, bottom, direction in strokes_for(components(mask, body[0], body[1])):
        print(
            f'    {{{(left - PADDING) / width:.4f}, {(top - PADDING) / height:.4f}, '
            f'{(right + PADDING) / width:.4f}, {(bottom + PADDING) / height:.4f}, "{direction}"}},'
        )

    print("}")


main()
