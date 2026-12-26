"""畫駕駛台儀表板的底板和玻璃反光，全部用程式畫。
用法：python3 make_dashboard.py <專案的 assets/textures>
位置要和 scripts/ui/dashboard.gd 的常數一致（這裡是兩倍大小）。"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1]
W, H = 2080, 400
rng = np.random.default_rng(5)
DIALS = [(208, 200, 180)] + [(x, 212, 104) for x in (532, 760, 988)]
SCREEN = (1124, 32, 1604, 368)
LAMPS = (1628, 32, 2052, 368)
STRIPS = ((424, 28, 1096, 80), (424, 336, 1096, 384))

def blur(a, r): return np.asarray(Image.fromarray(a).filter(ImageFilter.GaussianBlur(r)))

grain = rng.random((H, W)) * 255
grain = blur(grain.astype(np.uint8), 1.1).astype(np.float32) / 255 - 0.5
y = np.linspace(0, 1, H)[:, None]
a = (0.205 - 0.05 * y + grain * 0.10)[:, :, None] * np.array([0.98, 1.0, 1.04])
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
for cx, cy, r in DIALS:
    d = np.hypot(xx - cx, yy - cy); ang = np.arctan2(yy - cy, xx - cx)
    a *= (1 - 0.55 * np.exp(-np.clip(d - r - 12, 0, None) / 12) * (d > r))[:, :, None]
    # 金屬框：左上亮、右下暗。
    light = 0.5 + 0.38 * np.cos(ang + 2.3) + 0.12 * np.cos(3 * ang + 0.8)
    ring = np.clip((r + 12 - d) / 2, 0, 1) * np.clip((d - r) / 2, 0, 1); bevel = np.clip((d - r) / 12, 0, 1)
    metal = (0.22 + 0.62 * light * (0.55 + 0.45 * np.sin(bevel * np.pi)))[:, :, None] * np.array([0.96, 0.98, 1.0])
    a = a * (1 - ring[:, :, None]) + metal * ring[:, :, None]
    # 錶面：中間亮一點，上緣有外框的影子。
    face = np.clip((r + 1 - d) / 2, 0, 1)[:, :, None]
    shade = 0.075 + 0.035 * (1 - d / r) - 0.05 * np.clip((d - r * 0.86) / (r * 0.14), 0, 1) - 0.03 * np.clip(-(yy - cy) / r - 0.5, 0, 1)
    a = a * (1 - face) + np.clip(shade, 0.01, 1)[:, :, None] * np.array([0.95, 1.0, 1.08]) * face
im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im)
for box, inner in ((SCREEN, (9, 14, 18)), (LAMPS, (24, 27, 31))):
    x0, y0, x1, y1 = box
    d.rounded_rectangle((x0 - 14, y0 - 14, x1 + 14, y1 + 14), 22, fill=(34, 37, 41)); d.rounded_rectangle((x0 - 14, y0 - 14, x1 + 14, y1 + 14), 22, outline=(92, 97, 103), width=2)
    d.rounded_rectangle((x0 - 4, y0 - 4, x1 + 4, y1 + 4), 12, fill=(5, 6, 8)); d.rounded_rectangle(box, 9, fill=inner)
for x0, y0, x1, y1 in STRIPS:
    d.rounded_rectangle((x0 - 8, y0 - 8, x1 + 8, y1 + 8), 10, fill=(8, 10, 12), outline=(92, 97, 103), width=2)
for x, yv in ((22, 22), (W - 14, 22), (22, H - 22), (W - 14, H - 22)):
    x = min(x, W - 16); d.ellipse((x - 11, yv - 11, x + 11, yv + 11), fill=(24, 26, 29)); d.ellipse((x - 9, yv - 10, x + 9, yv + 8), fill=(128, 133, 138))
    t = rng.uniform(0, 3.1); d.line((x - 7 * np.cos(t), yv - 1 - 7 * np.sin(t), x + 7 * np.cos(t), yv - 1 + 7 * np.sin(t)), fill=(40, 42, 45), width=3)
im.filter(ImageFilter.GaussianBlur(0.6)).save(f"{OUT}/dash_panel.jpg", quality=95)

g = np.zeros((H, W), np.float32)
for cx, cy, r in DIALS:
    dist = np.hypot(xx - cx, yy - cy); inside = np.clip((r - 2 - dist) / 2, 0, 1)
    # 上方一片彎月形的天空反光，右下一道細光。
    moon = np.clip((np.hypot(xx - cx - r * 0.12, yy - cy - r * 0.62) - r * 1.06) / (r * 0.10), 0, 1)
    fade = np.clip((cy - yy) / r * 0.9 + 0.15, 0, 1)
    rim = np.exp(-((dist - r * 0.93) / (r * 0.025)) ** 2) * np.clip(np.cos(np.arctan2(yy - cy, xx - cx) - 0.8), 0, 1) ** 4
    g += inside * (0.24 * moon * fade + 0.22 * rim)
x0, y0, x1, y1 = SCREEN
inside = (xx > x0) & (xx < x1) & (yy > y0) & (yy < y1); slant = (xx - x0) + (yy - y0) * 0.55
g += inside * (0.055 * ((slant > 300) & (slant < 420)) + 0.03 * ((slant > 440) & (slant < 470)) + 0.03 * np.clip(1 - (yy - y0) / 160, 0, 1))
rgba = np.dstack([np.full((H, W), 235), np.full((H, W), 244), np.full((H, W), 255), np.clip(g, 0, 1) * 255]).astype(np.uint8)
Image.fromarray(rgba, "RGBA").filter(ImageFilter.GaussianBlur(0.8)).save(f"{OUT}/dash_glass.png")
