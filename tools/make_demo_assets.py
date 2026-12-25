"""Draws the demo's sprites and synthesises its sounds. Everything is original.

Usage: python tools/make_demo_assets.py <output folder, e.g. csharp/demo/assets>
Needs Pillow and NumPy. Only needed to change the demo's art.
"""
import math
import sys
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)
S = 4  # supersampling
W, H = 208, 144
FEET = (104, 126)
INK = (24, 20, 37, 255)


class Canvas:
    """Collects shapes, then draws all outlines behind all fills."""

    def __init__(self, w=W, h=H):
        self.size, self.parts, self.under = (w, h), [], []

    def line(self, points, width, color):
        self.parts.append(("line", points, width, color))

    def disc(self, c, r, color):
        self.parts.append(("line", [c, c], r * 2, color))

    def poly(self, points, color, outline=True):
        self.parts.append(("poly", points, outline, color))

    def _stroke(self, d, points, width, color):
        pts = [(x * S, y * S) for x, y in points]
        w = width * S
        if len(pts) > 1 and pts[0] != pts[-1]:
            d.line(pts, fill=color, width=int(w), joint="curve")
        for x, y in pts:
            d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=color)

    def render(self):
        img = Image.new("RGBA", (self.size[0] * S, self.size[1] * S))
        for points, color in self.under:
            layer = Image.new("RGBA", img.size)
            ImageDraw.Draw(layer).polygon([(x * S, y * S) for x, y in points], fill=color)
            img = Image.alpha_composite(img, layer)
        d = ImageDraw.Draw(img)
        for kind, points, extra, _ in self.parts:
            if kind == "line":
                self._stroke(d, points, extra + 4, INK)
            elif extra:
                self._stroke(d, list(points) + [points[0]], 4, INK)
                d.line([(x * S, y * S) for x, y in [*points, points[0]]], fill=INK, width=4 * S)
        for kind, points, extra, color in self.parts:
            if kind == "line":
                self._stroke(d, points, extra, color)
            else:
                d.polygon([(x * S, y * S) for x, y in points], fill=color)
        return img.resize(self.size, Image.LANCZOS)


def polar(origin, angle, length):
    a = math.radians(angle)
    return origin[0] + math.cos(a) * length, origin[1] + math.sin(a) * length


def shade(c, f):
    return tuple(int(v * f) for v in c[:3]) + (255,)


HERO = dict(body=(58, 190, 178), skin=(255, 224, 178), trim=(255, 183, 77), blade=(236, 244, 255),
            arc=(200, 255, 248, 150), scarf=True, blade_len=40, blade_w=5, scale=1.0)
BRUTE = dict(body=(214, 72, 72), skin=(122, 52, 78), trim=(92, 60, 80), blade=(170, 122, 84),
             arc=(255, 190, 150, 140), scarf=False, blade_len=34, blade_w=11, scale=1.15)


