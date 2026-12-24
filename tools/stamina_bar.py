"""Renders the stamina bar slices used by gamemode/src/services/stamina/cl_hud.lua.

Each slice is drawn at four times the 32 px reference size with 8x8 supersampling: a
stadium-shaped dark track with a stepped grey rim, and a white fill with horizontal
shading bands that brighten toward its rounded ends.

Usage: python tools/stamina_bar.py content/materials/marauth/hud/stamina [reference_dir]
Passing a folder of the 32 px reference slices prints how far each render strays from it.
"""
import sys, os
import numpy as np
from PIL import Image

OUT = sys.argv[1]
ORIG = sys.argv[2] if len(sys.argv) > 2 else None
K, SS = 4, 8
SHEEN_START, SHEEN_FALLOFF = 1.0, 2.2

TRACK_Y = [26, 30, 30, 27, 23, 19, 17, 16, 16, 14, 14, 12, 12, 11, 10, 9, 8, 7, 7, 7, 6, 6, 6, 4]
FILL_Y = [255, 255, 255, 242, 218, 200, 200, 210, 222, 233, 239, 244, 250, 255, 255, 255, 255, 255, 233, 193, 163, 166, 195, 231]

def grid(w, h):
    n = np.arange(w * K * SS); m = np.arange(h * K * SS)
    x = (n + 0.5) / (K * SS); y = (m + 0.5) / (K * SS)
    return np.meshgrid(x, y)

def stadium(x, y, cap):
    if cap == 'center':
        return np.abs(y - 16)
    if cap == 'left':
        return np.hypot(np.minimum(x - 16, 0), y - 16)
    return np.hypot(np.maximum(x - 16, 0), y - 16)

def profile(values, y, first):
    centers = np.arange(len(values)) + first + 0.5
    return np.interp(y, centers, values)

def reduce(rgb, a, w, h):
    shape = (h * K, SS, w * K, SS)
    asum = a.reshape(shape).sum(axis=(1, 3))
    csum = (rgb * a).reshape(shape).sum(axis=(1, 3))
    color = np.where(asum > 0, csum / np.maximum(asum, 1e-9), 255)
    alpha = asum / (SS * SS)
    return np.dstack([color, color, color, alpha]).round().clip(0, 255).astype(np.uint8)

def track(cap, w):
    x, y = grid(w, 32)
    d = 16 - stadium(x, y, cap)
    rim = np.select([d < 2, d < 3, d < 4], [47, 52, 61], 0).astype(float)
    inner = profile(TRACK_Y, np.clip(y, 4.5, 27.5), 4)
    rgb = np.where(d < 4, rim, inner)
    a = np.where(d > 0, 255.0, 0.0)
    return reduce(rgb, a, w, 32)

def fill(cap, w):
    x, y = grid(w, 32)
    d = 12 - stadium(x, y, cap)
    rgb = profile(FILL_Y, np.clip(y, 4.5, 27.5), 4)
    if cap != 'center':
        reach = np.sqrt(np.clip(144 - (y - 16) ** 2, 0, None))
        h = x - (16 - reach) if cap == 'left' else (16 + reach) - x
        sheen = np.clip(np.exp(-(h - SHEEN_START) / SHEEN_FALLOFF), 0, 1)
        rgb = rgb + (255 - rgb) * sheen
    glow = np.interp(-d, [0, 0.5, 1.5, 2.5], [17, 17, 6, 0])
    a = np.where(d > 0, 255.0, glow)
    return reduce(rgb, a, w, 32)

os.makedirs(OUT, exist_ok=True)
pieces = {
    'track_left': (track, 'left', 32, 'corner.png'),
    'track_center': (track, 'center', 8, 'center.png'),
    'track_right': (track, 'right', 32, 'corner_right.png'),
    'fill_left': (fill, 'left', 32, 'corner_fill.png'),
    'fill_center': (fill, 'center', 8, 'center_fill.png'),
    'fill_right': (fill, 'right', 32, 'corner_fillb.png'),
}
for name, (fn, cap, w, orig) in pieces.items():
    img = fn(cap, w)
    Image.fromarray(img, 'RGBA').save(os.path.join(OUT, name + '.png'), optimize=True)
    if ORIG is None:
        continue
    small = np.array(Image.fromarray(img, 'RGBA').reduce(K), float)
    ref = np.array(Image.open(os.path.join(ORIG, orig)).convert('RGBA'), float)
    pa = ref[..., 3:] / 255; sa = small[..., 3:] / 255
    diff = np.abs(ref[..., :3] * pa - small[..., :3] * sa).mean(), np.abs(ref[..., 3] - small[..., 3]).mean()
    print(f'{name}: {img.shape[1]}x{img.shape[0]}  vs original at 1x: premul rgb {diff[0]:.2f}, alpha {diff[1]:.2f} (mean abs, 0-255)')
