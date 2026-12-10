"""Docks Forever logosu, TranslateForever ve Portal Forever logolarıyla aynı aileden: üstte DOCKS, ortada mavi
parlayan amblem içinde bronz bir dock (altın çerçeveli üç yuva: yemek, can iksiri, parşömen) ve ortadaki yuvanın
üstünde açılmış bir çekmece (iki iksir daha), altta FOREVER. Tamamen kodla çizilir; başka bir görsel kullanılmaz.
TranslateForever\\docs\\logo\\make_logo.py'nin yöntemi ve ölçüleri.

    python tools/make_logo.py

Çıktılar:
    media/DocksForever_logo.png       800x800, başlıklı logo
    media/DocksForever_logo-400.png   400x400
    DocksForever/Media/Logo.tga        128x128 oyun simgesi (sadece amblem)
    media/icon_preview.png            simgenin 2 kat büyütülmüş önizlemesi
"""
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA = os.path.join(ROOT, "media")
S = 4                       # 400'lük tasarım 1600'de çizilir
W = 400 * S
FONTS = os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts")
CX, CY, R = 200, 206, 104   # amblem merkezi ve yarıçapı (400'lük ölçekte)


def P(v):
    return v * S


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name), P(size))


def solid(color):
    return Image.new("RGB", (W, W), color)


def vgrad(stops, top, bottom):
    """top..bottom arasında dikey renk geçişi; dışı uç renklerle dolu."""
    img = Image.new("RGB", (1, W))
    for y in range(W):
        t = 0.0 if y <= top else 1.0 if y >= bottom else (y - top) / (bottom - top)
        for i in range(len(stops) - 1):
            p0, c0 = stops[i]
            p1, c1 = stops[i + 1]
            if p0 <= t <= p1:
                k = (t - p0) / (p1 - p0) if p1 > p0 else 0
                img.putpixel((0, y), tuple(round(a + (b - a) * k) for a, b in zip(c0, c1)))
                break
    return img.resize((W, W), Image.NEAREST)


def radial(center, radius, inner, outer, power=1.0):
    small = 256
    img = Image.new("RGB", (small, small))
    px = img.load()
    cx, cy, rr = center[0] / 400 * small, center[1] / 400 * small, radius / 400 * small
    for y in range(small):
        for x in range(small):
            t = min(1.0, math.hypot(x - cx, y - cy) / rr) ** power
            px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(inner, outer))
    return img.resize((W, W), Image.BICUBIC)


def circle(r, cx=CX, cy=CY):
    m = Image.new("L", (W, W), 0)
    ImageDraw.Draw(m).ellipse((P(cx - r), P(cy - r), P(cx + r), P(cy + r)), fill=255)
    return m


def ellipse(box):
    m = Image.new("L", (W, W), 0)
    ImageDraw.Draw(m).ellipse(tuple(P(v) for v in box), fill=255)
    return m


def ring(r_out, r_in, cx=CX, cy=CY):
    return ImageChops.subtract(circle(r_out, cx, cy), circle(r_in, cx, cy))


def rect(box, radius=0):
    m = Image.new("L", (W, W), 0)
    ImageDraw.Draw(m).rounded_rectangle(tuple(P(v) for v in box), radius=P(radius), fill=255)
    return m


def grow(mask, px):
    return mask.filter(ImageFilter.GaussianBlur(P(px) / 2)).point(lambda v: 255 if v > 24 else 0) \
        .filter(ImageFilter.GaussianBlur(S / 2))


def blur(mask, px):
    return mask.filter(ImageFilter.GaussianBlur(P(px)))


