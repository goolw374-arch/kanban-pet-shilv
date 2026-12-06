# -*- coding: utf-8 -*-
"""遛鸟素材：红雀（cardinal）+ 竹鸟笼，两帧（鸟头/翅膀小幅动）。"""
import os
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "assets-bird")
os.makedirs(OUT, exist_ok=True)
S = 4  # 超采样

RED = (206, 60, 52, 255)
RED_D = (162, 40, 36, 255)
RED_L = (236, 116, 92, 255)
MASK = (38, 38, 42, 255)
BEAK = (243, 166, 62, 255)
BAMBOO = (198, 158, 96, 255)
BAMBOO_D = (138, 100, 52, 255)
BAMBOO_L = (224, 194, 142, 255)


def canvas(w, h):
    return Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))


def P(x, y):
    return (x * S, y * S)


def bar(d, x0, y0, x1, y1, color, w):
    d.line([P(x0, y0), P(x1, y1)], fill=color, width=int(w * S))
    r = w * S / 2.0
    for (x, y) in (P(x0, y0), P(x1, y1)):
        d.ellipse([x - r, y - r, x + r, y + r], fill=color)


def bird(d, cx, cy, sc, flap=0.0, sing=False):
    def Q(x, y):
        return P(cx + x * sc, cy + y * sc)

    def el(x0, y0, x1, y1, fill):
        d.ellipse([Q(x0, y0), Q(x1, y1)], fill=fill)

    # 尾羽
    d.polygon([Q(-7, 2), Q(-22, 10), Q(-21, 15), Q(-6, 8)], fill=RED_D)
    d.polygon([Q(-8, 4), Q(-20, 13), Q(-19, 16), Q(-7, 9)], fill=(140, 32, 30, 255))
    # 身体
    el(-11, -9, 11, 11, RED)
    el(-7, 0, 8, 10, RED_L)          # 腹部
    # 头
    el(-9, -19, 9, -2, RED)
    # 尖冠
    d.polygon([Q(-6, -16), Q(-4, -31), Q(0, -18)], fill=RED)
    d.polygon([Q(-1, -18), Q(3, -29), Q(6, -16)], fill=RED_D)
    # 面罩 + 喙
    d.polygon([Q(3, -12), Q(12.5, -10), Q(12.5, -3), Q(3, -4.5)], fill=MASK)
    d.polygon([Q(12, -11), Q(19, -7.5), Q(12, -4)], fill=BEAK)
    d.polygon([Q(12, -7.5), Q(19, -7.5), Q(12, -5)], fill=(208, 126, 36, 255))
    # 眼
    el(5, -15.5, 8.4, -11.5, (252, 248, 242, 255))
    el(6.1, -14.6, 7.7, -12.6, (26, 26, 30, 255))
    # 翅膀
    wy = -3.5 - flap * 5.0
    d.polygon([Q(-9, wy - 2), Q(3, wy - 1), Q(4, wy + 6), Q(-8, wy + 6.6)], fill=RED_D)
    for k in (0, 1):
        d.line([Q(-6 + k * 4, wy + 1.6), Q(1 + k * 3, wy + 2.2)], fill=(132, 30, 28, 255), width=int(0.8 * S))
    # 爪
    for dx in (-3.5, 2.5):
        d.line([Q(dx, 10.4), Q(dx - 0.5, 14)], fill=(86, 60, 36, 255), width=int(1.3 * S))
        d.line([Q(dx - 0.5, 14), Q(dx + 2.4, 14.2)], fill=(86, 60, 36, 255), width=int(1.0 * S))
    # 唱歌时的嘴张开
    if sing:
        d.polygon([Q(12, -9.4), Q(18, -7.2), Q(12, -5.6)], fill=(60, 30, 24, 255))


def cage(name, flap=0.0):
    W, H = 200, 250
    img = canvas(W, H)
    d = ImageDraw.Draw(img)
    cx = 100
    top, bot = 56, 202
    left, right = cx - 60, cx + 60

    # 笼身内衬：不透明浅色垫底，避免隔着笼条看见身体（看着像穿模）
    d.rounded_rectangle([P(left + 1, top + 2), P(right - 1, bot - 6)], radius=int(16 * S),
                        fill=(246, 236, 214, 208))
    d.rounded_rectangle([P(left + 6, top + 8), P(right - 6, bot - 12)], radius=int(12 * S),
                        fill=(238, 226, 200, 216))

    # 站棍（在鸟后面）
    bar(d, cx - 44, 158, cx + 44, 154, BAMBOO_D, 3.4)
    bar(d, cx - 44, 158, cx - 47, 166, BAMBOO_D, 2.2)
    bar(d, cx + 44, 154, cx + 47, 162, BAMBOO_D, 2.2)

    # 笼里的小红雀（画在笼条后面，才像关在里头）
    bird(d, cx - 8, 142, 1.15, flap=flap, sing=(flap > 0.5))

    # 立柱
    bar(d, left, top, left - 3, bot, BAMBOO, 3.2)
    bar(d, right, top, right + 3, bot, BAMBOO, 3.2)
    # 竖栏
    for i in range(1, 9):
        x = left + (right - left) * i / 9.0
        d.line([P(x, top + 2), P(x, bot)], fill=(168, 126, 70, 240), width=int(1.9 * S))
    # 顶部横梁（双梁）+ 底部箍
    bar(d, left - 4, top, right + 4, top, BAMBOO_D, 3.4)
    bar(d, left - 2, top - 6, right + 2, top - 6, BAMBOO, 2.6)
    d.ellipse([P(cx - 9, top - 15), P(cx + 9, top - 3)], fill=BAMBOO_L)
    bar(d, left - 4, bot - 7, right + 4, bot - 7, BAMBOO_D, 3.0)

    # 底座
    d.ellipse([P(cx - 66, bot - 10), P(cx + 66, bot + 8)], fill=BAMBOO_D)
    d.ellipse([P(cx - 64, bot - 14), P(cx + 64, bot + 2)], fill=BAMBOO_L)
    d.ellipse([P(cx - 56, bot - 12), P(cx + 56, bot - 3)], fill=(238, 224, 198, 255))
    d.arc([P(cx - 64, bot - 14), P(cx + 64, bot + 2)], 0, 360, fill=BAMBOO_D, width=int(1.4 * S))

    # 挂钩 + 提手
    d.arc([P(cx - 11, 4), P(cx + 11, 26)], 190, 350, fill=BAMBOO_D, width=int(2.6 * S))
    bar(d, cx - 9, 22, left + 12, top + 2, BAMBOO_D, 2.4)
    bar(d, cx + 9, 22, right - 12, top + 2, BAMBOO_D, 2.4)

    img = img.filter(ImageFilter.SMOOTH)

    # 往上加一段"提绳 + 圆环"，让笼子看起来是被手提着（而不是凭空吊着）
    PAD = 50
    out = canvas(W, H + PAD)
    out.alpha_composite(img, (0, PAD * S))
    d2 = ImageDraw.Draw(out)
    bar(d2, cx, 6, cx, PAD + 24, BAMBOO_D, 2.6)
    d2.ellipse([P(cx - 5, 1), P(cx + 5, 11)], fill=BAMBOO_L)
    d2.ellipse([P(cx - 5, 1), P(cx + 5, 11)], outline=BAMBOO_D, width=int(1.2 * S))
    out.resize((W // 2, (H + PAD) // 2), Image.LANCZOS).save(os.path.join(OUT, name))
    print("saved", name)


if __name__ == "__main__":
    cage("cage-1.png", 0.0)
    cage("cage-2.png", 1.0)
