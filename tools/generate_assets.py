#!/usr/bin/env python3
"""
Generate transparent PNG sprites (5-head-tall anime bishoujo units, enemies, bases)
and 3 panoramic backgrounds for Stella Frontline (Godot 4.3 Web TD).
Uses 2x supersampling for crisp anti-aliased cel-shaded visuals.
"""
import math
import os
import random
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUTLINE = (24, 22, 38, 255)


def ensure_dir(path: str) -> None:
    os.makedirs(path, exist_ok=True)


def lerp_color(c1, c2, t: float):
    return tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(len(c1)))


def draw_gradient_bg(img: Image.Image, top_col, mid_col, bot_col, horizon_y: int) -> None:
    w, h = img.size
    draw = ImageDraw.Draw(img)
    for y in range(h):
        if y < horizon_y:
            t = y / max(horizon_y, 1)
            c = lerp_color(top_col, mid_col, t)
        else:
            t = (y - horizon_y) / max(h - horizon_y, 1)
            c = lerp_color(mid_col, bot_col, t)
        draw.line([(0, y), (w, y)], fill=c)


def generate_backgrounds() -> None:
    bg_dir = os.path.join(ROOT, "assets", "backgrounds")
    ensure_dir(bg_dir)
    w, h = 2400, 720
    road_y = 460

    # --- Stage 1: 翠玉の草原 × 浮遊結晶島 × 遠景SFタワー ---
    img = Image.new("RGBA", (w, h))
    draw_gradient_bg(img, (44, 118, 220, 255), (140, 214, 252, 255), (205, 240, 255, 255), road_y)
    d = ImageDraw.Draw(img, "RGBA")

    # 雲
    rng = random.Random(101)
    for _ in range(18):
        cx = rng.randint(40, w - 40)
        cy = rng.randint(55, 230)
        rx = rng.randint(70, 160)
        ry = rng.randint(24, 48)
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(255, 255, 255, 195))
        d.ellipse([cx - rx * 0.6, cy - ry * 1.4, cx + rx * 0.5, cy + ry * 0.4], fill=(255, 255, 255, 215))

    # 遠景SFタワー群
    for x in range(120, w - 100, 190):
        th = rng.randint(150, 290)
        tw = rng.randint(42, 74)
        d.rectangle([x, road_y - th, x + tw, road_y], fill=(120, 152, 204, 160), outline=(92, 122, 178, 180), width=2)
        for wy in range(road_y - th + 18, road_y - 24, 22):
            d.rectangle([x + 10, wy, x + tw - 10, wy + 7], fill=(170, 245, 255, 170))

    # 浮遊結晶島
    for fx, fy, fs in [(520, 175, 1.0), (1250, 130, 1.25), (1920, 185, 0.95)]:
        pts = [(fx - 95 * fs, fy), (fx + 95 * fs, fy), (fx + 45 * fs, fy + 68 * fs), (fx, fy + 105 * fs), (fx - 52 * fs, fy + 60 * fs)]
        d.polygon(pts, fill=(108, 126, 168, 235), outline=OUTLINE)
        d.ellipse([fx - 98 * fs, fy - 18 * fs, fx + 98 * fs, fy + 22 * fs], fill=(92, 206, 128, 255), outline=OUTLINE, width=3)
        # クリスタル
        cpts = [(fx, fy - 76 * fs), (fx + 22 * fs, fy - 10 * fs), (fx, fy + 6 * fs), (fx - 22 * fs, fy - 10 * fs)]
        d.polygon(cpts, fill=(120, 240, 255, 235), outline=(240, 255, 255, 255))

    # 丘陵
    for i in range(6):
        hx = i * 480
        d.ellipse([hx - 240, road_y - 115, hx + 460, road_y + 120], fill=(74, 182, 108, 255))
    for i in range(7):
        hx = i * 410 - 100
        d.ellipse([hx - 180, road_y - 68, hx + 360, road_y + 110], fill=(98, 204, 118, 255))

    # バトルレーン（石畳＋草原エッジ）
    d.rectangle([0, road_y, w, h], fill=(182, 168, 142, 255))
    d.rectangle([0, road_y, w, road_y + 18], fill=(104, 212, 116, 255))
    d.rectangle([0, road_y + 18, w, road_y + 24], fill=(76, 148, 86, 255))
    for sx in range(0, w, 120):
        d.rounded_rectangle([sx + 8, road_y + 38, sx + 106, road_y + 128], radius=12, fill=(198, 186, 162, 255), outline=(156, 142, 120, 255), width=2)
    d.rectangle([0, road_y + 148, w, h], fill=(72, 142, 82, 255))
    img.save(os.path.join(bg_dir, "bg_stage1.png"))

    # --- Stage 2: 蒼穹のサイバーシティ ---
    img = Image.new("RGBA", (w, h))
    draw_gradient_bg(img, (12, 18, 52, 255), (28, 44, 108, 255), (56, 36, 118, 255), road_y)
    d = ImageDraw.Draw(img, "RGBA")
    rng = random.Random(202)
    for _ in range(130):
        sx, sy = rng.randint(0, w), rng.randint(10, 300)
        r = rng.choice([1, 2, 2, 3])
        d.ellipse([sx - r, sy - r, sx + r, sy + r], fill=(220, 240, 255, rng.randint(140, 255)))
    # ネオン高層ビル
    for x in range(0, w, 110):
        bh = rng.randint(140, 340)
        bw = rng.randint(76, 104)
        col = rng.choice([(24, 34, 72, 245), (30, 28, 68, 245), (20, 42, 78, 245)])
        neon = rng.choice([(45, 245, 255, 230), (255, 95, 215, 230), (140, 120, 255, 230)])
        d.rectangle([x, road_y - bh, x + bw, road_y], fill=col, outline=neon, width=2)
        for wy in range(road_y - bh + 20, road_y - 16, 20):
            if rng.random() > 0.25:
                d.rectangle([x + 12, wy, x + bw - 12, wy + 7], fill=neon)
    # サイバーデッキ道路
    d.rectangle([0, road_y, w, h], fill=(32, 38, 64, 255))
    d.line([(0, road_y + 4), (w, road_y + 4)], fill=(65, 240, 255, 255), width=6)
    d.line([(0, road_y + 145), (w, road_y + 145)], fill=(255, 88, 215, 255), width=4)
    for gx in range(0, w, 90):
        d.line([(gx, road_y + 8), (gx - 40, h)], fill=(70, 180, 255, 90), width=2)
    img.save(os.path.join(bg_dir, "bg_stage2.png"))

    # --- Stage 3: 時空の狭間・最終決戦 ---
    img = Image.new("RGBA", (w, h))
    draw_gradient_bg(img, (34, 10, 56, 255), (104, 24, 88, 255), (175, 58, 72, 255), road_y)
    d = ImageDraw.Draw(img, "RGBA")
    rng = random.Random(303)
    # 次元オーロラ・リング
    for cx, cy, r, col in [(1200, 210, 190, (255, 130, 220, 85)), (1200, 210, 135, (120, 235, 255, 120)), (1200, 210, 80, (255, 240, 170, 180))]:
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col)
    for _ in range(150):
        sx, sy = rng.randint(0, w), rng.randint(10, 380)
        d.ellipse([sx - 2, sy - 2, sx + 2, sy + 2], fill=(255, 235, 200, rng.randint(120, 255)))
    # 浮遊クリスタル遺跡
    for x in range(150, w - 100, 260):
        rh = rng.randint(120, 240)
        d.polygon([(x, road_y), (x + 28, road_y - rh), (x + 62, road_y - rh + 24), (x + 86, road_y)], fill=(54, 26, 72, 230), outline=(255, 130, 205, 180))
    # 時空石畳
    d.rectangle([0, road_y, w, h], fill=(48, 28, 62, 255))
    d.line([(0, road_y + 4), (w, road_y + 4)], fill=(255, 165, 90, 255), width=6)
    for sx in range(0, w, 110):
        d.rounded_rectangle([sx + 8, road_y + 24, sx + 96, road_y + 130], radius=10, fill=(68, 38, 86, 255), outline=(195, 105, 220, 160), width=2)
    img.save(os.path.join(bg_dir, "bg_stage3.png"))