def put(base, mask, fill, opacity=255):
    if opacity < 255:
        mask = mask.point(lambda v: v * opacity // 255)
    base.paste(fill if isinstance(fill, Image.Image) else solid(fill), (0, 0), mask)


def glow(base, mask, color, strength=1.0):
    """Ekran (screen) karışımıyla parlama ekler."""
    layer = Image.new("RGB", (W, W), (0, 0, 0))
    layer.paste(solid(color), (0, 0), mask.point(lambda v: min(255, int(v * strength))))
    return ImageChops.screen(base, layer)


def drop_shadow(base, mask, dy=4, size=5, opacity=190):
    sh = ImageChops.offset(blur(mask, size), 0, round(P(dy)))
    put(base, sh, (0, 0, 0), opacity)


# ---------------- arka plan ----------------
img = radial((200, 190), 300, (40, 36, 48), (6, 6, 9), power=1.2)
img = glow(img, blur(circle(R + 30), 26), (20, 70, 150), 0.55)          # amblemin arkasında hafif mavi ışık

# ---------------- amblem (TranslateForever ile aynı madalyon) ----------------
drop_shadow(img, circle(R + 2), dy=6, size=8, opacity=200)
img = glow(img, blur(ring(R + 6, R - 8), 7), (80, 180, 255), 1.0)          # dış parlama halkası
put(img, circle(R + 1), (10, 18, 34))
put(img, ring(R + 1, R - 2), vgrad([(0, (255, 238, 176)), (1, (140, 92, 26))], P(CY - R), P(CY + R)))
put(img, ring(R - 2, R - 15), vgrad([(0, (200, 236, 255)), (0.4, (92, 160, 236)), (1, (22, 52, 118))],
                                    P(CY - R), P(CY + R)))
img = glow(img, blur(ring(R - 4, R - 13), 2), (90, 190, 255), 0.6)
dots = Image.new("L", (W, W), 0)                                           # halkadaki altın baklava süsleri
dd = ImageDraw.Draw(dots)
for i in range(16):
    a = math.radians(i * 22.5)
    x, y = CX + (R - 8.5) * math.cos(a), CY + (R - 8.5) * math.sin(a)
    big = 3.4 if i % 4 == 0 else 2.2
    dd.polygon([(P(x + big * math.cos(a)), P(y + big * math.sin(a))),
                (P(x - big * 0.6 * math.sin(a)), P(y + big * 0.6 * math.cos(a))),
                (P(x - big * math.cos(a)), P(y - big * math.sin(a))),
                (P(x + big * 0.6 * math.sin(a)), P(y - big * 0.6 * math.cos(a)))], fill=255)
put(img, grow(dots, 1), (40, 24, 6))
put(img, dots, vgrad([(0, (255, 240, 180)), (1, (196, 140, 50))], P(CY - R), P(CY + R)))
put(img, ring(R - 15, R - 19), vgrad([(0, (255, 236, 170)), (1, (150, 100, 30))], P(CY - R), P(CY + R)))
put(img, circle(R - 19), radial((CX, CY - 18), R - 10, (70, 160, 255), (8, 28, 84), power=0.9))
img = glow(img, blur(ring(R - 19, R - 27), 3), (110, 200, 255), 0.75)      # iç kenar ışığı


# ---------------- dock ve çekmece ----------------
# Dock: bronz kenarlı koyu kahve bir panel, içinde altın çerçeveli üç yuva. Ortadaki yuvanın üstünde çekmecesi
# açık: aynı panelden dar bir sütun, iki yuva daha. Konuşma balonları gibi diskten biraz taşabilir.
SL, GAP, PAD = 34, 6, 7                      # yuva boyu, yuvalar arası, panel iç boşluğu
BAR_W = 3 * SL + 2 * GAP + 2 * PAD           # 128
BAR_H = SL + 2 * PAD                         # 48
POP_W, POP_H = SL + 2 * PAD, 2 * SL + GAP + 2 * PAD
TOP = 132                                    # çekmecenin tepesi
BAR_Y = TOP + POP_H + GAP                    # dock'un tepesi
bar_box = (CX - BAR_W / 2, BAR_Y, CX + BAR_W / 2, BAR_Y + BAR_H)
pop_box = (CX - POP_W / 2, TOP, CX + POP_W / 2, TOP + POP_H)
gold_rim = vgrad([(0, (255, 234, 160)), (1, (140, 92, 26))], P(TOP), P(bar_box[3]))


def slot_at(col, row=None):
    """col: dock'taki yuva (0..2); row: çekmecedeki yuva (0 üstte). Kutu ve merkez."""
    if row is None:
        x = bar_box[0] + PAD + col * (SL + GAP)
        y = BAR_Y + PAD
    else:
        x = pop_box[0] + PAD
        y = TOP + PAD + row * (SL + GAP)
    return (x, y, x + SL, y + SL), (x + SL / 2, y + SL / 2)


def panel(base, box):
    """WoW Forever'ın paneli: koyu kahve iç, altın-bronz kenar, koyu dış çizgi; üst kenarda ince ışık."""
    m = rect(box, 6)
    put(base, grow(m, 4.5), (30, 18, 6))
    put(base, grow(m, 2.6), gold_rim)
    put(base, m, vgrad([(0, (66, 48, 32)), (1, (26, 18, 12))], P(box[1]), P(box[3])))
    inner = rect((box[0] + 1.5, box[1] + 1.5, box[2] - 1.5, box[3] - 1.5), 5)
    put(base, ImageChops.subtract(inner, ImageChops.offset(inner, 0, round(P(1.4)))), (255, 226, 160), 70)


def slot(base, box):
    """Çanta çubuğunun altın yuvası: altın çerçeve, koyu iç."""
    frame = rect(box, 3)
    put(base, grow(frame, 1.4), (24, 14, 4))
    put(base, frame, vgrad([(0, (255, 236, 168)), (0.5, (214, 160, 64)), (1, (120, 76, 20))], P(box[1]), P(box[3])))
    inner = (box[0] + 2.6, box[1] + 2.6, box[2] - 2.6, box[3] - 2.6)
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    put(base, rect(inner, 2), radial((cx, cy - 4), SL * 0.7, (40, 34, 30), (8, 6, 6), power=1.1))


def potion(base, c, liquid):
    """Yuvarlak gövdeli şişe: mantar tıpa, renkli sıvı, camda parlama. liquid: (açık, koyu)."""
    sx, sy = c
    body = circle(9.2, sx, sy + 4)
    neck = rect((sx - 3.3, sy - 9.5, sx + 3.3, sy - 2), 1)
    lip = rect((sx - 4.8, sy - 11.5, sx + 4.8, sy - 8.6), 1.4)
    flask = ImageChops.lighter(ImageChops.lighter(body, neck), lip)
    drop_shadow(base, flask, dy=1.5, size=1.5, opacity=200)
    put(base, grow(flask, 1.5), (16, 10, 6))
    put(base, flask, (150, 176, 196))                                       # boş cam
    level = Image.new("L", (W, W), 0)
    ImageDraw.Draw(level).rectangle((0, P(sy + 0.5), W, W), fill=255)
    put(base, ImageChops.multiply(circle(8.2, sx, sy + 4), level),
        radial((sx - 2.5, sy + 2), 12, liquid[0], liquid[1], power=0.9))
    put(base, rect((sx - 2.8, sy - 14.5, sx + 2.8, sy - 10.6), 1.2),
        vgrad([(0, (214, 160, 98)), (1, (120, 74, 34))], P(sy - 14.5), P(sy - 10.6)))      # mantar
    put(base, ellipse((sx - 6.4, sy - 1.6, sx - 2.6, sy + 4.6)), (255, 255, 255), 170)      # parlama
    put(base, circle(1.1, sx + 4.2, sy + 8), (255, 255, 255), 120)


def drumstick(base, c):
    """Kızarmış but: kemik ucu sol altta, et sağ üstte (yemek buff'ı)."""
    sx, sy = c
    meat = ellipse((sx - 8.5, sy - 13, sx + 10.5, sy + 2)).rotate(-40, center=(P(sx + 1), P(sy - 5.5)))
    bone = Image.new("L", (W, W), 0)
    bd = ImageDraw.Draw(bone)
    bd.line([(P(sx - 1.5), P(sy + 1)), (P(sx - 8), P(sy + 8.5))], fill=255, width=round(P(4.4)))
    for ox, oy in ((-10.6, 7.2), (-7.2, 10.8)):
        bd.ellipse((P(sx + ox - 2.8), P(sy + oy - 2.8), P(sx + ox + 2.8), P(sy + oy + 2.8)), fill=255)
    shape = ImageChops.lighter(meat, bone)
    drop_shadow(base, shape, dy=1.5, size=1.5, opacity=200)
    put(base, grow(shape, 1.5), (20, 10, 4))
    put(base, bone, vgrad([(0, (255, 250, 236)), (1, (196, 182, 160))], P(sy), P(sy + 14)))
    put(base, meat, radial((sx - 1, sy - 9), 16, (234, 150, 70), (122, 52, 18), power=0.9))
    put(base, ellipse((sx - 2, sy - 11.5, sx + 4.5, sy - 7.5)).rotate(-40, center=(P(sx + 1), P(sy - 9.5))),
        (255, 222, 170), 150)                                                                # parlama


def scroll_icon(base, c):
    """Sarılı parşömen: açık yaprak, üstte ve altta rulo, üstünde satırlar."""
    sx, sy = c
    sheet = rect((sx - 8, sy - 9.5, sx + 8, sy + 9.5), 1)
    rolls = [(sx - 10.5, sy - 13, sx + 10.5, sy - 7.4), (sx - 10.5, sy + 7.4, sx + 10.5, sy + 13)]
    shape = sheet
    for box in rolls:
        shape = ImageChops.lighter(shape, rect(box, 2.8))
    drop_shadow(base, shape, dy=1.5, size=1.5, opacity=200)
    put(base, grow(shape, 1.5), (40, 22, 6))
    put(base, sheet, radial((sx, sy), 14, (252, 240, 208), (206, 172, 112), power=1.3))
    lines = Image.new("L", (W, W), 0)
    ld = ImageDraw.Draw(lines)
    for y, w in ((sy - 4, 5.5), (sy, 5.5), (sy + 4, 3.5)):
        ld.line([(P(sx - 5.5), P(y)), (P(sx - 5.5 + 2 * w), P(y))], fill=255, width=round(P(1.1)))
    put(base, lines, (122, 76, 28))
    for box in rolls:
        put(base, rect(box, 2.8), vgrad([(0, (246, 226, 180)), (0.45, (220, 186, 124)), (1, (140, 98, 46))],
                                        P(box[1]), P(box[3])))


def corner_arrow(base, c):
    """Yuvanın köşesindeki çekmece düğmesi: koyu yuvarlakta yukarı bakan altın ok."""
    ax, ay = c
    dot = circle(6.2, ax, ay)
    drop_shadow(base, dot, dy=1.2, size=1.2, opacity=210)
    put(base, grow(dot, 1.2), (24, 14, 4))
    put(base, dot, vgrad([(0, (255, 236, 168)), (1, (130, 84, 22))], P(ay - 6), P(ay + 6)))
    put(base, circle(4.6, ax, ay), (34, 22, 12))
    tri = Image.new("L", (W, W), 0)
    ImageDraw.Draw(tri).polygon([(P(ax), P(ay - 3.2)), (P(ax + 3.2), P(ay + 1.8)), (P(ax - 3.2), P(ay + 1.8))], fill=255)
    put(base, tri, (255, 214, 96))


shape_all = ImageChops.lighter(rect(bar_box, 6), rect(pop_box, 6))
img = glow(img, blur(grow(shape_all, 6), 9), (80, 170, 255), 0.7)          # dock'un çevresine mavi ışık
drop_shadow(img, grow(shape_all, 3), dy=5, size=6, opacity=230)
panel(img, pop_box)
panel(img, bar_box)
for col in range(3):
    slot(img, slot_at(col)[0])
for row in range(2):
    slot(img, slot_at(0, row)[0])
drumstick(img, slot_at(0)[1])
potion(img, slot_at(1)[1], ((255, 120, 110), (150, 10, 18)))               # can iksiri
scroll_icon(img, slot_at(2)[1])
potion(img, slot_at(0, 0)[1], ((130, 190, 255), (20, 50, 170)))            # çekmecede: mana iksiri
potion(img, slot_at(0, 1)[1], ((200, 140, 255), (84, 20, 150)))            # ve büyü iksiri
mid = slot_at(1)[0]
corner_arrow(img, (mid[0] + 2, mid[1] + 2))

# büyü parıltıları
spark = Image.new("L", (W, W), 0)
sd = ImageDraw.Draw(spark)
for (x, y, r) in [(150, 150, 1.6), (258, 160, 1.3), (128, 214, 1.2), (272, 212, 1.4), (150, 292, 1.1), (250, 290, 1.4)]:
    sd.ellipse((P(x - r), P(y - r), P(x + r), P(y + r)), fill=255)
img = glow(img, blur(spark, 1.5), (190, 230, 255), 1.6)
img = glow(img, spark, (255, 255, 255), 1.0)

emblem = img.copy()          # oyun simgesi için başlıksız hali


# ---------------- başlık yazıları (TranslateForever ile aynı) ----------------
TITLE_FONT = "FELIXTI.TTF"  # Felix Titling: klasik Roma büyük harfleri
WEIGHT = 1.2                # ince yazı tipini kalınlaştırma (400'lük px)
SPACING = 3                 # harf aralığı (400'lük px)


def title(base, word, baseline, big, small, max_width=372):
    """İlk harfi biraz büyük büyük harfler; altın renk, koyu kenar ve gölge."""
    stroke = round(P(WEIGHT))
    while True:
        fb, fs = font(TITLE_FONT, big), font(TITLE_FONT, small)
        width = fb.getlength(word[0]) + fs.getlength(word[1:]) + P(SPACING) * (len(word) - 1) + 2 * stroke
        if width <= P(max_width):
            break
        big, small = big * 0.97, small * 0.97
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    x = (W - width) / 2 + stroke
    for i, ch in enumerate(word):
        f = fb if i == 0 else fs
        d.text((x, P(baseline)), ch, font=f, fill=255, anchor="ls", stroke_width=stroke, stroke_fill=255)
        x += f.getlength(ch) + P(SPACING)
    cap_top = P(baseline) + fb.getbbox(word[0], anchor="ls")[1]
    outer = grow(m, 5)
    drop_shadow(base, outer, dy=4, size=4, opacity=230)
    put(base, outer, (26, 14, 4))
    put(base, grow(m, 2.2), vgrad([(0, (255, 226, 140)), (1, (120, 74, 18))], cap_top, P(baseline)))
    fill = vgrad([(0, (255, 252, 226)), (0.42, (250, 214, 110)), (0.55, (214, 156, 52)), (1, (150, 90, 22))],
                 cap_top, P(baseline))
    put(base, m, fill)
    shine = ImageChops.subtract(m, ImageChops.offset(m, 0, round(P(1.6))))   # üst kenarda ince parlaklık
    put(base, shine, (255, 255, 240), 150)


title(img, "DOCKS", 112, 58, 50)
title(img, "FOREVER", 362, 62, 54)

os.makedirs(MEDIA, exist_ok=True)
img.resize((800, 800), Image.LANCZOS).save(os.path.join(MEDIA, "DocksForever_logo.png"), optimize=True)
img.resize((400, 400), Image.LANCZOS).save(os.path.join(MEDIA, "DocksForever_logo-400.png"), optimize=True)


# ---------------- oyun simgesi ----------------
def write_tga(path, image):
    """32 bit, sıkıştırmasız, sol üstten başlayan (0x28) BGRA: oyunun okuduğu biçim."""
    rgba = image.convert("RGBA")
    w, h = rgba.size
    header = bytearray(18)
    header[2] = 2
    header[12:14] = w.to_bytes(2, "little")
    header[14:16] = h.to_bytes(2, "little")
    header[16] = 32
    header[17] = 0x28
    r, g, b, a = rgba.split()
    with open(path, "wb") as f:
        f.write(bytes(header) + Image.merge("RGBA", (b, g, r, a)).tobytes())


half = R + 16                # amblem ve ışığı kareyi doldursun
box = tuple(round(P(v)) for v in (CX - half, CY - half - 4, CX + half, CY + half - 4))
icon = emblem.crop(box).resize((128, 128), Image.LANCZOS)
write_tga(os.path.join(ROOT, "DocksForever", "Media", "Logo.tga"), icon)
icon.resize((256, 256), Image.NEAREST).save(os.path.join(MEDIA, "icon_preview.png"))
print("ok")
