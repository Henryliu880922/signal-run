"""畫特急電車和地方電車的車身貼圖（通勤電車在 make_textures.py）。
用法：python3 make_trains.py <專案的 assets/textures>
窗和門的位置要和 scripts/world/train_look.gd 一致。圖的左邊是車頭方向，20 公尺寬、2.9 公尺高，最下面離軌道 0.9 公尺。"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = sys.argv[1]
rng = np.random.default_rng(20261227)
W, H = 4096, 594
PX = W / 20.0
AMBER = (255, 170, 60)


def cloud(w, h, cells):
    small = Image.fromarray((rng.random((cells, cells * max(1, w // h))) * 255).astype(np.uint8))
    return np.asarray(small.resize((w, h), Image.BICUBIC)).astype(np.float32) / 255


def to_image(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))


def body(w, h, color, cells=6):
    v = np.linspace(0, 1, h)[:, None, None]
    a = np.array(color) / 255 * (1.02 - 0.08 * v) * np.ones((h, w, 3))
    return a * (0.97 + 0.05 * cloud(w, h, cells))[:, :, None]


def font(size):
    return ImageFont.truetype(f"{OUT}/../fonts/NotoSansTC-Medium.ttf", size)


def bands(d, w, y_of, rows):
    for low, high, color in rows:
        d.rectangle((0, y_of(high), w, y_of(low)), fill=color)


def pane(im, lit, L, x0, x1, y0, y1, r, rim, people=True):
    """一扇窗，天黑時裡面會亮，看得到乘客的影子。"""
    ImageDraw.Draw(im).rounded_rectangle((x0 - 6, y0 - 6, x1 + 6, y1 + 6), r + 5, fill=rim)
    w, h = x1 - x0, y1 - y0
    v = np.linspace(0, 1, h)[:, None, None]
    u = np.linspace(0, 1, w)[None, :, None]
    g = np.array([0.19, 0.25, 0.30]) * (1.7 - 1.25 * v) * np.ones((h, w, 3))
    g = g + 0.12 * (np.abs(u * w / h - v * 0.6 - 0.45) < 0.16) + 0.05 * (np.abs(u * w / h - v * 0.6 - 0.85) < 0.05)
    m = Image.new("L", (w, h))
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), r, fill=255)
    im.paste(to_image(g), (x0, y0), m)
    lit.paste(to_image(np.array([1.0, 0.95, 0.82]) * (0.95 - 0.35 * v) * np.ones((h, w, 3))), (x0, y0), m)
    if people:
        for _ in range(max(1, int(w / PX / 0.55))):
            if rng.random() < 0.5:
                cx = x0 + int(rng.uniform(0.12, 0.88) * w)
                s = int(PX * 0.13)
                top = y1 - int(h * 0.52)
                L.ellipse((cx - s // 2, top, cx + s // 2, top + s), fill=(70, 58, 50))
                L.rectangle((cx - s, top + s, cx + s, y1), fill=(60, 60, 70))


def side(name, base, rows, door_color, door_rows, windows, doors, rim, sign, number):
    X = lambda z: int((z + 10.0) * PX)
    Y = lambda y: int((3.8 - y) * PX)
    im = to_image(body(W, H, base))
    lit = Image.new("RGB", (W, H))
    d, L = ImageDraw.Draw(im), ImageDraw.Draw(lit)
    bands(d, W, Y, rows)
    for z in np.arange(-9.65, 10, 1.62):
        d.line((X(z), Y(1.32), X(z), Y(0.9)), fill=tuple(int(c * 0.8) for c in rows[0][2]), width=2)
    for z0, z1 in windows:
        pane(im, lit, L, X(z0 + 0.05), X(z1 - 0.05), Y(2.95), Y(1.95), 12, rim)
    for z in doors:
        d.rectangle((X(z - 0.68), Y(3.28), X(z + 0.68), Y(0.96)), outline=(60, 64, 66), width=5)
        d.rectangle((X(z - 0.65), Y(3.24), X(z + 0.65), Y(0.98)), fill=door_color)
        for low, high, color in door_rows:
            d.rectangle((X(z - 0.65), Y(high), X(z + 0.65), Y(low)), fill=color)
        for way in (-1, 1):
            a, b = sorted((z, z + way * 0.65))
            pane(im, lit, L, X(a + 0.12), X(b - 0.12), Y(2.95), Y(1.92), 16, rim, False)
        d.line((X(z), Y(3.26), X(z), Y(0.96)), fill=(40, 42, 44), width=5)
    # 種別顯示和車號，離第一個車門不遠。
    z = doors[0] + 1.62 if len(doors) == 2 else 7.8
    box = (X(z - 0.62), Y(3.36), X(z + 0.62), Y(3.12))
    d.rectangle(box, fill=(20, 22, 26))
    for q in (d, L):
        q.text(((box[0] + box[2]) / 2, (box[1] + box[3]) / 2), sign, fill=AMBER, font=font(38), anchor="mm")
    d.text((X(-9.0), Y(1.24)), number, fill=tuple(int(c * 0.35 + 150) for c in rows[0][2]), font=font(34), anchor="lm")
    a = np.asarray(im).astype(np.float32) / 255
    v = np.linspace(0, 1, H)[:, None, None]
    dirt = np.clip((v - 0.76) / 0.24, 0, 1) * 0.4 * cloud(W, H, 8)[:, :, None]
    a = a * (1 - dirt) + np.array([0.33, 0.29, 0.25]) * dirt
    to_image(a).resize((2048, 256), Image.LANCZOS).save(f"{OUT}/{name}.jpg", quality=93)
    lit.resize((2048, 256), Image.LANCZOS).save(f"{OUT}/{name}_lit.jpg", quality=88)


def front(name, base, rows, panes, sign=None):
    w, h = 1024, 1060
    k = w / 2.8
    X = lambda x: int((x + 1.4) * k)
    Y = lambda y: int((3.8 - y) * k)
    im = to_image(body(w, h, base, 5))
    lit = Image.new("RGB", (w, h))
    d, L = ImageDraw.Draw(im), ImageDraw.Draw(lit)
    bands(d, w, Y, rows)
    for x, y, a, b in panes:
        box = (X(x), Y(y + b), X(x + a), Y(y))
        d.rounded_rectangle((box[0] - 16, box[1] - 16, box[2] + 16, box[3] + 16), 30, fill=(22, 24, 28))
        v = np.linspace(0, 1, box[3] - box[1])[:, None, None]
        im.paste(to_image(np.array([0.16, 0.22, 0.27]) * (1.7 - 1.3 * v) * np.ones((box[3] - box[1], box[2] - box[0], 3))), box[:2])
        L.rectangle(box, fill=(46, 44, 38))
    if sign:
        x, y, text = sign
        box = (X(x - 0.36), Y(y + 0.13), X(x + 0.36), Y(y - 0.13))
        d.rounded_rectangle(box, 10, fill=(18, 20, 24))
        for q in (d, L):
            q.text((X(x), Y(y)), text, fill=AMBER, font=font(74), anchor="mm")
    im.resize((512, 512), Image.LANCZOS).save(f"{OUT}/{name}.jpg", quality=93)
    lit.resize((512, 512), Image.LANCZOS).save(f"{OUT}/{name}_lit.jpg", quality=90)


IVORY, NAVY, SUNSET = (238, 235, 226), (30, 42, 74), (232, 116, 44)
rows = [(0.9, 1.34, NAVY), (1.38, 1.46, SUNSET), (1.84, 3.06, NAVY), (3.14, 3.19, SUNSET)]
side("train_side_express", IVORY, rows, IVORY, [(0.9, 1.34, NAVY), (1.38, 1.46, SUNSET)],
     [(-9.3, -7.2), (-4.4, -2.7), (-2.55, -0.85), (-0.7, 0.7), (0.85, 2.55), (2.7, 4.4), (7.2, 9.3)], (-5.5, 5.5), (16, 20, 34), "特急", "SR 2001")
front("train_front_express", IVORY, rows, [(-1.0, 2.12, 2.0, 0.86)])

CREAM, CLAY, DEEP = (240, 226, 192), (178, 82, 50), (120, 50, 32)
rows = [(0.9, 1.80, CLAY), (1.80, 1.84, DEEP), (3.10, 3.6, CLAY), (3.07, 3.10, DEEP)]
side("train_side_local", CREAM, rows, CREAM, rows,
     [(-9.1, -7.05), (-4.9, -3.5), (-3.3, -1.9), (-1.7, -0.1), (0.1, 1.7), (1.9, 3.3), (3.5, 4.9), (7.05, 9.1)], (-6.0, 6.0), (96, 62, 44), "普通", "SR 301")
front("train_front_local", CREAM, rows, [(-1.16, 2.08, 0.74, 0.86), (-0.27, 2.08, 0.54, 0.86), (0.42, 2.08, 0.74, 0.86)], (0, 3.24, "普通"))