def draw_bishoujo(
    filename: str,
    hair_main,
    hair_dark,
    eye_col,
    outfit_main,
    outfit_sub,
    accent,
    style: str,
) -> None:
    """
    Draw a cute 5-head-tall anime bishoujo sprite facing LEFT on transparent background.
    Canvas 720x960 downsampled 2x to 360x480 for crisp anti-aliasing.
    """
    W, H = 720, 960
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")

    skin = (255, 232, 218, 255)
    skin_shadow = (238, 200, 186, 255)
    cx = 375
    head_cy = 235
    head_r = 92  # ~5-head-tall proportion across ~860px body height

    # --- 背面パーツ（翼・後ろ髪・マント） ---
    if style == "angel":
        # 光の翼（左右に大きく展開）
        for side in (-1, 1):
            for i in range(4):
                wy = 340 + i * 48
                wx = cx + side * (120 + i * 32)
                pts = [
                    (cx + side * 26, 385 + i * 16),
                    (wx + side * 115, wy - 48),
                    (wx + side * 85, wy + 16),
                    (cx + side * 32, 435 + i * 18),
                ]
                d.polygon(pts, fill=(255, 245, 255, 220), outline=accent)
        # 光輪（ヘイロー）
        d.ellipse([cx - 88, head_cy - 148, cx + 88, head_cy - 102], outline=(255, 232, 120, 255), width=10)

    if style == "twintail":
        # ツインテール（左・右に流れる）
        d.polygon([(cx + 55, head_cy - 10), (cx + 175, head_cy + 75), (cx + 150, head_cy + 265), (cx + 75, head_cy + 180)], fill=hair_main, outline=OUTLINE)
        d.polygon([(cx - 62, head_cy - 6), (cx - 165, head_cy + 95), (cx - 125, head_cy + 245), (cx - 65, head_cy + 150)], fill=hair_dark, outline=OUTLINE)
    elif style == "long" or style == "angel":
        d.polygon([(cx - 95, head_cy + 10), (cx + 108, head_cy + 10), (cx + 135, head_cy + 390), (cx - 85, head_cy + 360)], fill=hair_dark, outline=OUTLINE)
    elif style == "ponytail":
        d.polygon([(cx + 68, head_cy - 28), (cx + 195, head_cy + 45), (cx + 165, head_cy + 290), (cx + 85, head_cy + 205)], fill=hair_main, outline=OUTLINE)

    # --- 脚（5頭身バランス） ---
    # 後ろ脚
    d.rounded_rectangle([cx + 14, 625, cx + 64, 860], radius=22, fill=skin_shadow, outline=OUTLINE, width=6)
    # 前脚
    d.rounded_rectangle([cx - 56, 625, cx - 4, 865], radius=22, fill=skin, outline=OUTLINE, width=6)
    # サイハイソックス＆ブーツ
    for lx in (cx - 58, cx + 12):
        d.rounded_rectangle([lx, 735, lx + 54, 888], radius=16, fill=outfit_sub, outline=OUTLINE, width=6)
        d.rounded_rectangle([lx - 18, 845, lx + 56, 902], radius=18, fill=outfit_main, outline=OUTLINE, width=6)
        d.line([(lx, 752), (lx + 52, 752)], fill=accent, width=6)

    # --- 胴体＆スカート ---
    # スカート
    skirt_pts = [(cx - 58, 495), (cx + 62, 495), (cx + 115, 650), (cx - 110, 650)]
    d.polygon(skirt_pts, fill=outfit_main, outline=OUTLINE)
    d.line([(cx - 102, 626), (cx + 108, 626)], fill=accent, width=10)
    # 上半身
    torso_pts = [(cx - 48, 355), (cx + 52, 355), (cx + 62, 505), (cx - 58, 505)]
    d.polygon(torso_pts, fill=outfit_sub, outline=OUTLINE)
    # 胸元のリボン/アーマープレート
    d.polygon([(cx - 32, 372), (cx + 34, 372), (cx + 18, 442), (cx - 18, 442)], fill=outfit_main, outline=OUTLINE)
    d.ellipse([cx - 16, 392, cx + 16, 424], fill=accent, outline=OUTLINE, width=4)

    # 首
    d.rectangle([cx - 18, 315, cx + 20, 362], fill=skin_shadow, outline=OUTLINE, width=5)

    # --- 腕＆武器（左向きに構える） ---
    # 後ろ腕
    d.rounded_rectangle([cx + 32, 372, cx + 76, 515], radius=18, fill=skin_shadow, outline=OUTLINE, width=6)
    # 前腕（左へ伸ばす）
    d.polygon([(cx - 36, 378), (cx - 128, 455), (cx - 105, 496), (cx - 16, 425)], fill=skin, outline=OUTLINE)

    # 武器描画
    if style == "twintail":
        # 光の剣（アリア）
        d.polygon([(cx - 125, 468), (cx - 295, 250), (cx - 255, 232), (cx - 95, 445)], fill=(190, 240, 255, 255), outline=OUTLINE)
        d.line([(cx - 120, 455), (cx - 275, 248)], fill=(255, 255, 255, 240), width=8)
        d.rounded_rectangle([cx - 155, 435, cx - 80, 468], radius=8, fill=accent, outline=OUTLINE, width=5)
    elif style == "short":
        # プラズマライフル（ミコト）
        d.rounded_rectangle([cx - 310, 420, cx - 65, 472], radius=12, fill=(38, 46, 68, 255), outline=OUTLINE, width=6)
        d.rectangle([cx - 295, 438, cx - 100, 454], fill=accent)
        d.ellipse([cx - 325, 426, cx - 285, 466], fill=(160, 255, 255, 230), outline=accent, width=4)
    elif style == "ponytail":
        # パワードアーマー大型シールド（イージス）
        shield_pts = [(cx - 210, 355), (cx - 95, 345), (cx - 88, 635), (cx - 155, 690), (cx - 218, 610)]
        d.polygon(shield_pts, fill=outfit_main, outline=OUTLINE)
        d.polygon([(cx - 190, 390), (cx - 118, 384), (cx - 114, 595), (cx - 154, 635), (cx - 194, 578)], fill=accent, outline=OUTLINE)
    elif style == "long":
        # 三日月魔法杖（ルナ）
        d.line([(cx - 120, 680), (cx - 195, 260)], fill=(190, 145, 72, 255), width=14)
        d.ellipse([cx - 252, 195, cx - 142, 305], fill=(255, 224, 110, 255), outline=OUTLINE, width=6)
        d.ellipse([cx - 224, 205, cx - 132, 288], fill=(0, 0, 0, 0))
        d.ellipse([cx - 212, 238, cx - 178, 272], fill=accent, outline=(255, 255, 255, 255), width=4)
    elif style == "angel":
        # 時空ランス（セレスティア）
        d.polygon([(cx - 70, 470), (cx - 335, 375), (cx - 340, 345), (cx - 65, 435)], fill=(255, 230, 250, 255), outline=OUTLINE)
        d.line([(cx - 80, 452), (cx - 330, 360)], fill=accent, width=10)
        d.ellipse([cx - 175, 405, cx - 115, 465], fill=(255, 235, 130, 255), outline=OUTLINE, width=5)

    # --- 頭部（アニメ顔・左向き3/4） ---
    d.ellipse([cx - head_r, head_cy - head_r, cx + head_r, head_cy + head_r], fill=skin, outline=OUTLINE, width=6)

    # ほっぺのチーク
    d.ellipse([cx - 68, head_cy + 26, cx - 38, head_cy + 44], fill=(255, 148, 165, 135))
    d.ellipse([cx + 4, head_cy + 26, cx + 34, head_cy + 44], fill=(255, 148, 165, 135))

    # 大きなアニメ瞳（左寄り）
    for ex, ew in [(cx - 46, 20), (cx + 12, 24)]:
        ey = head_cy + 6
        d.ellipse([ex - ew, ey - 26, ex + ew, ey + 24], fill=(255, 255, 255, 255), outline=OUTLINE, width=4)
        d.ellipse([ex - ew + 4, ey - 20, ex + ew - 6, ey + 20], fill=eye_col)
        d.ellipse([ex - ew + 9, ey - 10, ex + ew - 11, ey + 10], fill=(25, 20, 45, 255))
        # ハイライト
        d.ellipse([ex - ew + 6, ey - 17, ex - ew + 16, ey - 7], fill=(255, 255, 255, 255))
        d.ellipse([ex + 2, ey + 6, ex + 9, ey + 13], fill=(255, 255, 255, 230))
        # まつ毛
        d.arc([ex - ew - 3, ey - 30, ex + ew + 3, ey + 10], 195, 345, fill=OUTLINE, width=7)

    # 笑顔の口
    d.arc([cx - 32, head_cy + 36, cx - 2, head_cy + 58], 10, 170, fill=(210, 95, 110, 255), width=5)

    # 前髪＆サイドヘア
    d.chord([cx - head_r - 8, head_cy - head_r - 12, cx + head_r + 12, head_cy + 20], 180, 360, fill=hair_main, outline=OUTLINE, width=6)
    bangs = [
        (cx - 94, head_cy - 18), (cx - 64, head_cy - 6), (cx - 48, head_cy - 44),
        (cx - 22, head_cy + 4), (cx + 2, head_cy - 42), (cx + 26, head_cy + 6),
        (cx + 56, head_cy - 36), (cx + 98, head_cy - 12), (cx + 84, head_cy - 84), (cx - 84, head_cy - 84)
    ]
    d.polygon(bangs, fill=hair_main, outline=OUTLINE)
    # 髪ハイライト
    d.arc([cx - 65, head_cy - 68, cx + 65, head_cy - 18], 200, 340, fill=(255, 255, 255, 175), width=8)

    # 頭飾り
    if style == "long":
        # 魔女帽子
        d.ellipse([cx - 145, head_cy - 108, cx + 145, head_cy - 54], fill=outfit_main, outline=OUTLINE, width=6)
        d.polygon([(cx - 82, head_cy - 82), (cx + 95, head_cy - 82), (cx + 42, head_cy - 225)], fill=outfit_main, outline=OUTLINE)
        d.line([(cx - 72, head_cy - 86), (cx + 82, head_cy - 86)], fill=accent, width=10)
    elif style == "short":
        # サイバーバイザーヘッドセット
        d.rounded_rectangle([cx - 88, head_cy - 76, cx + 82, head_cy - 42], radius=14, fill=(32, 42, 68, 235), outline=accent, width=5)
    elif style == "twintail":
        # リボン
        d.ellipse([cx + 48, head_cy - 68, cx + 92, head_cy - 28], fill=accent, outline=OUTLINE, width=5)

    out = img.resize((360, 480), Image.Resampling.LANCZOS)
    out.save(os.path.join(ROOT, "assets", "units", filename))