def figure(look, lean=0, hip=0, dx=0, legs=((80, 90), (105, 100)), arm=(60, 30), back=(120, 90),
           blade=-50, arc=None, tail=170, eye=True):
    """Angles in degrees: 0 points forward, 90 down. Legs and arms are (upper, lower)."""
    k = look["scale"]
    body, skin, trim = look["body"], look["skin"], look["trim"]
    c = Canvas()
    pelvis = (FEET[0] + dx, FEET[1] - 33 * k + hip)
    neck = polar(pelvis, -90 + lean, 23 * k)
    head = polar(neck, -90 + lean * 1.2, 12 * k)
    shoulder = polar(neck, 90 + lean, 4 * k)

    if arc:
        start, end, radius = arc
        steps = [start + (end - start) * i / 18 for i in range(19)]
        outer = [polar(shoulder, a, radius) for a in steps]
        inner = [polar(shoulder, a, radius * (0.93 - 0.5 * i / 18)) for i, a in enumerate(steps)]
        c.under.append((outer + inner[::-1], look["arc"]))

    if look["scarf"]:
        t1 = polar(neck, tail, 15)
        c.line([neck, t1, polar(t1, tail + 18, 12)], 6, trim)

    b1 = polar(shoulder, back[0], 11 * k)
    c.line([shoulder, b1, polar(b1, back[1], 11 * k)], 6 * k, shade(body, 0.7))
    for (upper, lower), f in zip(legs[::-1], (0.55, 0.75)):
        knee = polar(pelvis, upper, 16 * k)
        foot = polar(knee, lower, 15 * k)
        c.line([pelvis, knee, foot], 7 * k, shade(body, f))
        c.line([foot, (foot[0] + 4 * k, foot[1])], 6 * k, shade(trim, 0.8))
    c.line([pelvis, neck], 15 * k, body)
    c.disc(head, 10.5 * k, skin)
    band = [polar(head, 180 + lean, 9 * k), polar(head, lean, 9 * k)]
    c.line([(band[0][0], band[0][1] - 3 * k), (band[1][0], band[1][1] - 3 * k)], 4 * k, trim)
    if eye:
        c.poly([(head[0] + 4 * k, head[1]), (head[0] + 8 * k, head[1]), (head[0] + 8 * k, head[1] + 4 * k),
                (head[0] + 4 * k, head[1] + 4 * k)], INK, outline=False)

    elbow = polar(shoulder, arm[0], 11 * k)
    hand = polar(elbow, arm[1], 11 * k)
    c.line([polar(hand, blade + 180, 7), polar(hand, blade, look["blade_len"])], look["blade_w"], look["blade"])
    c.line([polar(hand, blade - 90, 5), polar(hand, blade + 90, 5)], 3, trim)
    c.line([shoulder, elbow, hand], 6.5 * k, shade(body, 1.0))
    c.disc(hand, 3.5 * k, skin)
    return c.render()


def idle(look, blade):
    return [figure(look, lean=3, hip=h, arm=(70, 25), blade=blade + h * 2, tail=165 + h * 5) for h in (0, 0.7, 1.5, 0.7)]


def run(look, blade):
    frames = []
    for i in range(6):
        p = 2 * math.pi * i / 6
        leg = lambda q: (90 - 42 * math.sin(q), 90 - 42 * math.sin(q) + 28 + 26 * math.cos(q))
        frames.append(figure(look, lean=13, hip=-1.5 * abs(math.cos(p)), legs=(leg(p), leg(p + math.pi)),
                             arm=(100 + 26 * math.sin(p), 40 + 26 * math.sin(p)), back=(80 - 30 * math.sin(p), 40),
                             blade=blade + 6 * math.sin(p), tail=184 + 8 * math.sin(2 * p)))
    return frames


LUNGE = ((40, 88), (128, 122))
DEEP = ((22, 86), (140, 135))


