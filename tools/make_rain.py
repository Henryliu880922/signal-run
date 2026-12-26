"""畫流暢畫質用的水滴圖：drops.png 是不動的水珠，runs.png 是往下滑的水滴和後面的小水珠。
用法：python3 make_rain.py <專案的 assets/textures 資料夾>
紅綠是滴內的位置，藍是每一滴的亂數（runs 是被帶走多少），透明度是離邊緣多遠。"""
import sys, numpy as np
from PIL import Image
out = sys.argv[1]
rng = np.random.default_rng(7)


def stamp(best, spot, extra, cx, cy, radius, value, reach, wrap, px, stretch=0.0):
    """只改滴附近的一小塊。best 是目前離最近一滴多遠（1 是邊緣）。"""
    h, w = best.shape
    r = int(np.ceil(radius * reach / px)) + 1
    ix, iy = int(cx / px), int(cy / px)
    ys, xs = np.mgrid[iy - r:iy + r + 1, ix - r:ix + r + 1]
    dx, dy = (xs + 0.5) * px - cx, (ys + 0.5) * px - cy
    turn = np.arctan2(dy, dx)
    a, b = rng.random(2) * 6.283
    size = radius * (1 + 0.13 * np.sin(2 * turn + a) + 0.08 * np.sin(3 * turn + b))
    if stretch:
        dx = dx * (1 + np.maximum(dy, 0) * stretch); dy = np.where(dy > 0, dy * 0.55, dy); size = radius
    sx, sy = dx / size, dy / size
    d = np.hypot(sx, sy)
    if not wrap:
        ok = (xs >= 0) & (xs < w); ys, xs, sx, sy, d = [q[ok] for q in (ys, xs, sx, sy, d)]
    ys, xs = ys % h, xs % w
    near = d < np.minimum(best[ys, xs], reach)
    ys, xs = ys[near], xs[near]
    best[ys, xs] = d[near]; spot[ys, xs, 0] = sx[near]; spot[ys, xs, 1] = sy[near]
    if extra is not None:
        extra[ys, xs] = value


def save(name, best, spot, blue):
    # 透明度 0.5 是水滴的邊緣，1 是中心。
    a = np.clip(1 - best / 2, 0, 1)
    s = np.clip(spot, -1, 1) * 0.5 + 0.5
    # 圖的上面是玻璃的上面。
    img = np.dstack([s[..., 0], s[..., 1], blue, a])[::-1]
    Image.fromarray((img * 255 + 0.5).astype('uint8')).save(f'{out}/{name}.png')


N, TILE = 1024, 0.528
best = np.full((N, N), 9.0); spot = np.zeros((N, N, 2)); blue = np.zeros((N, N))
taken = []
for count, low, high in [(62, .0040, .0115), (330, .0020, .0052), (1700, .0009, .0024)]:
    for _ in range(count):
        r = low + (high - low) * rng.random() ** 2
        for _try in range(12):
            x, y = rng.random(2) * TILE
            if all((abs((x - a + TILE / 2) % TILE - TILE / 2)) ** 2 + (abs((y - b + TILE / 2) % TILE - TILE / 2)) ** 2 > ((r + c) * 1.12) ** 2 for a, b, c in taken):
                taken.append((x, y, r)); stamp(best, spot, blue, x, y, r, rng.random(), 1.6, True, TILE / N); break
save('drops', best, spot, blue)

W, H, COLUMN, FALL = 512, 1024, 0.118, 1.1
px = FALL / H
best = np.full((H, W), 9.0); spot = np.zeros((H, W, 2)); blue = np.zeros((H, W))
for column in range(4):
    a, b, head = *(rng.random(2) * 6.283), rng.random() * FALL
    path = lambda y: (column + 0.5) * 128 * px + COLUMN * (0.11 * np.sin(y * 17.136 + a) + 0.06 * np.sin(y * 45.696 + b))
    r = 0.0045 + 0.003 * rng.random()
    for step in range(int(0.34 / px)):
        up = r + step * px; row = int((head + up) / px) % H
        xs = (np.arange(W) + 0.5) * px
        blue[row] = np.maximum(blue[row], (1 - up / 0.34) * np.clip((r * 1.5 - abs(xs - path(head + up))) / (r * 0.6), 0, 1))
    y = r * 2.2
    while y < 0.33:
        s = r * (0.22 + 0.42 * rng.random()) * np.sqrt(1 - y / 0.34)
        if rng.random() < 0.7 and s > 0.0005:
            stamp(best, spot, None, path(head + y) + (rng.random() - 0.5) * r * 0.7, head + y, s, 0, 1.6, False, px)
        y += 0.0125
    stamp(best, spot, None, path(head), head, r, 0, 1.8, False, px, 45.0)
save('runs', best, spot, blue)