def generate_enemies() -> None:
    unit_dir = os.path.join(ROOT, "assets", "units")
    ensure_dir(unit_dir)

    # 1. スライムドローン（右向き）
    img = Image.new("RGBA", (640, 640), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse([100, 210, 540, 560], fill=(48, 208, 128, 240), outline=OUTLINE, width=10)
    d.ellipse([145, 245, 490, 430], fill=(110, 250, 175, 150))
    # サイバーバイザーアイ（右向き）
    d.rounded_rectangle([320, 315, 510, 395], radius=24, fill=(24, 30, 48, 255), outline=(140, 255, 200, 255), width=6)
    d.ellipse([365, 336, 415, 376], fill=(255, 70, 95, 255))
    d.ellipse([445, 336, 490, 376], fill=(255, 70, 95, 255))
    # アンテナ
    d.line([(310, 210), (260, 115)], fill=OUTLINE, width=10)
    d.ellipse([235, 88, 285, 138], fill=(255, 90, 110, 255), outline=OUTLINE, width=6)
    img.resize((320, 320), Image.Resampling.LANCZOS).save(os.path.join(unit_dir, "enemy_slime_drone.png"))

    # 2. ダークナイト・オートマタ（右向き）
    img = Image.new("RGBA", (720, 840), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    # 脚
    d.rounded_rectangle([240, 560, 325, 790], radius=18, fill=(44, 38, 60, 255), outline=OUTLINE, width=8)
    d.rounded_rectangle([385, 560, 470, 790], radius=18, fill=(56, 48, 74, 255), outline=OUTLINE, width=8)
    # 鎧胴体
    d.polygon([(205, 290), (505, 290), (470, 585), (240, 585)], fill=(54, 42, 74, 255), outline=OUTLINE)
    d.polygon([(295, 345), (425, 345), (395, 485), (325, 485)], fill=(230, 52, 96, 255), outline=OUTLINE)
    # 兜
    d.rounded_rectangle([255, 120, 465, 295], radius=40, fill=(42, 34, 58, 255), outline=OUTLINE, width=8)
    d.polygon([(265, 145), (205, 48), (315, 125)], fill=(215, 48, 86, 255), outline=OUTLINE)
    d.polygon([(455, 145), (515, 48), (405, 125)], fill=(215, 48, 86, 255), outline=OUTLINE)
    d.rectangle([315, 195, 455, 230], fill=(255, 58, 88, 255))
    # 大剣（右へ構える）
    d.polygon([(475, 415), (695, 210), (705, 265), (505, 460)], fill=(195, 55, 92, 255), outline=OUTLINE)
    img.resize((360, 420), Image.Resampling.LANCZOS).save(os.path.join(unit_dir, "enemy_dark_knight.png"))

    # 3. クリムゾン・ワイバーンメカ（ボス・右向き）
    img = Image.new("RGBA", (880, 840), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    # 翼
    d.polygon([(340, 380), (60, 95), (260, 170), (140, 340), (350, 460)], fill=(185, 34, 52, 255), outline=OUTLINE)
    d.polygon([(350, 390), (110, 165), (235, 235), (195, 340)], fill=(255, 115, 65, 220))
    # 尻尾
    d.polygon([(250, 565), (45, 645), (125, 700), (310, 620)], fill=(90, 26, 44, 255), outline=OUTLINE)
    # 胴体
    d.ellipse([240, 330, 610, 660], fill=(142, 28, 46, 255), outline=OUTLINE, width=10)
    d.ellipse([365, 410, 535, 560], fill=(255, 175, 55, 230), outline=OUTLINE, width=6)
    # 竜頭（右向き）
    d.polygon([(495, 250), (795, 290), (830, 375), (675, 425), (510, 405)], fill=(165, 30, 48, 255), outline=OUTLINE)
    d.polygon([(575, 262), (485, 155), (630, 252)], fill=(255, 200, 75, 255), outline=OUTLINE)
    d.ellipse([650, 305, 718, 348], fill=(255, 245, 95, 255), outline=OUTLINE, width=5)
    # 脚
    d.rounded_rectangle([320, 620, 410, 795], radius=20, fill=(75, 24, 42, 255), outline=OUTLINE, width=8)
    d.rounded_rectangle([475, 620, 565, 795], radius=20, fill=(95, 28, 48, 255), outline=OUTLINE, width=8)
    img.resize((440, 420), Image.Resampling.LANCZOS).save(os.path.join(unit_dir, "enemy_wyvern_mech.png"))


def generate_towers() -> None:
    t_dir = os.path.join(ROOT, "assets", "towers")
    ensure_dir(t_dir)

    # 味方拠点: 星晶の砦
    img = Image.new("RGBA", (600, 760), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    d.rounded_rectangle([110, 290, 490, 720], radius=24, fill=(228, 238, 252, 255), outline=OUTLINE, width=10)
    d.polygon([(140, 290), (300, 70), (460, 290)], fill=(75, 158, 248, 255), outline=OUTLINE)
    # 発光クリスタルコア
    d.polygon([(300, 145), (355, 245), (300, 345), (245, 245)], fill=(110, 248, 255, 255), outline=(255, 255, 255, 255))
    # 門
    d.chord([210, 510, 390, 790], 180, 360, fill=(48, 66, 118, 255), outline=OUTLINE, width=8)
    d.rectangle([210, 640, 390, 720], fill=(48, 66, 118, 255), outline=OUTLINE, width=8)
    # スターライト砲口
    d.rounded_rectangle([48, 365, 145, 435], radius=14, fill=(65, 215, 255, 255), outline=OUTLINE, width=8)
    img.resize((300, 380), Image.Resampling.LANCZOS).save(os.path.join(t_dir, "ally_base.png"))

    # 敵拠点: 暗黒要塞
    img = Image.new("RGBA", (600, 760), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    d.polygon([(90, 720), (130, 240), (470, 240), (510, 720)], fill=(48, 34, 62, 255), outline=OUTLINE)
    d.polygon([(120, 240), (190, 95), (260, 240)], fill=(150, 28, 56, 255), outline=OUTLINE)
    d.polygon([(340, 240), (410, 95), (480, 240)], fill=(150, 28, 56, 255), outline=OUTLINE)
    d.ellipse([225, 285, 375, 435], fill=(255, 62, 85, 255), outline=OUTLINE, width=8)
    d.ellipse([265, 325, 335, 395], fill=(255, 230, 120, 255))
    d.rectangle([220, 540, 380, 720], fill=(24, 16, 32, 255), outline=(220, 58, 86, 255), width=6)
    img.resize((300, 380), Image.Resampling.LANCZOS).save(os.path.join(t_dir, "enemy_base.png"))


def main() -> None:
    ensure_dir(os.path.join(ROOT, "assets", "units"))
    generate_backgrounds()
    # 5体の5頭身美少女ユニット
    draw_bishoujo(
        "ally_aria.png",
        hair_main=(255, 216, 108, 255),
        hair_dark=(222, 174, 68, 255),
        eye_col=(62, 165, 255, 255),
        outfit_main=(62, 128, 232, 255),
        outfit_sub=(242, 248, 255, 255),
        accent=(110, 225, 255, 255),
        style="twintail",
    )
    draw_bishoujo(
        "ally_mikoto.png",
        hair_main=(56, 78, 148, 255),
        hair_dark=(34, 48, 98, 255),
        eye_col=(42, 238, 245, 255),
        outfit_main=(34, 40, 62, 255),
        outfit_sub=(52, 64, 96, 255),
        accent=(40, 245, 255, 255),
        style="short",
    )
    draw_bishoujo(
        "ally_aegis.png",
        hair_main=(225, 232, 248, 255),
        hair_dark=(172, 184, 212, 255),
        eye_col=(255, 185, 58, 255),
        outfit_main=(238, 242, 252, 255),
        outfit_sub=(78, 92, 138, 255),
        accent=(255, 206, 74, 255),
        style="ponytail",
    )
    draw_bishoujo(
        "ally_luna.png",
        hair_main=(196, 148, 252, 255),
        hair_dark=(142, 92, 212, 255),
        eye_col=(188, 98, 255, 255),
        outfit_main=(84, 46, 148, 255),
        outfit_sub=(132, 78, 198, 255),
        accent=(255, 222, 108, 255),
        style="long",
    )
    draw_bishoujo(
        "ally_celestia.png",
        hair_main=(255, 196, 232, 255),
        hair_dark=(222, 138, 196, 255),
        eye_col=(255, 95, 178, 255),
        outfit_main=(248, 242, 255, 255),
        outfit_sub=(255, 138, 206, 255),
        accent=(255, 215, 102, 255),
        style="angel",
    )
    generate_enemies()
    generate_towers()
    print("Generated all game assets successfully!")


if __name__ == "__main__":
    main()
