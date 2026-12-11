"""يجمع طبقات الشخصية (من character.py --render) في أطالس WebP صغيرة + JSON.

  bvenv/bin/python tools/blender/pack_character.py --raw build/char/raw --out assets/characters
  bvenv/bin/python tools/blender/pack_character.py --raw build/char/raw --compose write0 --hair long --outfit hoodie

كل طبقة (skin، hairF_long، outfit_tee...) لها ملف واحد فيه كل إطاراتها مقصوصة
على حدود المحتوى، والـ JSON يقول وين كل إطار بالملف ووين ينحط بالخلية.
"""

import argparse
import json
import os

from PIL import Image

ap = argparse.ArgumentParser()
ap.add_argument("--raw", required=True)
ap.add_argument("--out", default="")
ap.add_argument("--compose", default="")
ap.add_argument("--hair", default="short")
ap.add_argument("--outfit", default="tee")
ap.add_argument("--beard", action="store_true")
ap.add_argument("--blink", action="store_true")
ap.add_argument("--manifest", default="manifest.json")
ap.add_argument("--quality", type=int, default=86)
ap.add_argument("--max-width", type=int, default=2048)
args = ap.parse_args()

man = json.load(open(os.path.join(args.raw, args.manifest)))

# ترتيب الرسم (نفس ترتيب التطبيق)
ORDER = ["shadow", "hairB", "skin", "legs", "eyes", "lids", "brows", "beard", "props", "outfit", "outfitFixed",
         "hairF", "cover", "coverFixed"]


TINTED = ("skin", "lids", "brows", "beard", "hairF_", "hairB_", "cover_", "outfit_")


def is_tinted(ln):
    return ln.startswith(TINTED)


GAIN = {}


def gain_for(ln):
    """الطبقات الملوّنة تنرسم رمادي غامق (عشان التظليل)، فنفتحها لين أفتح نقطة ~245."""
    if ln not in GAIN:
        vals = []
        for fr, info in man["frames"].items():
            if ln in info["layers"]:
                im = Image.open(os.path.join(args.raw, fr, ln + ".png")).convert("RGBA")
                lum = im.convert("L")
                a = im.split()[3]
                vals += [l for l, al in zip(lum.getdata(), a.getdata()) if al > 250]
        vals.sort()
        p = vals[int(len(vals) * 0.97)] if vals else 255
        GAIN[ln] = min(3.0, 245 / max(1, p))
    return GAIN[ln]


def load(fr, ln):
    im = Image.open(os.path.join(args.raw, fr, ln + ".png")).convert("RGBA")
    if is_tinted(ln):
        g = gain_for(ln)
        ch = im.split()
        rgb = [c.point(lambda v: min(255, int(v * g))) for c in ch[:3]]
        im = Image.merge("RGBA", (*rgb, ch[3]))
    if ln == "shadow":
        ch = im.split()
        im = Image.merge("RGBA", (*ch[:3], ch[3].point(lambda v: int(v * 0.7))))
    return im


def mul(im, hexcol):
    if not hexcol:
        return im
    r, g, b = (int(hexcol[i:i + 2], 16) for i in (0, 2, 4))
    ch = im.split()
    rgb = [c.point(lambda v, k=k: v * k // 255) for c, k in zip(ch[:3], (r, g, b))]
    return Image.merge("RGBA", (*rgb, ch[3]))


if args.compose:
    fr = args.compose
    d = os.path.join(args.raw, fr)
    w, h = man["cell"][0] * man["pxPerUnit"], man["cell"][1] * man["pxPerUnit"]
    out = Image.new("RGBA", (w, h), (60, 52, 46, 255))
    cover = args.hair in ("cap", "hijab", "ghutra")
    tints = {"skin": "d7a27b", "lids": "d7a27b", "brows": "3b2619", "beard": "3b2619", "hairF": "3b2619",
             "hairB": "3b2619", "outfit": "4a6fa8", "cover": {"cap": "8a2f2f", "hijab": "34507c"}.get(args.hair)}
    for key in ORDER:
        if key == "lids" and not args.blink:
            continue
        name = key
        if key in ("hairB", "hairF", "cover", "coverFixed"):
            name = f"{key}_{args.hair}"
        if key in ("outfit", "outfitFixed"):
            name = f"{key}_{args.outfit}"
        if key == "beard" and not args.beard:
            continue
        p = os.path.join(d, name + ".png")
        if not os.path.exists(p):
            continue
        im = mul(load(fr, name), tints.get(key))
        out.alpha_composite(im)
    o = os.path.join(args.raw, f"compose_{fr}_{args.hair}_{args.outfit}.png")
    out.save(o)
    print(o)
    raise SystemExit

# ── التجميع ──
os.makedirs(args.out, exist_ok=True)
layers = {}
for fr, info in man["frames"].items():
    for ln in info["layers"]:
        layers.setdefault(ln, []).append(fr)

meta = {"cell": man["cell"], "origin": man["origin"], "pxPerUnit": man["pxPerUnit"],
        "frames": {fr: {"table": info["table"]} for fr, info in man["frames"].items()}, "layers": {}}
total = 0
for ln, frames in sorted(layers.items()):
    crops = []
    for fr in frames:
        im = load(fr, ln)
        a = im.split()[3].point(lambda v: 255 if v > 3 else 0)
        bb = a.getbbox()
        if not bb:
            continue
        x0, y0, x1, y1 = bb
        x0, y0 = max(0, x0 - 1), max(0, y0 - 1)
        x1, y1 = min(im.width, x1 + 1), min(im.height, y1 + 1)
        crops.append((fr, im.crop((x0, y0, x1, y1)), x0, y0))
    if not crops:
        continue
    # رصّ بسيط بالصفوف
    x = y = row_h = 0
    W = 0
    places = []
    for fr, c, dx, dy in crops:
        if x + c.width > args.max_width:
            x, y, row_h = 0, y + row_h + 1, 0
        places.append((fr, c, dx, dy, x, y))
        x += c.width + 1
        row_h = max(row_h, c.height)
        W = max(W, x)
    H = y + row_h
    atlas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rects = {}
    for fr, c, dx, dy, ax, ay in places:
        atlas.paste(c, (ax, ay))
        rects[fr] = [ax, ay, c.width, c.height, dx, dy]
    fn = f"{ln}.webp"
    path = os.path.join(args.out, fn)
    atlas.save(path, "WEBP", quality=args.quality, method=6, alpha_quality=90)
    total += os.path.getsize(path)
    meta["layers"][ln] = {"file": fn, "rects": rects}
    print(f"{ln:22s} {W}x{H}  {os.path.getsize(path) // 1024} KB")

with open(os.path.join(args.out, "characters.json"), "w") as f:
    json.dump(meta, f, separators=(",", ":"))
print("TOTAL", total // 1024, "KB")
