"""Turns every rendered glyph into a pure white mask: colour channels forced to white, alpha kept, so filtering at small sizes never pulls a dark fringe in from transparent pixels."""
import os
import sys

from PIL import Image

folder = sys.argv[1]
for name in sorted(os.listdir(folder)):
    if not name.endswith(".png"):
        continue
    path = os.path.join(folder, name)
    alpha = Image.open(path).convert("RGBA").getchannel("A")
    white = Image.new("RGBA", alpha.size, (255, 255, 255, 0))
    white.putalpha(alpha)
    white.save(path, optimize=True)
print("bled", folder)
