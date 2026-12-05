"""Draws the CurseForge project logo (assets/logo.png, 400x400) as flat, hand-painted 2D art:
ink outlines, two or three flat tones per shape, simple highlight shapes, a light brush texture.
A leather coin bag tied with rope, a gold medallion with a blue gem, spilled coins and sparkles,
inside a gold frame. Everything is drawn from code (no game art).

needs: pip install pillow numpy
usage: python tools/make_logo.py
"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 1600   # working size; downsampling to 400 smooths the edges
OUT = 400
Y, X = np.mgrid[0:S, 0:S].astype(np.float32) / S
INK = (0.12, 0.07, 0.05)
LINE = 0.0055  # outline width, as a share of the image


def P(v):
    return v * S


def rgb(*c):
    return np.array(c, np.float32)


def shape(fn):
    im = Image.new("L", (S, S), 0)
    fn(ImageDraw.Draw(im))
    return np.asarray(im, np.float32) / 255


def blur(a, r):
    im = Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255


def grow(m, w=LINE):
    """the mask widened by w (for outlines)"""
    r = w * S
    b = blur(m, r * 0.6)
    return np.clip((b - 0.04) * 12, 0, 1)


def shift(m, dx, dy):
    return np.roll(np.roll(m, int(dy * S), axis=0), int(dx * S), axis=1)


def over(img, col, a):
    a = np.clip(a, 0, 1)[..., None]
    return img * (1 - a) + np.asarray(col, np.float32) * a


def brush(seed, scale=7):
    """low-contrast painted texture, about 0.94..1.06"""
    rng = np.random.default_rng(seed)
    g = (rng.random((scale, scale)) * 255).astype(np.uint8)
    n = np.asarray(Image.fromarray(g).resize((S, S), Image.BICUBIC), np.float32) / 255
    streak = 0.5 + 0.5 * np.sin((X * 0.8 + Y) * 90 + n * 6)
    return (0.94 + 0.08 * n + 0.03 * streak)[..., None]


def cel(img, m, base, shadow, light=None, sdx=0.05, sdy=0.05, lmask=None, outline=True, seed=0):
    """outline, flat base, crescent shadow at the lower right, optional highlight shape"""
    if outline:
        img = over(img, INK, grow(m))
    img = over(img, rgb(*base) * brush(seed), m)
    crescent = m * (1 - shift(m, -sdx, -sdy))
    img = over(img, rgb(*shadow) * brush(seed + 1), crescent)
    if light is not None and lmask is not None:
        img = over(img, light, lmask * m)
    return img


def stroke(img, pts, w, col=INK):
    m = shape(lambda d: d.line([(P(x), P(y)) for x, y in pts], fill=255, width=int(P(w)), joint="curve"))
    return over(img, col, m)


def arc_pts(cx, cy, rx, ry, a0, a1, n=24):
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


# ---------------------------------------------------------------- background
r = np.sqrt((X - 0.5) ** 2 + (Y - 0.47) ** 2)
t = np.clip(r / 0.6, 0, 1)[..., None]
img = rgb(0.16, 0.42, 0.60) * (1 - t) + rgb(0.05, 0.13, 0.26) * t
img = img * brush(1, 5)
# flat rays behind the bag
ang = np.arctan2(Y - 0.42, X - 0.5)
rays = ((np.floor((ang + math.pi) / (2 * math.pi) * 18) % 2) == 0) & (r < 0.55)
img = over(img, rgb(0.30, 0.58, 0.78), rays * 0.18 * np.clip(1 - r / 0.55, 0, 1))
# rune ring
ring = (np.abs(r - 0.36) < 0.006) | (np.abs(r - 0.335) < 0.003)
img = over(img, rgb(0.55, 0.82, 0.95), ring * 0.35)
for k in range(12):
    a = k * math.pi / 6
    px, py = 0.5 + math.cos(a) * 0.3475, 0.47 + math.sin(a) * 0.3475
    dot = shape(lambda d: d.regular_polygon((P(px), P(py), P(0.011)), 4, rotation=math.degrees(a), fill=255))
    img = over(img, rgb(0.6, 0.86, 0.98), dot * 0.45)
# ground shadow
img = over(img, rgb(0.03, 0.07, 0.14), shape(lambda d: d.ellipse([P(0.2), P(0.83), P(0.8), P(0.94)], fill=255)) * 0.55)

# ---------------------------------------------------------------- bag
body = shape(lambda d: d.ellipse([P(0.245), P(0.415), P(0.755), P(0.875)], fill=255))
top = [(0.5 - 0.135 + i * 0.27 / 12, 0.215 - (0.022 if i % 2 else 0)) for i in range(13)]
neck_pts = [(0.445, 0.40)] + top + [(0.555, 0.40), (0.60, 0.46), (0.40, 0.46)]
neck = shape(lambda d: d.polygon([(P(x), P(y)) for x, y in neck_pts], fill=255))
bag = np.maximum(body, neck)
LEATHER, LEATHER_D, LEATHER_L = (0.66, 0.42, 0.20), (0.44, 0.25, 0.11), (0.82, 0.60, 0.34)
img = over(img, INK, grow(bag, LINE * 1.3))
img = over(img, rgb(*LEATHER) * brush(3), bag)
img = over(img, rgb(*LEATHER_D) * brush(4), body * (1 - shift(body, -0.075, -0.06)))
img = over(img, rgb(*LEATHER_D) * brush(4), neck * (1 - shift(neck, -0.035, 0)) * (Y < 0.40))
# highlight shapes on the upper left
hl = shape(lambda d: d.ellipse([P(0.30), P(0.47), P(0.43), P(0.58)], fill=255))
img = over(img, rgb(*LEATHER_L), hl * body * (1 - shift(hl, 0.02, 0.02)) * 0.9)
img = over(img, rgb(*LEATHER_L), shape(lambda d: d.ellipse([P(0.315), P(0.62), P(0.345), P(0.70)], fill=255)) * 0.8)
# fold lines from the tie into the body
for pts in [[(0.465, 0.44), (0.44, 0.48), (0.425, 0.53)],
            [(0.535, 0.44), (0.565, 0.48), (0.585, 0.53)],
            [(0.50, 0.45), (0.50, 0.49)],
            [(0.44, 0.235), (0.45, 0.30), (0.455, 0.37)],
            [(0.56, 0.235), (0.55, 0.30), (0.545, 0.37)],
            [(0.50, 0.24), (0.50, 0.36)]]:
    img = stroke(img, pts, 0.005, rgb(0.30, 0.16, 0.07))
# stitched seam along the bottom
for i in range(16):
    a0 = 25 + i * 8.2
    img = stroke(img, arc_pts(0.5, 0.645, 0.215, 0.19, a0, a0 + 4.5, 3), 0.005, rgb(0.93, 0.80, 0.55))
# opening with light inside
img = over(img, INK, grow(shape(lambda d: d.ellipse([P(0.385), P(0.19), P(0.615), P(0.235)], fill=255))))
img = over(img, rgb(0.10, 0.06, 0.05), shape(lambda d: d.ellipse([P(0.385), P(0.19), P(0.615), P(0.235)], fill=255)))
img = over(img, rgb(0.45, 0.85, 1.0), shape(lambda d: d.ellipse([P(0.43), P(0.20), P(0.57), P(0.225)], fill=255)))
img = over(img, rgb(0.85, 0.97, 1.0), shape(lambda d: d.ellipse([P(0.47), P(0.205), P(0.53), P(0.218)], fill=255)))

# rope tie, a hanging end and a tassel
ROPE, ROPE_D, ROPE_L = (0.90, 0.74, 0.42), (0.66, 0.49, 0.24), (1.0, 0.92, 0.68)
tail = shape(lambda d: d.line([(P(0.56), P(0.395)), (P(0.60), P(0.44)), (P(0.615), P(0.50))], fill=255, width=int(P(0.024)), joint="curve"))
img = cel(img, tail, ROPE, ROPE_D, sdx=0.008, sdy=0.0, seed=5)
tassel = shape(lambda d: d.polygon([(P(0.598), P(0.49)), (P(0.632), P(0.49)), (P(0.648), P(0.565)), (P(0.582), P(0.565))], fill=255))
img = cel(img, tassel, ROPE, ROPE_D, sdx=0.012, sdy=0.0, seed=6)
for k in range(4):
    x0 = 0.595 + k * 0.014
    img = stroke(img, [(x0 + 0.002, 0.50), (x0 + 0.004 - (0.002 if k < 2 else -0.002), 0.558)], 0.0035, rgb(*ROPE_D))
img = over(img, rgb(*ROPE_D), shape(lambda d: d.rectangle([P(0.596), P(0.488), P(0.634), P(0.5)], fill=255)))
rope = shape(lambda d: d.rounded_rectangle([P(0.42), P(0.365), P(0.58), P(0.415)], radius=P(0.025), fill=255))
img = cel(img, rope, ROPE, ROPE_D, sdx=0.0, sdy=0.02, seed=7)
img = over(img, rgb(*ROPE_L), shape(lambda d: d.rounded_rectangle([P(0.44), P(0.373), P(0.56), P(0.382)], radius=P(0.004), fill=255)))
for k in range(7):
    x0 = 0.435 + k * 0.021
    img = stroke(img, [(x0, 0.37), (x0 + 0.014, 0.41)], 0.0035, rgb(*ROPE_D))
knot = shape(lambda d: d.ellipse([P(0.535), P(0.365), P(0.585), P(0.415)], fill=255))
img = cel(img, knot, ROPE, ROPE_D, sdx=0.01, sdy=0.012, seed=8)

# ---------------------------------------------------------------- medallion with gem
GOLD, GOLD_D, GOLD_L = (0.98, 0.78, 0.30), (0.76, 0.50, 0.14), (1.0, 0.95, 0.70)
mx, my = 0.5, 0.655
med = shape(lambda d: d.ellipse([P(mx - 0.092), P(my - 0.092), P(mx + 0.092), P(my + 0.092)], fill=255))
img = over(img, rgb(0.20, 0.10, 0.05), shift(med, 0.012, 0.014) * 0.55)  # cast shadow
img = cel(img, med, GOLD, GOLD_D, sdx=0.02, sdy=0.02, seed=9)
img = stroke(img, arc_pts(mx, my, 0.074, 0.074, 190, 260, 12), 0.008, rgb(*GOLD_L))
for k in range(8):
    a = math.radians(22.5 + k * 45)
    px, py = mx + math.cos(a) * 0.077, my + math.sin(a) * 0.077
    stud = shape(lambda d: d.ellipse([P(px - 0.007), P(py - 0.007), P(px + 0.007), P(py + 0.007)], fill=255))
    img = cel(img, stud, GOLD_L, GOLD_D, sdx=0.004, sdy=0.004, seed=10)
gem = shape(lambda d: d.ellipse([P(mx - 0.058), P(my - 0.058), P(mx + 0.058), P(my + 0.058)], fill=255))
img = cel(img, gem, (0.22, 0.58, 1.0), (0.08, 0.28, 0.72), sdx=0.022, sdy=0.022, seed=11)
facet = shape(lambda d: d.regular_polygon((P(mx), P(my), P(0.032)), 8, rotation=22.5, fill=255))
img = over(img, rgb(0.42, 0.75, 1.0), facet * 0.85)
img = over(img, rgb(0.90, 0.98, 1.0), shape(lambda d: d.ellipse([P(mx - 0.038), P(my - 0.042), P(mx - 0.012), P(my - 0.022)], fill=255)))
img = over(img, rgb(0.90, 0.98, 1.0), shape(lambda d: d.ellipse([P(mx + 0.018), P(my + 0.020), P(mx + 0.028), P(my + 0.030)], fill=255)) * 0.8)

# ---------------------------------------------------------------- coins
def coin(img, cx, cy, rad, tilt, seed):
    ry = rad * tilt
    edge = shape(lambda d: d.ellipse([P(cx - rad), P(cy - ry + rad * 0.12), P(cx + rad), P(cy + ry + rad * 0.12)], fill=255))
    face = shape(lambda d: d.ellipse([P(cx - rad), P(cy - ry), P(cx + rad), P(cy + ry)], fill=255))
    both = np.maximum(edge, face)
    img = over(img, INK, grow(both))
    img = over(img, rgb(*GOLD_D), both)
    img = over(img, rgb(*GOLD) * brush(seed), face)
    inner = shape(lambda d: d.ellipse([P(cx - rad * 0.68), P(cy - ry * 0.68), P(cx + rad * 0.68), P(cy + ry * 0.68)], outline=255, width=int(P(0.004))))
    img = over(img, rgb(*GOLD_D), inner)
    img = stroke(img, arc_pts(cx, cy, rad * 0.82, ry * 0.82, 200, 250, 8), 0.005, rgb(*GOLD_L))
    return img

for c in [(0.25, 0.875, 0.068, 0.40, 1), (0.25, 0.85, 0.068, 0.40, 2), (0.25, 0.825, 0.068, 0.40, 3),
          (0.35, 0.905, 0.058, 0.38, 4), (0.185, 0.905, 0.045, 0.40, 5),
          (0.745, 0.885, 0.064, 0.42, 6), (0.655, 0.915, 0.054, 0.36, 7), (0.80, 0.835, 0.048, 0.5, 8)]:
    img = coin(img, *c)

# ---------------------------------------------------------------- sparkles
def star(img, cx, cy, size, col=(0.92, 0.98, 1.0)):
    w = size * 0.22
    pts = [(cx, cy - size), (cx + w, cy - w), (cx + size, cy), (cx + w, cy + w),
           (cx, cy + size), (cx - w, cy + w), (cx - size, cy), (cx - w, cy - w)]
    m = shape(lambda d: d.polygon([(P(x), P(y)) for x, y in pts], fill=255))
    img = over(img, rgb(0.4, 0.75, 1.0), blur(m, size * S * 0.25) * 0.6)
    return over(img, col, m)

for sx, sy, ss in [(0.40, 0.11, 0.045), (0.60, 0.14, 0.032), (0.50, 0.075, 0.022), (0.19, 0.78, 0.028),
                   (0.83, 0.78, 0.022), (0.46, 0.60, 0.016), (0.70, 0.33, 0.018)]:
    img = star(img, sx, sy, ss)
rng = np.random.default_rng(3)
for _ in range(14):
    px, py = 0.5 + rng.normal(0, 0.09), 0.18 - abs(rng.normal(0, 0.06))
    rr = rng.uniform(0.004, 0.008)
    img = over(img, rgb(0.7, 0.92, 1.0), shape(lambda d: d.ellipse([P(px - rr), P(py - rr), P(px + rr), P(py + rr)], fill=255)))

# ---------------------------------------------------------------- frame
B = 0.062
d = np.minimum(np.minimum(X, 1 - X), np.minimum(Y, 1 - Y))
img = over(img, rgb(0.02, 0.05, 0.10), np.clip(1 - (d - B) / 0.03, 0, 1) * (d >= B) * 0.55)  # inner shadow
frame = (d < B).astype(np.float32)
upper_left = (X + Y < 1).astype(np.float32)
img = over(img, rgb(*GOLD) * brush(20), frame * upper_left)
img = over(img, rgb(*GOLD_D) * brush(21), frame * (1 - upper_left))
img = over(img, rgb(*GOLD_L), ((d > B * 0.28) & (d < B * 0.40)) * upper_left * 0.9)
img = over(img, rgb(0.85, 0.62, 0.22), ((d > B * 0.28) & (d < B * 0.40)) * (1 - upper_left) * 0.9)
img = over(img, INK, (d < LINE * 0.9) | ((d > B - LINE) & (d < B)) | ((d > B * 0.55) & (d < B * 0.55 + LINE * 0.6)))
# corner diamonds with a blue gem
for cx, cy in [(B / 2, B / 2), (1 - B / 2, B / 2), (B / 2, 1 - B / 2), (1 - B / 2, 1 - B / 2)]:
    dia = shape(lambda dr: dr.regular_polygon((P(cx), P(cy), P(B * 0.95)), 4, fill=255))
    img = cel(img, dia, GOLD, GOLD_D, sdx=0.012, sdy=0.012, seed=22)
    g = shape(lambda dr: dr.regular_polygon((P(cx), P(cy), P(B * 0.48)), 4, fill=255))
    img = cel(img, g, (0.25, 0.6, 1.0), (0.08, 0.28, 0.72), sdx=0.008, sdy=0.008, seed=23)
    img = over(img, rgb(0.9, 0.98, 1.0), shape(lambda dr: dr.ellipse([P(cx - B * 0.22), P(cy - B * 0.24), P(cx - B * 0.06), P(cy - B * 0.1)], fill=255)))

# ---------------------------------------------------------------- finish
img = np.clip(img, 0, 1)
out = Image.fromarray((img * 255).astype(np.uint8), "RGB").resize((OUT, OUT), Image.LANCZOS)
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.makedirs(os.path.join(root, "assets"), exist_ok=True)
path = os.path.join(root, "assets", "logo.png")
out.save(path, optimize=True)
print("wrote", path)
