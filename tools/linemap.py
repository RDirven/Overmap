"""Turn a /om capture screenshot into an Overmap line map.

    python tools/linemap.py <screenshot.png> <mapID> <artWidth> <artHeight> [--name "Elwynn Forest"]

/om capture prints the map ID and art size in chat. The script writes
Media/Lines/<mapID>.tga, adds the zone to LineMaps.lua and saves a preview
in tools/preview/.
"""
import argparse
import os
import re
import sys

import cv2
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

GOLD = (245, 205, 130)        # main lines (RGB)
GLOW = (255, 150, 50)         # soft glow under the lines
WATER_LINE = (150, 205, 255)  # coasts, lakes, rivers
WATER_FILL = (60, 120, 200)


def crop_map(img, art_w, art_h):
    """The capture draws the art centred and as large as fits: cut it back out."""
    h, w = img.shape[:2]
    s = min(w / art_w, h / art_h)
    mw, mh = art_w * s, art_h * s
    x0, y0 = int(round((w - mw) / 2)), int(round((h - mh) / 2))
    crop = img[y0:y0 + int(round(mh)), x0:x0 + int(round(mw))]
    # sanity check: the margins must be black, or this is not a capture
    if x0 > 4 and img[:, : x0 - 2].mean() > 12:
        print("warning: left margin is not black; is this a /om capture screenshot?")
    return crop


def remove_small(mask, min_area):
    n, labels, stats, _ = cv2.connectedComponentsWithStats(mask, connectivity=8)
    keep = np.zeros(n, dtype=bool)
    keep[1:] = stats[1:, cv2.CC_STAT_AREA] >= min_area
    return (keep[labels] * 255).astype(np.uint8)


def make_lines(bgr):
    # flatten the painted texture into calm colour areas
    smooth = cv2.pyrMeanShiftFiltering(bgr, sp=12, sr=26)
    smooth = cv2.medianBlur(smooth, 5)

    # water: blue areas
    hsv = cv2.cvtColor(smooth, cv2.COLOR_BGR2HSV)
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    water = ((h >= 85) & (h <= 130) & (s >= 45) & (v >= 50)).astype(np.uint8) * 255
    k5 = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    water = cv2.morphologyEx(water, cv2.MORPH_OPEN, k5)
    water = cv2.morphologyEx(water, cv2.MORPH_CLOSE, k5)
    water = remove_small(water, 150)
    water_edge = cv2.morphologyEx(water, cv2.MORPH_GRADIENT, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)))

    # land: borders between colour areas (forest, fields, hills, roads, towns)
    lab = cv2.cvtColor(smooth, cv2.COLOR_BGR2LAB)
    edges = np.zeros(bgr.shape[:2], np.uint8)
    for ch, (lo, hi) in zip(cv2.split(lab), ((30, 80), (14, 40), (14, 40))):
        edges |= cv2.Canny(ch, lo, hi, L2gradient=True)
    # nothing inside the water; its outline is drawn on its own
    edges[cv2.dilate(water, k5) > 0] = 0
    edges = cv2.dilate(edges, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2, 2)))
    edges = remove_small(edges, 60)
    return edges, water, water_edge


def compose(size, edges, water, water_edge):
    w, h = size
    out = np.zeros((h, w, 4), np.float32)

    def layer(mask, rgb, alpha):
        a = (mask.astype(np.float32) / 255.0) * alpha
        for i in range(3):
            out[..., i] = out[..., i] * (1 - a) + rgb[i] * a
        out[..., 3] = out[..., 3] * (1 - a) + 255 * a

    layer(water, WATER_FILL, 0.28)
    lines = cv2.max(edges, water_edge)
    glow = cv2.GaussianBlur(cv2.dilate(lines, np.ones((3, 3), np.uint8)), (0, 0), 4)
    layer(glow, GLOW, 0.45)
    layer(edges, GOLD, 1.0)
    layer(water_edge, WATER_LINE, 1.0)
    return np.clip(out, 0, 255).astype(np.uint8)


def next_pow2(n):
    p = 1
    while p < n:
        p *= 2
    return p


def update_lua(map_id, file, u, v, name):
    path = os.path.join(ROOT, "LineMaps.lua")
    text = open(path, encoding="utf-8").read()
    entry = f'\t[{map_id}] = {{ file = "{file}", u = {u:.6f}, v = {v:.6f} }}, -- {name}\n'
    pattern = re.compile(rf"^\t\[{map_id}\] = .*\n", re.M)
    if pattern.search(text):
        text = pattern.sub(entry, text)
    else:
        text = text.replace("ns.lineMaps = {\n", "ns.lineMaps = {\n" + entry)
    open(path, "w", encoding="utf-8").write(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("screenshot")
    ap.add_argument("map_id", type=int)
    ap.add_argument("art_w", type=int)
    ap.add_argument("art_h", type=int)
    ap.add_argument("--name", default="")
    ap.add_argument("--width", type=int, default=1536, help="width of the line art in pixels")
    a = ap.parse_args()

    img = cv2.imread(a.screenshot, cv2.IMREAD_COLOR)
    if img is None:
        sys.exit("cannot read " + a.screenshot)
    crop = crop_map(img, a.art_w, a.art_h)
    W = a.width
    H = int(round(W * a.art_h / a.art_w))
    bgr = cv2.resize(crop, (W, H), interpolation=cv2.INTER_CUBIC)

    edges, water, water_edge = make_lines(bgr)
    rgba = compose((W, H), edges, water, water_edge)

    # WoW wants power-of-two textures: put the art top-left on a larger canvas
    TW, TH = next_pow2(W), next_pow2(H)
    canvas = np.zeros((TH, TW, 4), np.uint8)
    canvas[:H, :W] = rgba
    os.makedirs(os.path.join(ROOT, "Media", "Lines"), exist_ok=True)
    out_path = os.path.join(ROOT, "Media", "Lines", f"{a.map_id}.tga")
    Image.fromarray(canvas, "RGBA").save(out_path)  # uncompressed 32-bit TGA
    update_lua(a.map_id, str(a.map_id), W / TW, H / TH, a.name)

    # preview: the lines over a dark, faded copy of the map, and on black
    os.makedirs(os.path.join(ROOT, "tools", "preview"), exist_ok=True)
    base = cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB).astype(np.float32) * 0.25 + np.array([8, 14, 24], np.float32)
    al = rgba[..., 3:4].astype(np.float32) / 255
    over = base * (1 - al) + rgba[..., :3].astype(np.float32) * al
    dark = np.full_like(base, (10, 16, 28)) * (1 - al) + rgba[..., :3].astype(np.float32) * al
    both = np.concatenate([cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB).astype(np.float32), over, dark], axis=1)
    prev = os.path.join(ROOT, "tools", "preview", f"{a.map_id}.png")
    Image.fromarray(np.clip(both, 0, 255).astype(np.uint8)).resize((both.shape[1] // 2, both.shape[0] // 2), Image.LANCZOS).save(prev)
    print(f"wrote {out_path} ({TW}x{TH}), preview {prev}")


if __name__ == "__main__":
    main()
