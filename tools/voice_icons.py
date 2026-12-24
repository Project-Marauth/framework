"""Renders the speaker indicator icons registered in gamemode/src/services/voice/sh_voice.lua.

Each icon set is a static base and a mover that the client reveals bottom-up with the
talker's voice level. The shapes follow the framework's own vector glyphs (the HUD voice
panel's microphone and the radio addon's walkie-talkie): a microphone with a capsule head,
a cradle, a stem and a foot, and a walkie-talkie with an outlined body, an antenna on a
collar, a channel knob, a side talk button, a screen and a speaker grille. Every shape is a signed distance field in unit coordinates,
antialiased analytically at 1024 px.

Usage: python tools/voice_icons.py content/materials/marauth/voice
Prints each mover's fill band, the vertical range RegisterIcon is given for it.
"""
import os
import sys

import numpy as np
from PIL import Image

SIZE = 1024

MIC_HEAD = dict(x=0.5, top=0.06, bottom=0.6, radius=0.18, stroke=0.075)
MIC_CRADLE = dict(y=0.42, radius=0.29, stroke=0.07, arm=0.36)
MIC_STEM_BOTTOM = 0.86
MIC_FOOT = dict(width=0.4, y=0.895, height=0.07)
MIC_FILL_INSET = 0.025

RADIO_BODY = dict(x0=0.29, y0=0.29, x1=0.71, y1=0.96, radius=0.11, stroke=0.075)
RADIO_ANTENNA = dict(x=0.39, top=0.03, width=0.085, collar=0.15, collar_top=0.2)
RADIO_KNOB = dict(x0=0.55, y0=0.2, x1=0.65, radius=0.035)
RADIO_BUTTON = dict(x0=0.235, y0=0.42, x1=0.3, y1=0.6, radius=0.03)
RADIO_SCREEN = dict(x0=0.38, y0=0.38, x1=0.62, y1=0.6, radius=0.045, stroke=0.045)
RADIO_GRILLE = dict(columns=(0.415, 0.5, 0.585), rows=(0.71, 0.79), radius=0.03)
RADIO_FILL_INSET = 0.02


def segment(x, y, cx, y0, y1):
    return np.hypot(x - cx, y - np.clip(y, y0, y1))


def box(x, y, x0, y0, x1, y1, radius=0.0):
    hx, hy = (x1 - x0) / 2 - radius, (y1 - y0) / 2 - radius
    qx, qy = np.abs(x - (x0 + x1) / 2) - hx, np.abs(y - (y0 + y1) / 2) - hy
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - radius


def stroke(distance, width):
    return np.abs(distance + width / 2) - width / 2


def mic_head(x, y, inset=0.0):
    h = MIC_HEAD
    return segment(x, y, h['x'], h['top'] + h['radius'], h['bottom'] - h['radius']) - h['radius'] + inset


def mic(x, y):
    h, c, f = MIC_HEAD, MIC_CRADLE, MIC_FOOT
    head = stroke(mic_head(x, y), h['stroke'])
    ring = np.abs(np.hypot(x - h['x'], y - c['y']) - c['radius']) - c['stroke'] / 2
    cradle = np.maximum(ring, c['y'] - y)
    for side in (-1, 1):
        cradle = np.minimum(cradle, segment(x, y, h['x'] + side * c['radius'], c['arm'], c['y']) - c['stroke'] / 2)
    stem = segment(x, y, h['x'], c['y'] + c['radius'], MIC_STEM_BOTTOM) - c['stroke'] / 2
    foot = box(x, y, h['x'] - f['width'] / 2, f['y'] - f['height'] / 2, h['x'] + f['width'] / 2, f['y'] + f['height'] / 2, f['height'] / 2)
    return np.minimum.reduce([head, cradle, stem, foot])


def mic_mover(x, y):
    return mic_head(x, y, MIC_FILL_INSET + MIC_HEAD['stroke'])


def radio_screen(x, y, inset=0.0):
    s = RADIO_SCREEN
    return box(x, y, s['x0'] + inset, s['y0'] + inset, s['x1'] - inset, s['y1'] - inset, max(s['radius'] - inset, 0))


def radio(x, y):
    b, a, k, p, s, g = RADIO_BODY, RADIO_ANTENNA, RADIO_KNOB, RADIO_BUTTON, RADIO_SCREEN, RADIO_GRILLE
    outline = box(x, y, b['x0'], b['y0'], b['x1'], b['y1'], b['radius'])
    body = stroke(outline, b['stroke'])
    hollow = outline + b['stroke']
    antenna = segment(x, y, a['x'], a['top'] + a['width'] / 2, b['y0'] + b['radius']) - a['width'] / 2
    collar = box(x, y, a['x'] - a['collar'] / 2, a['collar_top'], a['x'] + a['collar'] / 2, b['y0'] + b['radius'], a['collar'] * 0.25)
    knob = box(x, y, k['x0'], k['y0'], k['x1'], b['y0'] + b['radius'], k['radius'])
    button = box(x, y, p['x0'], p['y0'], p['x1'] + b['stroke'], p['y1'], p['radius'])
    fittings = np.maximum(np.minimum.reduce([antenna, collar, knob, button]), -hollow)
    screen = stroke(radio_screen(x, y), s['stroke'])
    shape = np.minimum.reduce([body, fittings, screen])
    for row in g['rows']:
        for column in g['columns']:
            shape = np.minimum(shape, np.hypot(x - column, y - row) - g['radius'])
    return shape


def radio_mover(x, y):
    return radio_screen(x, y, RADIO_SCREEN['stroke'] + RADIO_FILL_INSET)


ICONS = {'mic': mic, 'mic_mover': mic_mover, 'radio': radio, 'radio_mover': radio_mover}


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)

    t = (np.arange(SIZE, dtype=np.float64) + 0.5) / SIZE
    x, y = np.meshgrid(t, t)

    for name, shape in ICONS.items():
        alpha = np.clip(0.5 - shape(x, y) * SIZE, 0, 1)
        rgba = np.zeros((SIZE, SIZE, 4), np.uint8)
        rgba[..., :3] = 255
        rgba[..., 3] = np.round(alpha * 255)
        Image.fromarray(rgba, 'RGBA').save(os.path.join(out, name + '.png'), optimize=True)

        if name.endswith('_mover'):
            rows = np.nonzero(rgba[..., 3].max(axis=1))[0]
            print(f'{name}: fill band {rows[0] / SIZE:.3f} to {(rows[-1] + 1) / SIZE:.3f}')


if __name__ == '__main__':
    main()
