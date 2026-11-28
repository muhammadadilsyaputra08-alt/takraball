"""Perluas layer arena (450x200 art px) menjadi 600x270 art px (zoom-out).

Court asli ditempel di offset (75,70) art px = (150,140) logical px.
- Samping: mirror tepi (stands/langit menyambung mulus) + lantai run-off (area mati).
- Atas: langit diperpanjang (banding + dither) + awan/bintang.
- Output per stadium: back_wide, crowd_wide_f0/f1, floor_wide.
Jalankan: python tools/gen_court_wide.py  (dari root proyek)
"""
import os
import random
from PIL import Image

ROOT = os.path.join('assets', 'images', 'takraball', 'court')
OW, OH = 450, 200
W, H = 600, 270
PX, PY = 75, 70  # offset court di kanvas lebar

SKY_TARGET = {'day': (64, 140, 222), 'dusk': (24, 16, 54), 'night': (2, 4, 18)}
CLOUD = {'day': ((255, 255, 255), (206, 228, 246)),
         'dusk': ((112, 74, 134), (84, 54, 112)),
         'night': ((38, 48, 96), (28, 36, 78))}
BAYER = [[0, 2], [3, 1]]


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def mirror_extend(img):
    """Tempel img di (PX,PY) + mirror kiri/kanan. Mengembalikan kanvas W x H."""
    c = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    c.alpha_composite(img, (PX, PY))
    left = img.crop((0, 0, PX, OH)).transpose(Image.FLIP_LEFT_RIGHT)
    right = img.crop((OW - PX, 0, OW, OH)).transpose(Image.FLIP_LEFT_RIGHT)
    c.alpha_composite(left, (0, PY))
    c.alpha_composite(right, (PX + OW, PY))
    return c


def extend_sky(c, st):
    px = c.load()
    tgt = SKY_TARGET[st]
    for y in range(PY):
        t = (PY - y) / PY  # 0 dekat horizon -> 1 paling atas
        lvl = t * 5.0
        band = int(lvl)
        frac = lvl - band
        for x in range(W):
            base = px[x, PY][:3]
            b = band + (1 if frac > BAYER[y % 2][x % 2] / 4.0 + 0.125 else 0)
            px[x, y] = lerp(base, tgt, min(b, 5) / 5.0) + (255,)
    rnd = random.Random(7 + len(st))
    if st == 'night':
        for _ in range(46):
            x, y = rnd.randrange(W), rnd.randrange(PY - 6)
            col = (230, 236, 255) if rnd.random() < 0.3 else (120, 134, 190)
            px[x, y] = col + (255,)
    else:
        hi, lo = CLOUD[st]
        for cx, cy, w in [(40, 14, 30), (170, 30, 38), (300, 10, 26), (420, 34, 40), (540, 18, 32)]:
            for dx in range(w):
                bump = int(4 * (1 - abs(dx - w / 2) / (w / 2))) + 1
                for dy in range(bump):
                    xx, yy = cx + dx, cy - dy
                    if 0 <= xx < W and 0 <= yy < PY:
                        px[xx, yy] = (hi if dy >= bump - 2 else lo) + (255,)
                if 0 <= cx + dx < W:
                    px[cx + dx, cy + 1] = lo + (255,)


def dim(col, k):
    return tuple(int(v * k) for v in col[:3])


def build_floor(floor, st):
    c = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    c.alpha_composite(floor, (PX, PY))
    px = c.load()
    fy0 = PY + 172  # baris pertama lantai (garis belakang)
    k = {'day': 0.62, 'dusk': 0.55, 'night': 0.5}[st]
    # Warna run-off diturunkan dari palet lantai court (konsisten gaya).
    teal_a = dim(floor.getpixel((4, 180)), k)    # checker terang
    teal_b = dim(floor.getpixel((4, 199)), k)    # checker gelap
    for x0, x1 in [(0, PX), (PX + OW, W)]:
        for y in range(fy0, H):
            for x in range(x0, x1):
                r = y - fy0
                if r < 2:
                    col = dim(floor.getpixel((0, 172)), 0.6)   # garis belakang meredup
                elif r < 4:
                    col = dim(floor.getpixel((60, 174)), 0.8)   # band bayangan
                else:
                    chk = ((x // 8) + ((y - fy0) // 4)) % 2
                    col = teal_a if chk else teal_b
                px[x, y] = col + (255,)
    # Properti pinggir: bangku pelatih + cooler (sisi kiri & kanan run-off).
    wood = (122, 82, 54)
    wood_d = (86, 56, 38)
    for bx in (14, PX + OW + 30):
        for dx in range(26):
            px[bx + dx, fy0 + 12] = wood + (255,)
            px[bx + dx, fy0 + 13] = wood_d + (255,)
        for dy in range(3, 12):
            px[bx + 1, fy0 + dy] = wood_d + (255,)
            px[bx + 24, fy0 + dy] = wood_d + (255,)
        for dx in range(26):
            px[bx + dx, fy0 + 7] = wood + (255,)
        for dy in range(14, 17):
            px[bx + 2, fy0 + dy] = wood_d + (255,)
            px[bx + 23, fy0 + dy] = wood_d + (255,)
    for bx in (48, PX + OW + 8):
        for dx in range(8):
            for dy in range(8):
                px[bx + dx, fy0 + 9 + dy] = ((226, 78, 64) if dy < 3 else (240, 240, 240)) + (255,)
        for dx in range(8):
            px[bx + dx, fy0 + 17] = (120, 120, 130, 255)
    return c


def main():
    for st in ('day', 'dusk', 'night'):
        d = os.path.join(ROOT, st)
        back = Image.open(os.path.join(d, 'back.png')).convert('RGBA')
        bw = mirror_extend(back)
        extend_sky(bw, st)
        bw.save(os.path.join(d, 'back_wide.png'))
        for i in (0, 1):
            cr = Image.open(os.path.join(d, f'crowd_f{i}.png')).convert('RGBA')
            mirror_extend(cr).save(os.path.join(d, f'crowd_wide_f{i}.png'))
        fl = Image.open(os.path.join(d, 'floor.png')).convert('RGBA')
        build_floor(fl, st).save(os.path.join(d, 'floor_wide.png'))
        print('ok', st)


if __name__ == '__main__':
    main()
