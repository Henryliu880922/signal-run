"""做遊戲用的貼圖。來源照片都是 OpenGameArt 的 CC0 素材，其他用程式畫。
用法：python3 make_textures.py <解開的素材資料夾> <專案的 assets/textures>"""
import sys, glob, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance, ImageChops, ImageFont

SRC, OUT = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(20261226)

def find(name):
    return sorted(glob.glob(f"{SRC}/**/{name}", recursive=True))[0]

def photo(name, size=512):
    return Image.open(find(name)).convert("RGB").resize((size, size), Image.LANCZOS)

def arr(img): return np.asarray(img).astype(np.float32) / 255
def img(a): return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))

def flat(a, sigma=60):
    """去掉大範圍的明暗差，重複鋪的時候比較看不出格子。"""
    h, w = a.shape[:2]
    big = Image.fromarray((np.tile(a, (3, 3, 1)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(sigma))
    low = arr(big)[h:2*h, w:2*w]
    return a - low + low.mean((0, 1))

def tone(a, mean, sat=1.0, contrast=1.0):
    gray = a.mean(2, keepdims=True)
    a = gray + (a - gray) * sat
    a = (a - a.mean((0, 1))) * contrast
    return a + np.array(mean)

def save(a, name, q=90):
    (a if isinstance(a, Image.Image) else img(a)).convert("RGB").save(f"{OUT}/{name}.jpg", quality=q)

def normal(a, strength):
    h = a.mean(2) if a.ndim == 3 else a
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.stack([-dx, dy, np.ones_like(h)], 2)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5

def noise(w, h, cells, octaves=4):
    """可以無縫重複的雲狀雜訊，0 到 1。"""
    total = np.zeros((h, w), np.float32); amp = 1.0; s = 0.0
    for o in range(octaves):
        c = cells * 2 ** o
        g = rng.random((c, c)).astype(np.float32)
        ys = np.arange(h) / h * c; xs = np.arange(w) / w * c
        y0 = ys.astype(int); x0 = xs.astype(int)
        fy = (ys - y0)[:, None]; fx = (xs - x0)[None, :]
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0 % c][:, x0 % c]; b = g[y0 % c][:, (x0 + 1) % c]
        d = g[(y0 + 1) % c][:, x0 % c]; e = g[(y0 + 1) % c][:, (x0 + 1) % c]
        total += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (d * (1 - fx) + e * fx) * fy)
        s += amp; amp *= 0.5
    return total / s

# ---- 地面 ----
def ground():
    ballast = tone(flat(arr(photo("Photoreal_Stone_05-512x512.png"))), (0.40, 0.375, 0.35), 0.35, 1.15)
    save(ballast, "ballast"); save(normal(ballast, 3.0), "ballast_n")
    a = arr(photo("Photoreal_Grass_08-512x512.png")); b = arr(photo("Grass_01.png"))
    m = np.clip(noise(512, 512, 4)[:, :, None] * 2.4 - 0.7, 0, 1)
    grass = tone(flat(a), (0.31, 0.35, 0.19), 1.0, 0.95) * m + tone(flat(b), (0.25, 0.34, 0.15), 0.8, 1.0) * (1 - m)
    save(grass, "grass")
    concrete = tone(flat(arr(Image.open(find("ground/0.png")).convert("RGB").resize((512, 512)))), (0.62, 0.61, 0.585), 0.6, 0.75)
    save(concrete, "concrete"); save(normal(concrete, 2.0), "concrete_n")
    asphalt = tone(flat(arr(photo("Photoreal_Concrete_07-512x512.png"))), (0.27, 0.27, 0.28), 0.3, 0.6)
    save(asphalt, "asphalt")
    tactile = arr(photo("Photoreal_Tile_06-512x512.png")); g = tactile.mean(2, keepdims=True)
    save(np.clip(g * 1.35, 0, 1.1) * np.array([0.93, 0.70, 0.13]), "tactile"); save(normal(tactile, 3.0), "tactile_n")
    save(tone(flat(arr(photo("Photoreal_Metal_06-512x512.png"))), (0.33, 0.235, 0.175), 0.7, 0.7), "rust")
    # 給金屬和塗漆表面用的淡淡污痕，乘在原本的顏色上。
    grime = 0.93 + (noise(512, 512, 5, 5) - 0.5) * 0.16 + (rng.random((512, 512)) - 0.5) * 0.035
    save(np.repeat(grime[:, :, None], 3, 2), "grime")
    fabric = 0.86 + 0.09 * np.sin(np.arange(512) * np.pi / 4)[None, :] * np.sin(np.arange(512) * np.pi / 4)[:, None] + (rng.random((512, 512)) - 0.5) * 0.12
    save(np.repeat(fabric[:, :, None], 3, 2), "fabric")
    save(np.repeat(noise(512, 512, 4, 6)[:, :, None], 3, 2), "clouds", 95)

