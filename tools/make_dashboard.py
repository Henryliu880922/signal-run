"""畫駕駛台儀表板的底板（含零件的影子）和玻璃反光，全部用程式畫。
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

# 底板比儀表的範圍四周各大 12，零件是立體的，這裡只畫底板的顆粒和零件落在底板上的影子。
M = 24
PW, PH = W + 2 * M, H + 2 * M
yy, xx = np.mgrid[0:PH, 0:PW].astype(np.float32)
grain = blur((rng.random((PH, PW)) * 255).astype(np.uint8), 1.0).astype(np.float32) / 255 - 0.5
solid = Image.new("L", (PW, PH), 0); d = ImageDraw.Draw(solid)
for x, y, r in DIALS: d.ellipse((x + M - r - 13, y + M - r - 13, x + M + r + 13, y + M + r + 13), fill=255)
for x0, y0, x1, y1 in (SCREEN, LAMPS) + STRIPS: d.rounded_rectangle((x0 + M - 10, y0 + M - 10, x1 + M + 10, y1 + M + 10), 14, fill=255)
near = np.asarray(solid.filter(ImageFilter.GaussianBlur(7)), np.float32) / 255
cast = np.asarray(solid.filter(ImageFilter.GaussianBlur(12)).transform((PW, PH), Image.AFFINE, (1, 0, -8, 0, 1, -18)), np.float32) / 255
hood = np.exp(-yy / 34)
a = (0.21 + grain * 0.10) * (1 - 0.55 * near) * (1 - 0.45 * cast) * (1 - 0.55 * hood)
a = a[:, :, None] * np.array([0.96, 1.0, 1.05])
Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(f"{OUT}/dash_desk.jpg", quality=92)

yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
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
