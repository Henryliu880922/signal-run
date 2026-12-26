"""畫機廠的黃黑警示牌和斜紋。用法：python3 make_yard.py <專案的 assets/textures>"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = sys.argv[1]
rng = np.random.default_rng(12)
F = lambda s: ImageFont.truetype(f"{OUT}/../fonts/NotoSansTC-Medium.ttf", s)
YELLOW, BLACK = (244, 194, 30), (28, 27, 26)

def wear(im, amount):
    w, h = im.size; small = Image.fromarray((np.tile(rng.random((24, 24)), (3, 3)) * 255).astype(np.uint8)).resize((3 * w, 3 * h), Image.BICUBIC).crop((w, h, 2 * w, 2 * h))
    dirt = np.asarray(small).astype(np.float32) / 255; grain = rng.random((h, w)).astype(np.float32)
    a = np.asarray(im).astype(np.float32) * (1 - amount * dirt - 0.06 * grain)[:, :, None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))

def stripes(w, h, pitch):
    yy, xx = np.mgrid[0:h * 2, 0:w * 2]; on = ((xx + yy) // pitch) % 2 == 0
    return Image.fromarray(np.where(on[:, :, None], np.array(YELLOW), np.array(BLACK)).astype(np.uint8)).resize((w, h), Image.LANCZOS)

# 斜紋可以左右上下接起來。
wear(stripes(512, 512, 128), 0.16).save(f"{OUT}/hazard.jpg", quality=92)

W, H = 1024, 512
im = stripes(W, H, 128); d = ImageDraw.Draw(im)
d.rounded_rectangle((62, 62, W - 62, H - 62), 18, fill=BLACK); d.rounded_rectangle((72, 72, W - 72, H - 72), 12, fill=YELLOW)
d.polygon([(214, 128), (330, 340), (98, 340)], fill=BLACK); d.polygon([(214, 168), (298, 322), (130, 322)], fill=YELLOW)
d.rounded_rectangle((204, 214, 224, 276), 8, fill=BLACK); d.ellipse((203, 286, 225, 308), fill=BLACK)
d.text((640, 200), "軌道終點", font=F(130), fill=BLACK, anchor="mm"); d.text((640, 336), "禁止越過", font=F(104), fill=(170, 24, 20), anchor="mm")
d.text((214, 388), "停車", font=F(62), fill=BLACK, anchor="mm")
wear(im, 0.12).save(f"{OUT}/track_end.jpg", quality=93)