# ---- 建築外牆：每張 4 格寬、4 層高，最下面是地面 ----
S = 1024; CELL = S // 4
def glass(w, h, tint, i):
    """窗玻璃：上亮下暗的天空倒影，加上窗簾。"""
    y = np.linspace(0, 1, h)[:, None, None]
    base = np.array(tint) * (1.25 - 0.7 * y) * np.ones((h, w, 3))
    x = np.linspace(0, 1, w)[None, :, None]
    base += 0.10 * (np.abs(x + y * 0.5 - rng.random() * 1.4) < 0.12)
    curtain = rng.random()
    if curtain < 0.62:
        c = np.array([0.72, 0.70, 0.64]) * rng.uniform(0.6, 0.95)
        folds = 0.9 + 0.1 * np.sin(np.arange(w) * 0.55)[None, :, None]
        cover = (x < rng.uniform(0.2, 1.0)) if curtain < 0.45 else ((x < 0.22) | (x > 0.78))
        base = np.where(cover, base * 0.35 + c * folds * 0.62, base)
    return img(base)

class Facade:
    def __init__(self, wall):
        self.day = wall.convert("RGB").resize((S, S)); self.lit = Image.new("RGB", (S, S)); self.d = ImageDraw.Draw(self.day); self.i = 0
    def shade(self, box, dark, blur=6):
        layer = Image.new("L", (S, S), 0); ImageDraw.Draw(layer).rectangle(box, fill=int(dark * 255))
        self.day.paste((18, 20, 24), (0, 0), layer.filter(ImageFilter.GaussianBlur(blur))); self.d = ImageDraw.Draw(self.day)
    def window(self, x, y, w, h, frame=(205, 208, 210), panes=2, tint=(0.24, 0.30, 0.36), chance=0.4, sill=True):
        self.shade((x - 5, y - 4, x + w + 6, y + h + 9), 0.45)
        self.d.rectangle((x - 5, y - 5, x + w + 5, y + h + 5), fill=frame)
        self.day.paste(glass(w, h, tint, self.i), (x, y)); self.i += 1
        if rng.random() < chance:
            warm = (255, 214, 150) if rng.random() < 0.7 else (225, 238, 255)
            g = np.linspace(1.0, 0.62, h)[:, None, None] * np.array(warm) / 255 * rng.uniform(0.6, 1.0)
            f = 0.9 + 0.1 * np.sin(np.arange(w) * 0.4)[None, :, None]
            self.lit.paste(img(np.repeat(g, w, 1) * f), (x, y))
        ld = ImageDraw.Draw(self.lit)
        for k in range(1, panes):
            px = x + w * k // panes
            self.d.rectangle((px - 2, y, px + 2, y + h), fill=frame); ld.rectangle((px - 2, y, px + 2, y + h), fill=0)
        self.d.line((x, y + 1, x + w, y + 1), fill=(40, 44, 50), width=3)
        if sill: self.d.rectangle((x - 9, y + h + 5, x + w + 9, y + h + 11), fill=tuple(int(c * 0.9) for c in frame))
    def ac(self, x, y):
        self.shade((x - 3, y, x + 50, y + 42), 0.4); self.d.rectangle((x, y, x + 46, y + 34), fill=(214, 214, 206)); self.d.ellipse((x + 5, y + 4, x + 31, y + 30), fill=(120, 124, 126)); self.d.ellipse((x + 14, y + 13, x + 22, y + 21), fill=(190, 190, 186))
    def stains(self, amount):
        a = arr(self.day); n = noise(S, S, 3, 3); cols = noise(S, 8, 40, 2).mean(0) if False else np.repeat(rng.random(128), 8)
        cols = np.convolve(np.concatenate([cols, cols, cols]), np.ones(9) / 9, "same")[S:2 * S]
        streak = np.clip(cols - 0.55, 0, 1)[None, :] * n
        self.day = img(a * (1 - amount * (streak[:, :, None] * 2.2 + (n[:, :, None] - 0.5) * 0.5))); self.d = ImageDraw.Draw(self.day)
    def write(self, name):
        save(self.day, name); self.lit.resize((512, 512), Image.LANCZOS).save(f"{OUT}/{name}_lit.jpg", quality=88)