def hero():
    f = lambda **k: figure(HERO, **k)
    air = ((50, 120), (100, 140))
    return {
        "idle": (6, True, idle(HERO, -38)),
        "run": (12, True, run(HERO, -160)),
        "jump": (8, True, [f(lean=6, hip=-4, legs=air, arm=(20, -30), blade=-70, tail=130)]),
        "fall": (8, True, [f(lean=-3, hip=-4, legs=((60, 100), (110, 125)), arm=(-10, -50), blade=-100, tail=215)]),
        "hurt": (8, True, [f(lean=-22, hip=2, legs=((60, 80), (100, 85)), arm=(20, 60), back=(40, 10), blade=70, tail=20)]),
        # Downward slash
        "attack_1": (18, False, [
            f(lean=-8, arm=(-120, -100), blade=-150, legs=LUNGE),
            f(lean=14, hip=3, dx=4, arm=(-10, 0), blade=-5, arc=(-120, 5, 62), legs=LUNGE, tail=185),
            f(lean=18, hip=4, dx=5, arm=(35, 40), blade=45, arc=(-50, 52, 62), legs=LUNGE, tail=190),
            f(lean=16, hip=4, dx=5, arm=(55, 60), blade=65, legs=LUNGE, tail=180),
            f(lean=11, hip=2, dx=3, arm=(65, 50), blade=40, legs=LUNGE),
            f(lean=6, hip=1, dx=1, arm=(70, 35), blade=0)]),
        # Rising slash
        "attack_2": (18, False, [
            f(lean=18, hip=5, dx=2, arm=(110, 130), blade=140, legs=LUNGE),
            f(lean=10, hip=2, dx=5, arm=(30, 20), blade=15, arc=(125, 10, 62), legs=LUNGE, tail=190),
            f(lean=-2, hip=0, dx=6, arm=(-30, -45), blade=-55, arc=(60, -60, 62), legs=LUNGE, tail=200),
            f(lean=-6, hip=0, dx=6, arm=(-55, -80), blade=-95, legs=LUNGE, tail=190),
            f(lean=-3, hip=0, dx=4, arm=(-30, -60), blade=-80, legs=LUNGE),
            f(lean=1, dx=2, arm=(30, -10), blade=-60)]),
        # Heavy two-beat overhead slam
        "attack_3": (18, False, [
            f(lean=-10, hip=3, arm=(-90, -110), blade=-150, legs=LUNGE),
            f(lean=-18, hip=5, dx=-4, arm=(-115, -135), blade=-185, legs=LUNGE, tail=150),
            f(lean=-20, hip=6, dx=-5, arm=(-118, -140), blade=-192, legs=LUNGE, tail=150),
            f(lean=22, hip=5, dx=9, arm=(-15, 0), blade=5, arc=(-165, 12, 70), legs=DEEP, tail=195),
            f(lean=32, hip=9, dx=12, arm=(30, 35), blade=38, arc=(-80, 48, 70), legs=DEEP, tail=205),
            f(lean=32, hip=10, dx=12, arm=(34, 38), blade=42, legs=DEEP, tail=195),
            f(lean=30, hip=9, dx=11, arm=(38, 42), blade=44, legs=DEEP, tail=180),
            f(lean=18, hip=5, dx=6, arm=(55, 45), blade=30, legs=LUNGE),
            f(lean=8, hip=2, dx=2, arm=(65, 35), blade=-10)]),
    }


def brute():
    f = lambda **k: figure(BRUTE, **k)
    wind = dict(lean=-14, hip=3, dx=-3, arm=(-105, -125), blade=-160, legs=LUNGE)
    return {
        "idle": (5, True, idle(BRUTE, -60)),
        "run": (10, True, run(BRUTE, -140)),
        "hurt": (8, True, [f(lean=-24, hip=2, legs=((60, 80), (100, 85)), arm=(10, 40), back=(40, 10), blade=60, eye=False)]),
        "attack": (14, False, [
            f(lean=-5, arm=(-60, -80), blade=-110, legs=LUNGE), f(**wind), f(**{**wind, "lean": -17}), f(**wind),
            f(**{**wind, "lean": -18}), f(**wind),
            f(lean=20, hip=4, dx=6, arm=(-10, 5), blade=5, arc=(-140, 10, 62), legs=DEEP),
            f(lean=26, hip=7, dx=8, arm=(35, 40), blade=42, arc=(-60, 50, 62), legs=DEEP),
            f(lean=26, hip=7, dx=8, arm=(38, 42), blade=45, legs=DEEP),
            f(lean=18, hip=5, dx=5, arm=(50, 45), blade=30, legs=LUNGE),
            f(lean=8, hip=2, dx=2, arm=(65, 35), blade=-20)]),
    }


def sprite_frames(name, animations):
    cols = max(len(a[2]) for a in animations.values())
    sheet = Image.new("RGBA", (cols * W, len(animations) * H))
    subs, entries = [], []
    for row, (anim, (fps, loop, frames)) in enumerate(animations.items()):
        items = []
        for col, frame in enumerate(frames):
            sheet.paste(frame, (col * W, row * H))
            key = f"{anim}_{col}"
            subs.append(f'[sub_resource type="AtlasTexture" id="{key}"]\natlas = ExtResource("1")\n'
                        f"region = Rect2({col * W}, {row * H}, {W}, {H})\n")
            items.append(f'{{\n"duration": 1.0,\n"texture": SubResource("{key}")\n}}')
        entries.append(f'{{\n"frames": [{", ".join(items)}],\n"loop": {str(loop).lower()},\n"name": &"{anim}",\n"speed": {fps:.1f}\n}}')
    sheet.save(OUT / f"{name}.png", optimize=True)
    text = ('[gd_resource type="SpriteFrames" format=3]\n\n'
            f'[ext_resource type="Texture2D" path="res://demo/assets/{name}.png" id="1"]\n\n'
            + "\n".join(subs) + "\n[resource]\nanimations = [" + ", ".join(entries) + "]\n")
    (OUT / f"{name}_frames.tres").write_text(text, newline="\n")


