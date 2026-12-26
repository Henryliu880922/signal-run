"""畫車廂內和駕駛室的貼圖，全部用程式畫，廣告也是虛構的。
用法：python3 make_interior.py <專案的 assets/textures>"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = sys.argv[1]
FONT = f"{OUT}/../fonts/NotoSansTC-Medium.ttf"
from fontTools.ttLib import TTFont
KNOWN = TTFont(FONT).getBestCmap()
rng = np.random.default_rng(31)
F = lambda s: ImageFont.truetype(FONT, s)

def text(d, xy, s, size, fill, anchor="mm"):
    lost = [c for c in s if ord(c) not in KNOWN]
    if lost: print("字型裡沒有：", "".join(lost), "在", s)
    d.text(xy, s, font=F(size), fill=fill, anchor=anchor)

def noise(h, w, r):
    if r > 3:
        k = max(4, int(w / (r * 3))); m = Image.fromarray(np.tile(rng.random((k, k)), (3, 3)).astype(np.float32), "F").resize((3 * w, 3 * h), Image.BICUBIC)
        b = np.asarray(m)[h:2 * h, w:2 * w]; return (b - b.mean()) / b.std()
    a = np.tile(rng.random((h, w)), (3, 3)) if r > 3 else np.pad(rng.random((h, w)), 9, mode="wrap")
    m = Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)); b = np.asarray(m).astype(np.float32)
    b = b[h:2 * h, w:2 * w] if r > 3 else b[9:-9, 9:-9]
    return (b - b.mean()) / max(b.std(), 1e-3)

def save(a, name, q=92): Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(f"{OUT}/{name}", quality=q)
def bump(x, c, w): return np.exp(-((x - c) / w) ** 2)

# 地板：寬 2.72 公尺。中間走道淺、兩側深，靠座椅的地方有陰影。
N = 1024; x = (np.arange(N) / N * 2 - 1) * 1.36; X = x[None, :]
aisle = 1 / (1 + np.exp((np.abs(X) - 0.52) * 90))
a = (np.array([0.40, 0.44, 0.49]) * (1 - aisle)[:, :, None] + np.array([0.60, 0.59, 0.56]) * aisle[:, :, None]) * np.ones((N, N, 3))
chips = rng.random((N, N)); chips = np.asarray(Image.fromarray((chips * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(3))).astype(np.float32) / 255
a *= (1 + 0.20 * (chips > 0.68) - 0.22 * (chips < 0.32))[:, :, None]
a *= (1 + 0.035 * noise(N, N, 22) + 0.02 * noise(N, N, 1.2))[:, :, None]
a *= (1 - 0.62 / (1 + np.exp(-(np.abs(X) - 1.0) * 14)))[:, :, None]
a *= (1 - 0.45 * bump(np.abs(X), 0.52, 0.006))[:, :, None]
a[:3] *= 0.6; a[3:5] *= 1.1
im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im, "RGBA")
for _ in range(46):
    x0, y0 = rng.uniform(250, 774), rng.uniform(0, N); t = rng.uniform(0, 6.3); l = rng.uniform(8, 46)
    d.line((x0, y0, x0 + l * np.cos(t), y0 + l * np.sin(t)), fill=(30, 32, 36, int(rng.uniform(14, 50))), width=int(rng.integers(1, 4)))
im.save(f"{OUT}/in_floor.jpg", quality=92)

# 天花板：燈旁邊比較亮，兩側和接縫暗，中央是冷氣出風口。
a = np.ones((N, N, 3)) * np.array([0.80, 0.80, 0.78])
a *= (0.80 + 0.32 * bump(np.abs(X), 0.45, 0.22) - 0.30 / (1 + np.exp(-(np.abs(X) - 1.18) * 18)))[:, :, None]
a *= (1 + 0.012 * noise(N, N, 14))[:, :, None]
im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im)
px = lambda m: int((m / 1.36 + 1) / 2 * N)
for yy in (0, N // 2): d.line((0, yy + 1, N, yy + 1), fill=(120, 121, 119), width=3); d.line((0, yy + 4, N, yy + 4), fill=(225, 225, 222), width=2)
for s in (-1, 1): d.line((px(s * 0.98), 0, px(s * 0.98), N), fill=(140, 141, 139), width=3)
for k in range(2):
    y0 = 90 + k * 512; d.rounded_rectangle((px(-0.17), y0, px(0.17), y0 + 330), 10, fill=(176, 178, 177), outline=(130, 132, 131), width=2)
    for i in range(22): d.rectangle((px(-0.14), y0 + 14 + i * 14, px(0.14), y0 + 20 + i * 14), fill=(66, 69, 72))
    for sx in (-0.75, 0.75):
        for i in range(7):
            for j in range(7): d.ellipse((px(sx) - 27 + i * 9, y0 + 380 + j * 9, px(sx) - 23 + i * 9, y0 + 384 + j * 9), fill=(80, 82, 84))
im.save(f"{OUT}/in_ceiling.jpg", quality=92)

# 牆板：細布紋的美耐板，1 公尺見方。
N = 512; g = np.arange(N)
a = np.array([0.83, 0.82, 0.775]) * (1 + 0.012 * np.sin(g * np.pi / 4)[None, :] + 0.012 * np.sin(g * np.pi / 4)[:, None] + 0.012 * noise(N, N, 0.8) + 0.016 * noise(N, N, 28))[:, :, None]
save(a, "in_wall.jpg")
# 不鏽鋼髮絲紋。
s = rng.random((N, N)); s = np.mean([np.roll(s, k, 1) for k in range(0, 160, 2)], 0); s = (s - s.mean()) / s.std()
save(np.array([0.66, 0.68, 0.70]) * (1 + 0.055 * s + 0.03 * noise(N, N, 40))[:, :, None], "in_steel.jpg")

# 一個座位：上半張是椅背，下半張是椅墊，邊緣往下凹。
W, H = 512, 1024; yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
a = np.ones((H, W, 3)) * np.array([0.10, 0.30, 0.42])
im = Image.fromarray((a * 255).astype(np.uint8)); d = ImageDraw.Draw(im)
for r in range(0, H, 64):
    for c in range(0, W, 64):
        cx, cy = c + (32 if (r // 64) % 2 else 0) + 16, r + 32
        d.polygon([(cx, cy - 15), (cx + 9, cy), (cx, cy + 15), (cx - 9, cy)], fill=(48, 124, 140)); d.ellipse((cx + 27, cy - 5, cx + 37, cy + 5), fill=(196, 158, 86)); d.line((cx - 22, cy + 22, cx - 10, cy + 28), fill=(38, 98, 128), width=4)
a = np.asarray(im).astype(np.float32) / 255
weave = 1 + 0.10 * np.sin(xx * np.pi / 2) * np.sin(yy * np.pi / 2) + 0.07 * noise(H, W, 0.7); a *= weave[:, :, None]
half = (yy % 512) / 512; across = xx / W
round_ = 0.42 + 0.62 * np.clip(np.sin(across * np.pi), 0, 1) ** 0.32
tall = 0.60 + 0.46 * np.clip(np.sin(np.clip(half, 0.015, 0.985) * np.pi), 0, 1) ** 0.4
dent = 1 - 0.13 * np.exp(-(((across - 0.5) / 0.27) ** 2 + ((half - 0.6) / 0.3) ** 2))
save(a * (round_ * tall * dent)[:, :, None], "in_seat.jpg")

# 廣告：八張虛構的海報，每張 512x256。
sheet = Image.new("RGB", (2048, 512))
def sky(top, low, w=512, h=256):
    t = np.linspace(0, 1, h)[:, None, None]; return Image.fromarray(((np.array(top) * (1 - t) + np.array(low) * t) * np.ones((h, w, 3))).astype(np.uint8))
def hills(d, base, amp, color, seed, h=256):
    q = np.random.default_rng(seed).uniform(0, 6, 3); pts = [(i, base + amp * (np.sin(i / 71 + q[0]) + 0.5 * np.sin(i / 31 + q[1]) + 0.25 * np.sin(i / 13 + q[2]))) for i in range(0, 520, 6)]
    d.polygon([(0, h)] + pts + [(512, h)], fill=color)
ads = []
p = sky((250, 190, 120), (255, 232, 200)); d = ImageDraw.Draw(p); d.ellipse((370, 40, 440, 110), fill=(255, 246, 220)); hills(d, 130, 22, (196, 110, 70), 1); hills(d, 170, 18, (168, 60, 44), 2); hills(d, 215, 12, (112, 40, 36), 3)
text(d, (24, 60), "北山 秋之旅", 50, (110, 30, 24), "lm"); text(d, (26, 108), "搭電車去看山", 24, (120, 50, 36), "lm"); ads.append(p)
p = sky((60, 150, 214), (180, 228, 242)); d = ImageDraw.Draw(p); d.rectangle((0, 150, 512, 256), fill=(24, 104, 168))
for i in range(26): xx0 = rng.uniform(0, 500); y0 = rng.uniform(156, 206); d.line((xx0, y0, xx0 + rng.uniform(10, 50), y0), fill=(150, 208, 232), width=2)
d.polygon([(0, 256), (0, 226), (230, 206), (512, 236), (512, 256)], fill=(240, 220, 170)); d.polygon([(384, 70), (384, 160), (330, 160)], fill="white"); d.polygon([(390, 84), (390, 160), (432, 160)], fill=(244, 90, 70)); d.polygon([(322, 166), (440, 166), (420, 186), (342, 186)], fill=(250, 250, 250))
text(d, (24, 56), "高浜 海邊", 54, "white", "lm"); text(d, (26, 104), "一日車票 全線可用", 24, (240, 250, 255), "lm"); ads.append(p)
p = Image.new("RGB", (512, 256), (250, 246, 236)); d = ImageDraw.Draw(p); d.ellipse((320, 40, 490, 210), fill=(222, 214, 196)); d.ellipse((334, 54, 476, 196), fill=(92, 50, 30)); d.ellipse((344, 64, 466, 186), fill=(150, 92, 54)); d.arc((370, 90, 440, 160), 200, 520, fill=(240, 220, 190), width=9)
text(d, (24, 66), "月台咖啡", 54, (84, 46, 28), "lm"); text(d, (26, 116), "出發前 來一杯", 26, (130, 90, 60), "lm"); d.rounded_rectangle((26, 160, 190, 206), 8, fill=(196, 70, 44)); text(d, (108, 183), "橋本站內", 26, "white"); ads.append(p)
p = Image.new("RGB", (512, 256), (28, 110, 96)); d = ImageDraw.Draw(p); d.polygon([(300, 0), (512, 0), (512, 256), (380, 256)], fill=(246, 200, 60))
for k in range(4): d.rounded_rectangle((392 + k % 2 * 52, 60 + k // 2 * 66, 436 + k % 2 * 52, 118 + k // 2 * 66), 6, fill=(28, 110, 96))
text(d, (24, 66), "手機放低聲音", 44, "white", "lm"); text(d, (26, 120), "車內請小聲說話", 28, (206, 238, 230), "lm"); text(d, (26, 200), "SIGNAL RUN 電車", 24, (246, 214, 110), "lm"); ads.append(p)
p = sky((24, 28, 66), (96, 70, 130)); d = ImageDraw.Draw(p)
for _ in range(80): sx, sy = rng.uniform(0, 512), rng.uniform(0, 150); d.ellipse((sx, sy, sx + 2, sy + 2), fill=(255, 250, 220))
for cx, cy, c in ((390, 80, (255, 150, 90)), (300, 60, (130, 210, 255)), (450, 130, (255, 220, 110))):
    for k in range(20): t = k * np.pi / 10; d.line((cx + 10 * np.cos(t), cy + 10 * np.sin(t), cx + 42 * np.cos(t), cy + 42 * np.sin(t)), fill=c, width=3)
hills(d, 220, 8, (12, 14, 34), 8); text(d, (24, 90), "夏夜煙火", 56, "white", "lm"); text(d, (26, 142), "晚上加開列車", 26, (220, 214, 250), "lm"); ads.append(p)
p = Image.new("RGB", (512, 256), (255, 236, 150)); d = ImageDraw.Draw(p); d.ellipse((330, 40, 480, 190), fill=(240, 96, 60)); d.ellipse((352, 62, 458, 168), fill=(255, 236, 150)); d.rectangle((396, 20, 414, 240), fill=(90, 140, 60))
text(d, (24, 64), "新鮮每一天", 52, (190, 60, 30), "lm"); text(d, (26, 118), "站前市場 早上開門", 26, (130, 80, 20), "lm"); d.rounded_rectangle((26, 168, 230, 214), 22, fill=(190, 60, 30)); text(d, (128, 191), "今日特價", 26, "white"); ads.append(p)
p = Image.new("RGB", (512, 256), (238, 243, 248)); d = ImageDraw.Draw(p); d.rectangle((0, 0, 512, 54), fill=(32, 66, 122)); text(d, (256, 27), "行車安全", 32, "white")
for i, s_ in enumerate(("車門關閉時 請勿上下車", "請抓好吊環和扶手", "請把座位讓給需要的人")): d.ellipse((30, 80 + i * 54, 60, 110 + i * 54), fill=(240, 180, 40)); text(d, (45, 95 + i * 54), str(i + 1), 22, (32, 40, 60)); text(d, (78, 95 + i * 54), s_, 28, (40, 50, 70), "lm")
ads.append(p)
p = sky((206, 232, 214), (244, 250, 240)); d = ImageDraw.Draw(p); hills(d, 200, 14, (110, 170, 110), 11)
d.rounded_rectangle((300, 130, 500, 206), 14, fill=(236, 236, 230)); d.rectangle((300, 178, 500, 188), fill=(30, 122, 110))
for i in range(4): d.rounded_rectangle((314 + i * 46, 144, 350 + i * 46, 170), 5, fill=(60, 84, 104))
text(d, (24, 66), "週末 坐電車", 50, (30, 90, 80), "lm"); text(d, (26, 116), "找一站沒去過的地方", 26, (60, 110, 90), "lm"); ads.append(p)
for i, p in enumerate(ads): sheet.paste(p, (i % 4 * 512, i // 4 * 256))
sheet.save(f"{OUT}/in_ads.jpg", quality=92)

# 車窗玻璃：淡淡的斜向反光。
W, H = 512, 256; yy, xx = np.mgrid[0:H, 0:W].astype(np.float32); t = xx + yy * 0.7
al = 14 + 26 * ((t > 170) & (t < 255)) + 14 * ((t > 275) & (t < 300)) + 20 * ((t > 440) & (t < 500)) + 20 * np.clip(1 - yy / 70, 0, 1)
edge = np.minimum.reduce([xx, yy, W - xx, H - yy]); al += 60 * np.exp(-edge / 6)
Image.fromarray(np.dstack([np.full((H, W), 214), np.full((H, W), 232), np.full((H, W), 240), al]).astype(np.uint8), "RGBA").filter(ImageFilter.GaussianBlur(1.2)).save(f"{OUT}/in_glass.png")

# 駕駛室牆板：淡綠烤漆，有接縫、鉚釘和使用痕跡。1 公尺見方。
N = 1024; a = np.array([0.60, 0.65, 0.58]) * (1 + 0.022 * noise(N, N, 1.0) + 0.03 * noise(N, N, 40))[:, :, None]
im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im, "RGBA")
for k in (0, N // 2):
    d.line((k + 2, 0, k + 2, N), fill=(50, 56, 50, 190), width=4); d.line((k + 6, 0, k + 6, N), fill=(225, 232, 220, 120), width=2)
    d.line((0, k + 2, N, k + 2), fill=(50, 56, 50, 190), width=4); d.line((0, k + 6, N, k + 6), fill=(225, 232, 220, 120), width=2)
    for i in range(32, N, 64):
        for bx, by in ((k + 26, i), (i, k + 26)): d.ellipse((bx - 6, by - 4, bx + 7, by + 9), fill=(40, 46, 40, 90)); d.ellipse((bx - 6, by - 6, bx + 6, by + 6), fill=(170, 180, 166, 255)); d.ellipse((bx - 4, by - 5, bx + 1, by), fill=(220, 228, 214, 200))
for _ in range(70):
    x0, y0 = rng.uniform(0, N, 2); t = rng.uniform(-0.4, 0.4); l = rng.uniform(10, 70); d.line((x0, y0, x0 + l * np.cos(t), y0 + l * np.sin(t)), fill=(80, 88, 78, int(rng.uniform(20, 70))), width=1)
im.save(f"{OUT}/cab_wall.jpg", quality=92)

# 前窗上方的開關面板：1.6 x 0.2 公尺。位置要和 scripts/ui/cab_switches.gd 一致，開關、斷路器和燈都是立體的。
W, H = 2048, 256; a = np.array([0.30, 0.32, 0.33]) * (1.08 - 0.2 * np.linspace(0, 1, H)[:, None] + 0.03 * noise(H, W, 1.0))[:, :, None]
im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im, "RGBA")
def plate(x0, x1, stop=False):
    x0 += 5; x1 -= 5
    d.rounded_rectangle((x0, 10, x1, 246), 14, fill=(214, 168, 40, 255) if stop else (52, 56, 59, 255), outline=(18, 20, 22, 255), width=4)
    if not stop: d.line((x0 + 14, 15, x1 - 14, 15), fill=(140, 146, 150, 150), width=2)
    for bx in (x0 + 14, x1 - 14):
        for by in (24, 232): d.ellipse((bx - 6, by - 6, bx + 6, by + 6), fill=(120, 126, 130, 255)); d.line((bx - 4, by - 3, bx + 4, by + 3), fill=(40, 42, 44, 255), width=2)
WHITE, GREEN, GRAY = (236, 240, 242), (150, 214, 170), (176, 180, 182)
for i, s_ in enumerate(("前燈", "室內燈", "風扇", "除霧", "雨刷", "集電弓", "自動", "廣播")):
    cx = (i + 0.5) * 168; plate(i * 168, (i + 1) * 168); text(d, (cx, 42), s_, 40, WHITE)
    d.ellipse((cx - 40, 108, cx + 40, 188), fill=(24, 26, 28, 255))
    text(d, (cx + 54, 94), "播" if i == 7 else "自動" if i == 4 else "開", 26 if i != 4 else 22, GREEN); text(d, (cx + 58, 204), "" if i == 7 else "關", 26, GRAY)
    d.ellipse((cx - 74, 130, cx - 46, 158), fill=(14, 16, 18, 255))
plate(1344, 1728)
for i, s_ in enumerate(("10", "15", "20", "25", "30", "35")):
    cx = 1376 + i * 64; d.rounded_rectangle((cx - 25, 46, cx + 25, 172), 8, fill=(18, 20, 22, 255)); text(d, (cx, 204), s_, 36, WHITE)
plate(1728, 1848)
for i, s_ in enumerate(("電源", "充電", "故障")):
    y = 58 + i * 70; d.ellipse((1746, y - 17, 1780, y + 17), fill=(14, 16, 18, 255)); text(d, (1812, y), s_, 26, WHITE)
plate(1848, 2048, True); text(d, (1948, 42), "緊急停車", 38, (30, 26, 20))
im.save(f"{OUT}/cab_switches.jpg", quality=93)