def tiled_wall(color, tw, th, contrast=0.05, grout=0.8):
    a = np.ones((S, S, 3), np.float32) * np.array(color); rows = S // th; cols = S // tw
    t = 1 + (rng.random((rows + 1, cols + 1)) - 0.5) * contrast * 2
    ys, xs = np.mgrid[0:S, 0:S]; shift = (ys // th % 2) * (tw // 2)
    a *= t[ys // th, ((xs + shift) % S) // tw][:, :, None]
    joint = (ys % th == 0) | ((xs + shift) % tw == 0); a[joint] *= grout
    return img(a * (0.94 + 0.12 * noise(S, S, 6, 4)[:, :, None]))

def plain_wall(color, contrast=1.0):
    p = arr(photo("ground/0.png" if False else "wall1.jpg", S)); p = flat(p, 90)
    return img(tone(p, color, 0.3, 0.45 * contrast))

def facades():
    f = Facade(tiled_wall((0.70, 0.61, 0.50), 32, 12))          # 公寓：陽台
    for r in range(4):
        y = r * CELL
        f.shade((0, y + 26, S, y + 175), 0.30, 10)
        for c in range(4):
            x = c * CELL
            f.window(x + 34, y + 44, 124, 150, panes=2, chance=0.5, sill=False)
            f.window(x + 182, y + 70, 44, 80, panes=1, chance=0.3, sill=False)
            f.d.rectangle((x - 4, y + 18, x + 4, y + 224), fill=(196, 184, 166))
        f.d.rectangle((0, y + 8, S, y + 24), fill=(206, 198, 184)); f.d.rectangle((0, y + 24, S, y + 27), fill=(120, 112, 102))
        for c in range(4):                                       # 陽台欄杆擋住窗戶下半
            x = c * CELL
            f.d.rectangle((x + 6, y + 142, x + CELL - 6, y + 214), fill=(188, 178, 162)); f.d.rectangle((x + 6, y + 136, x + CELL - 6, y + 142), fill=(150, 152, 154))
            for k in range(x + 16, x + CELL - 8, 10): f.d.line((k, y + 146, k, y + 210), fill=(170, 160, 145), width=2)
            ImageDraw.Draw(f.lit).rectangle((x + 6, y + 136, x + CELL - 6, y + 214), fill=0)
            if rng.random() < 0.55:
                for k in range(rng.integers(2, 5)):
                    cx = x + 40 + k * 26; col = tuple(int(v) for v in rng.choice([[235, 235, 230], [90, 120, 160], [180, 80, 80], [60, 66, 76], [220, 200, 150]])); f.d.rectangle((cx, y + 98, cx + 19, y + 132), fill=col)
        f.d.rectangle((0, y + 214, S, y + 226), fill=(206, 198, 184)); f.shade((0, y + 227, S, y + 240), 0.4)
    f.stains(0.25); f.write("facade_flat")
    f = Facade(plain_wall((0.66, 0.67, 0.68)))                    # 辦公大樓：橫條窗
    for r in range(4):
        y = r * CELL
        for c in range(4):
            x = c * CELL; f.window(x + 8, y + 58, CELL - 16, 136, (92, 98, 106), 3, (0.20, 0.29, 0.37), 0.55, False)
        f.d.rectangle((0, y + 206, S, y + 209), fill=(140, 142, 145)); f.d.rectangle((0, y + 44, S, y + 46), fill=(140, 142, 145))
    f.stains(0.16); f.write("facade_office")
    f = Facade(plain_wall((0.60, 0.57, 0.52), 1.5))               # 老大樓：方窗和冷氣
    for r in range(4):
        y = r * CELL
        for c in range(4):
            x = c * CELL; f.window(x + 52, y + 62, 140, 116, (150, 152, 150), 2, chance=0.38)
            if rng.random() < 0.5: f.ac(x + 200, y + 150)
        f.d.line((0, y + 250, S, y + 250), fill=(120, 114, 105), width=3)
    for c in (1, 3): f.d.rectangle((c * CELL + 14, 0, c * CELL + 22, S), fill=(140, 136, 128))
    f.stains(0.55); f.write("facade_old")
    for name, color, step in (("facade_house", (0.80, 0.76, 0.67), 16), ("facade_house_b", (0.50, 0.46, 0.43), 22)):   # 住宅：橫條外牆
        a = np.ones((S, S, 3), np.float32) * np.array(color); ys = np.arange(S) % step
        a *= np.where(ys == 0, 0.72, 1 - 0.07 * ys / step)[:, None, None]
        f = Facade(img(a * (0.93 + 0.14 * noise(S, S, 7, 4)[:, :, None])))
        for r in range(4):
            y = r * CELL
            for c in range(4):
                x = c * CELL; kind = (c + r * 3) % 4
                if kind == 0: f.window(x + 40, y + 66, 170, 134, (225, 225, 220) if name[-1] == "e" else (70, 66, 62), 2, chance=0.5)
                elif kind == 1: f.window(x + 88, y + 78, 80, 84, (225, 225, 220) if name[-1] == "e" else (70, 66, 62), 1, chance=0.35)
                elif kind == 2: f.window(x + 50, y + 72, 130, 100, (225, 225, 220) if name[-1] == "e" else (70, 66, 62), 2, chance=0.45); f.ac(x + 196, y + 180)
            f.d.rectangle((0, y + 246, S, y + 251), fill=tuple(int(v * 200) for v in color))
        f.stains(0.22); f.write(name)
    # 屋瓦：每張 2 公尺見方
    a = np.zeros((512, 512, 3), np.float32); ys, xs = np.mgrid[0:512, 0:512]
    u = (xs % 64) / 64; v = (ys % 64) / 64
    shade = 0.62 + 0.38 * np.sin(np.pi * u) - 0.30 * (v < 0.10) + 0.10 * v
    t = 1 + (rng.random((8, 8)) - 0.5) * 0.18; shade *= t[ys // 64, xs // 64]
    save(np.repeat(shade[:, :, None], 3, 2) * (0.9 + 0.2 * noise(512, 512, 5)[:, :, None]) * 0.78, "roof_tile")

# ---- 樹：四棵並排，透明背景 ----
def cut(name, h):
    s = Image.open(find(name)).convert("RGBA"); s = s.crop(s.getbbox()); return s.resize((max(1, int(s.width * h / s.height)), h), Image.LANCZOS)

def broadleaf(leaves, shape, tint, W=512, H=512):
    tree = Image.new("RGBA", (W, H)); d = ImageDraw.Draw(tree)
    bark = arr(photo("Photoreal_Trees_07-512x512.png")) * np.array([0.42, 0.37, 0.32])
    def limb(x0, y0, x1, y1, w0, w1):
        for t in np.linspace(0, 1, 60):
            x = x0 + (x1 - x0) * t; y = y0 + (y1 - y0) * t; w = w0 + (w1 - w0) * t
            for k in range(int(-w), int(w) + 1):
                px, py = int(x + k), int(y)
                c = bark[py % 512, (px * 3) % 512] * (1.05 - 0.45 * (k / max(w, 1) * 0.5 + 0.5)); d.rectangle((px, py, px + 1, py + 5), fill=tuple(int(max(0, min(1, v)) * 255) for v in c) + (255,))
    limb(W / 2, H - 2, W / 2, H * 0.45, 13, 7)
    for a in (-0.9, -0.45, 0.5, 0.95): limb(W / 2, H * 0.62, W / 2 + a * W * 0.3, H * 0.33, 6, 2)
    pts = []
    while len(pts) < 620:
        x, y = rng.uniform(-1, 1, 2)
        if shape(x, y): pts.append((x, y))
    pts.sort(key=lambda p: -p[1] + rng.uniform(-0.5, 0.5))
    for i, (x, y) in enumerate(pts):
        s = leaves[rng.integers(len(leaves))].rotate(rng.uniform(-70, 70) - x * 40, expand=True, resample=Image.BICUBIC)
        depth = i / len(pts)
        light = (0.45 + 0.75 * depth) * (1.05 - 0.38 * y) * (1 - 0.10 * x) * rng.uniform(0.85, 1.12)
        a = np.asarray(s).astype(np.float32); a[:, :, :3] = np.clip(a[:, :, :3] * np.array(tint) * light, 0, 255)
        s = Image.fromarray(a.astype(np.uint8), "RGBA")
        tree.alpha_composite(s, (int(np.clip(W / 2 + x * W * 0.40 - s.width / 2, 0, W - s.width)), int(np.clip(H * 0.37 + y * H * 0.31 - s.height / 2, 0, H - s.height))))
    return tree

def trees():
    a = [cut("plant_20.png", 58), cut("plant_47.png", 54), cut("plant_21.png", 46)]; b = [cut("plant_28.png", 64), cut("plant_20.png", 60), cut("plant_13.png", 66)]
    round_ = lambda x, y: x * x + y * y < 0.80 + 0.26 * np.sin(3 * np.arctan2(y, x) + 1) + 0.12 * np.sin(7 * np.arctan2(y, x))
    tall = lambda x, y: ((x + 0.08 * np.sin(6 * y)) / (0.62 + 0.18 * y)) ** 2 + y * y < 0.92 + 0.16 * np.sin(8 * np.arctan2(y, x))
    sheet = Image.new("RGBA", (2048, 512))
    sheet.paste(broadleaf(a, round_, (1.20, 1.28, 1.35)), (0, 0)); sheet.paste(broadleaf(b, tall, (1.02, 1.22, 1.15)), (512, 0))
    src = Image.open(find("tree_collection_1K.png")).convert("RGBA")
    for i, box in enumerate([(2740, 0, 3140, 1024), (2460, 0, 2730, 1024)]):
        t = src.crop(box); t = t.crop(t.getbbox()); t = t.resize((int(t.width * 508 / t.height), 508), Image.LANCZOS)
        v = np.asarray(t).astype(np.float32); v[:, :, :3] = np.clip(v[:, :, :3] * np.array([1.55, 1.75, 1.35]) + 6, 0, 255)
        t = Image.fromarray(v.astype(np.uint8), "RGBA"); sheet.paste(t, (1024 + i * 512 + (512 - t.width) // 2, 4))
    bleed(sheet).save(f"{OUT}/trees.png")
    g = Image.new("RGBA", (512, 256))
    for i, n in enumerate(("plant_36.png", "plant_37.png")):
        t = cut(n, 250); t = t.resize((min(250, t.width * (2 if i else 1)), 250)); v = np.asarray(t).astype(np.float32); v[:, :, :3] = np.clip(v[:, :, :3] * np.array([0.9, 1.12, 0.7]), 0, 255); t = Image.fromarray(v.astype(np.uint8), "RGBA"); g.paste(t, (i * 256 + (256 - t.width) // 2, 6))
    bleed(g).save(f"{OUT}/weeds.png")

def bleed(im):
    """把邊緣的顏色往透明處延伸，縮小時才不會有白邊或黑邊。"""
    a = np.asarray(im).astype(np.float32); alpha = a[:, :, 3:] / 255; rgb = a[:, :, :3] * alpha
    out = a[:, :, :3].copy(); mask = alpha[:, :, 0] > 0.5
    for r in (2, 6, 16, 40):
        w = arr(Image.fromarray((alpha[:, :, 0] * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)))
        c = np.stack([np.asarray(Image.fromarray(rgb[:, :, k].astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))) for k in range(3)], 2)
        todo = ~mask & (w > 0.02); out[todo] = (c / np.maximum(w, 0.02)[:, :, None])[todo]; mask |= todo
    out[~mask] = (50, 60, 35)
    return Image.fromarray(np.dstack([np.clip(out, 0, 255), a[:, :, 3]]).astype(np.uint8), "RGBA")

# ---- 列車側面：20 公尺長、2.9 公尺高 ----
def train():
    W, H = 4096, 594; px = W / 20.0
    X = lambda m: int(m * px); Y = lambda m: int((2.9 - m) * px)
    y = np.linspace(0, 1, H)[:, None, None]
    a = np.array([0.90, 0.90, 0.87]) * (1.02 - 0.10 * y) * np.ones((H, W, 3))
    a *= (0.965 + 0.06 * noise(W, H, 6, 4))[:, :, None]
    im = img(a); lit = Image.new("RGB", (W, H)); d = ImageDraw.Draw(im); L = ImageDraw.Draw(lit)
    green, dark = (30, 122, 110), (20, 84, 78)
    d.rectangle((0, Y(0.78), W, Y(0.50)), fill=green); d.rectangle((0, Y(0.47), W, Y(0.43)), fill=dark); d.rectangle((0, Y(2.62), W, Y(2.52)), fill=green)
    def pane(x0, x1, y0, y1, r=12):
        d.rounded_rectangle((X(x0) - 7, Y(y1) - 7, X(x1) + 7, Y(y0) + 7), r + 5, fill=(70, 76, 80))
        w, h = X(x1) - X(x0), Y(y0) - Y(y1); v = np.linspace(0, 1, h)[:, None, None]; u = np.linspace(0, 1, w)[None, :, None]
        g = np.array([0.20, 0.26, 0.31]) * (1.7 - 1.25 * v) * np.ones((h, w, 3)); g += 0.13 * (np.abs(u * w / h - v * 0.6 - 0.45) < 0.16) + 0.06 * (np.abs(u * w / h - v * 0.6 - 0.85) < 0.05)
        m = Image.new("L", (w, h)); ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), r, fill=255); im.paste(img(g), (X(x0), Y(y1)), m)
        warm = np.array([1.0, 0.95, 0.82]) * (0.95 - 0.35 * v) * np.ones((h, w, 3)); lit.paste(img(warm), (X(x0), Y(y1)), m)
        for k in range(max(1, int((x1 - x0) / 0.55))):
            if rng.random() < 0.5:
                cx = X(x0) + int(rng.uniform(0.1, 0.9) * w); s = int(px * 0.13); L.ellipse((cx - s // 2, Y(y0) - int(h * .52), cx + s // 2, Y(y0) - int(h * .52) + s), fill=(70, 58, 50)); L.rectangle((cx - s, Y(y0) - int(h * .52) + s, cx + s, Y(y0)), fill=(60, 60, 70))
    doors = (4.0, 10.0, 16.0)
    for a0, a1 in ((0.75, 3.05), (4.95, 9.05), (10.95, 15.05), (16.95, 19.25)):
        n = 2 if a1 - a0 > 3 else 1; w = (a1 - a0) / n
        for k in range(n): pane(a0 + k * w + 0.05, a0 + (k + 1) * w - 0.05, 1.05, 2.05)
    for c in doors:
        d.rectangle((X(c - 0.68), Y(2.38), X(c + 0.68), Y(0.06)), outline=(60, 64, 66), width=5)
        for s in (-1, 1):
            x0, x1 = sorted((c, c + s * 0.65)); d.rectangle((X(x0) + 3, Y(2.34), X(x1) - 3, Y(0.08)), fill=(203, 208, 208)); d.rectangle((X(x0) + 3, Y(0.78), X(x1) - 3, Y(0.50)), fill=green); pane(x0 + 0.12, x1 - 0.12, 1.02, 2.05, 16)
        d.line((X(c), Y(2.36), X(c), Y(0.06)), fill=(40, 42, 44), width=5); d.rectangle((X(c + 0.78), Y(1.5), X(c + 0.86), Y(1.38)), fill=(170, 60, 50))
    for m in np.arange(0.35, 20, 1.62): d.line((X(m), Y(0.42), X(m), Y(0.0)), fill=(168, 170, 166), width=2)
    small = ImageFont.truetype(f"{OUT}/../fonts/NotoSansTC-Medium.ttf", 36)
    d.rectangle((X(17.2), Y(2.44), X(18.4), Y(2.22)), fill=(24, 26, 28)); d.text((X(17.62), Y(2.50)), "普通", fill=(255, 170, 60), font=small); L.text((X(17.62), Y(2.50)), "普通", fill=(255, 170, 60), font=small)
    d.text((X(1.0), Y(0.38)), "SR 1201", fill=(70, 78, 80), font=ImageFont.load_default(40))
    a = arr(im); dirt = np.clip((y - 0.72) / 0.28, 0, 1) * 0.30 * noise(W, H, 8, 4)[:, :, None] * 2; a = a * (1 - dirt) + np.array([0.33, 0.29, 0.25]) * dirt
    a[:14] *= 0.86
    save(img(a).resize((2048, 297 // 1), Image.LANCZOS).resize((2048, 256), Image.LANCZOS), "train_side", 93); lit.resize((2048, 256), Image.LANCZOS).save(f"{OUT}/train_side_lit.jpg", quality=88)
    # 車頭：2.8 公尺寬、2.9 公尺高
    W, H = 1024, 1060; k = W / 2.8; X = lambda m: int((m + 1.4) * k); Y = lambda m: int((2.9 - m) * k)
    a = np.array([0.90, 0.90, 0.87]) * (0.97 + 0.05 * noise(W, H, 5, 4))[:, :, None]; im = img(a); lit = Image.new("RGB", (W, H)); d = ImageDraw.Draw(im); L = ImageDraw.Draw(lit)
    d.rectangle((0, Y(0.78), W, Y(0.50)), fill=green)
    d.rounded_rectangle((X(-1.22), Y(2.62), X(1.22), Y(0.98)), 60, fill=(24, 27, 31))
    for x0, x1 in ((-1.12, -0.36), (-0.27, 0.27), (0.36, 1.12)):
        w, h = X(x1) - X(x0), Y(1.12) - Y(2.18); v = np.linspace(0, 1, h)[:, None, None]; u = np.linspace(0, 1, w)[None, :, None]
        g = np.array([0.20, 0.27, 0.33]) * (1.9 - 1.5 * v) * np.ones((h, w, 3)) + 0.12 * (np.abs(u - v * 0.5 - 0.2) < 0.12); im.paste(img(g), (X(x0), Y(2.18))); L.rectangle((X(x0), Y(2.18), X(x1), Y(1.12)), fill=(46, 44, 38))
    f = ImageFont.truetype(f"{OUT}/../fonts/NotoSansTC-Medium.ttf", 92)
    for q in (d, L): q.text((X(0), Y(2.40)), "普通", fill=(255, 168, 60), font=f, anchor="mm")
    d.line((X(-0.32), Y(2.2), X(-0.32), Y(0.05)), fill=(120, 124, 124), width=4); d.line((X(0.32), Y(2.2), X(0.32), Y(0.05)), fill=(120, 124, 124), width=4)
    for s in (-1, 1):
        d.rounded_rectangle((X(s * 0.98 - 0.26), Y(0.92), X(s * 0.98 + 0.26), Y(0.80) + 20), 14, fill=(40, 43, 47)); d.line((X(s * 0.55), Y(1.02), X(s * 0.75), Y(1.6)), fill=(15, 15, 17), width=7)
    save(im.resize((512, 512), Image.LANCZOS), "train_front", 93); lit.resize((512, 512), Image.LANCZOS).save(f"{OUT}/train_front_lit.jpg", quality=90)
    # 販賣機
    v = Image.new("RGB", (256, 480), (212, 40, 44)); q = ImageDraw.Draw(v); q.rounded_rectangle((16, 20, 240, 300), 8, fill=(240, 246, 250))
    for r in range(3):
        for c in range(7):
            col = tuple(int(t) for t in rng.integers(40, 235, 3)); x = 26 + c * 30; yy = 34 + r * 86; q.rounded_rectangle((x, yy, x + 21, yy + 56), 6, fill=col); q.rectangle((x + 2, yy + 20, x + 19, yy + 36), fill=(245, 245, 245)); q.rectangle((x, yy + 62, x + 21, yy + 70), fill=(60, 90, 200))
    q.rectangle((30, 390, 226, 440), fill=(30, 30, 34)); q.rectangle((190, 316, 226, 372), fill=(60, 62, 66)); q.text((40, 322), "DRINK", fill=(255, 255, 255), font=ImageFont.load_default(44)); v.save(f"{OUT}/vending.jpg", quality=90)

ground(); facades(); trees(); train()