def props():
    c = Canvas(64, 96)
    wood, straw = (150, 104, 72), (240, 200, 120)
    c.line([(32, 92), (32, 40)], 7, wood)
    c.line([(18, 92), (46, 92)], 6, wood)
    c.line([(9, 44), (55, 44)], 7, wood)
    c.line([(32, 42), (32, 64)], 24, straw)
    c.line([(20, 53), (44, 53)], 4, (196, 90, 80))
    c.disc((32, 20), 12, straw)
    for x in (27, 37):
        c.line([(x - 2, 18), (x + 2, 22)], 1.5, INK)
        c.line([(x + 2, 18), (x - 2, 22)], 1.5, INK)
    c.render().save(OUT / "dummy.png")

    c = Canvas(48, 48)
    c.poly([(4, 4), (44, 4), (44, 44), (4, 44)], (176, 124, 82))
    for y in (17, 31):
        c.line([(6, y), (42, y)], 1, (110, 74, 58))
    c.line([(9, 39), (39, 9)], 5, (206, 156, 104))
    for a, b in (((5, 5), (43, 5)), ((43, 5), (43, 43)), ((43, 43), (5, 43)), ((5, 43), (5, 5))):
        c.line([a, b], 5, (206, 156, 104))
    c.render().save(OUT / "crate.png")

    c = Canvas(96, 32)
    for i in range(4):
        x = 12 + i * 24
        c.poly([(x - 9, 31), (x, 5), (x + 9, 31)], (176, 188, 210))
    c.render().save(OUT / "spikes.png")

    c = Canvas(64, 64)
    star = [polar((32, 32), i * 22.5 + 11, (29 if i % 4 == 0 else 20) if i % 2 == 0 else 8) for i in range(16)]
    c.poly(star, (255, 244, 200), outline=False)
    c.render().save(OUT / "spark.png")


RATE = 44100


def sound(name, seconds, make, volume=0.8):
    t = np.arange(int(RATE * seconds)) / RATE
    data = make(t)
    data = data / np.max(np.abs(data)) * volume
    fade = np.minimum(1, np.minimum(np.arange(len(t)) / 60, np.arange(len(t))[::-1] / 400))
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((data * fade * 32767).astype("<i2").tobytes())


def sounds():
    rng = np.random.default_rng(7)

    def noise(t, width):
        return np.convolve(rng.standard_normal(len(t)), np.ones(width) / width, "same") * math.sqrt(width)

    def sweep(t, start, end, speed):
        return np.sin(2 * np.pi * np.cumsum(end + (start - end) * np.exp(-t * speed)) / RATE)

    sound("swing", 0.16, lambda t: noise(t, 9) * np.sin(np.pi * np.clip(t / 0.16, 0, 1)) ** 2, 0.35)
    sound("hit", 0.18, lambda t: sweep(t, 340, 90, 40) * np.exp(-t * 26) + 0.6 * noise(t, 4) * np.exp(-t * 60))
    sound("heavy", 0.42, lambda t: 1.3 * sweep(t, 240, 42, 22) * np.exp(-t * 9) + 0.7 * noise(t, 8) * np.exp(-t * 28), 0.95)
    sound("hurt", 0.25, lambda t: np.sign(sweep(t, 420, 130, 12)) * np.exp(-t * 14) + 0.4 * noise(t, 6) * np.exp(-t * 30), 0.45)
    sound("jump", 0.16, lambda t: np.sin(2 * np.pi * np.cumsum(240 + 1700 * t) / RATE) * np.exp(-t * 16), 0.3)
    sound("break", 0.35, lambda t: noise(t, 5) * np.exp(-t * 14) * (1 + (np.sin(2 * np.pi * 34 * t) > 0.3)), 0.6)


sprite_frames("player", hero())
sprite_frames("enemy", brute())
props()
sounds()
