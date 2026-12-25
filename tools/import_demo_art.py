"""Builds the demo's sprites from the original CC0 packs listed in demo/assets/CREDITS.md.

Usage: python tools/import_demo_art.py <Martial Hero 3 folder> <GothicVania-town-files folder> <output folder>
Needs Pillow and NumPy. Only needed to change the demo's art.
"""
import colorsys
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERO = Path(sys.argv[1]) / "Sprite"
TOWN = Path(sys.argv[2]) / "PNG" / "environment"
OUT = Path(sys.argv[3])
CELL, TALL, FEET = 126, 84, 82  # frame width, cropped height, ground line


def load(path):
    return Image.open(path).convert("RGBA")


def frames(sheet, picks, lift=0):
    """picks: (source frame, how long it is shown). Airborne poses are lifted onto the ground line."""
    image = load(HERO / f"{sheet}.png")
    return [(image.crop((i * CELL, lift, (i + 1) * CELL, lift + TALL)), hold) for i, hold in picks]


def every(count, hold=1.0):
    return [(i, hold) for i in range(count)]


def rival(image):
    """Recolour the hero into the enemy: red clothes, ashen skin, orange slashes."""
    a = np.array(image)
    for y, x in np.argwhere(a[..., 3] > 0):
        r, g, b = (int(v) / 255 for v in a[y, x, :3])
        h, s, v = colorsys.rgb_to_hsv(r, g, b)
        if v > 0.95 and s < 0.1:
            rgb = (1.0, 0.72, 0.45)
        elif 0.12 < h < 0.25 and s > 0.1:
            rgb = colorsys.hsv_to_rgb(0.98, 0.75, min(1, v * 2.0))
        elif h <= 0.12 and s > 0.2:
            rgb = colorsys.hsv_to_rgb(0.75, 0.12, v * 0.8)
        else:
            continue
        a[y, x, :3] = [round(c * 255) for c in rgb]
    return Image.fromarray(a)


def sprite_frames(name, animations, recolour=None):
    cols = max(len(a[2]) for a in animations.values())
    sheet = Image.new("RGBA", (cols * CELL, len(animations) * TALL))
    subs, entries = [], []
    for row, (anim, (fps, loop, cells)) in enumerate(animations.items()):
        items = []
        for col, (cell, hold) in enumerate(cells):
            sheet.paste(cell, (col * CELL, row * TALL))
            key = f"{anim}_{col}"
            subs.append(f'[sub_resource type="AtlasTexture" id="{key}"]\natlas = ExtResource("1")\n'
                        f"region = Rect2({col * CELL}, {row * TALL}, {CELL}, {TALL})\n")
            items.append(f'{{\n"duration": {hold},\n"texture": SubResource("{key}")\n}}')
        entries.append(f'{{\n"frames": [{", ".join(items)}],\n"loop": {str(loop).lower()},\n"name": &"{anim}",\n"speed": {fps:.1f}\n}}')
    (recolour(sheet) if recolour else sheet).save(OUT / f"{name}.png", optimize=True)
    (OUT / f"{name}_frames.tres").write_text(
        '[gd_resource type="SpriteFrames" format=3]\n\n'
        f'[ext_resource type="Texture2D" path="res://demo/assets/{name}.png" id="1"]\n\n'
        + "\n".join(subs) + "\n[resource]\nanimations = [" + ", ".join(entries) + "]\n", newline="\n")


def shared():
    return {
        "idle": (10, True, frames("Idle", every(10))),
        "run": (14, True, frames("Run", every(8))),
        "jump": (10, True, frames("Going Up", every(3), lift=14)),
        "fall": (10, True, frames("Going Down", every(3), lift=14)),
        "hurt": (10, False, frames("Take Hit", every(3))),
        "death": (14, False, frames("Death", every(11))),
    }


def backdrop():
    """One 520x300 picture. The arena starts at (20, 15) in it; the ground line is at 225 + 15."""
    ground = 240
    w, h = 520, 300
    image = Image.new("RGBA", (w, h))
    for layer in ("background", "middleground"):
        tile = load(TOWN / "layers" / f"{layer}.png")
        for x in range(0, w, tile.width):
            image.alpha_composite(tile, (x, ground - 252 + 12), (0, 12) if ground < 252 else (0, 0))
    props = Image.new("RGBA", (w, h))

    def prop(name, x):
        item = load(TOWN / "props-sliced" / f"{name}.png")
        top = ground + 1 - item.height
        props.alpha_composite(item, (x, max(0, top)), (0, max(0, -top)))

    prop("house-a", 150)
    prop("house-c", 330)
    prop("street-lamp", 313)
    # Fade the houses a little so the fighters stand out.
    tint = Image.new("RGBA", (w, h), (74, 48, 88, 255))
    faded = Image.blend(props, tint, 0.38)
    faded.putalpha(props.getchannel("A"))
    image.alpha_composite(faded)

    tiles = TOWN / "layers" / "sliced-tileset"
    top, left, right, legs = (load(tiles / f"{n}.png") for n in ("top-wood", "top-left-wood", "top-right-wood", "wood-legs"))
    deck = 183  # platform top, 168 in arena coordinates
    for x in range(0, 100, 16):
        image.alpha_composite(top, (x, deck))
    image.alpha_composite(right, (84, deck))
    for y in range(deck + 32, ground, 16):
        image.alpha_composite(legs, (84, y))
    for x in range(0, w, 16):
        image.alpha_composite(load(tiles / ("ground.png" if x % 48 else "ground-b.png")), (x, ground - 9))
    ImageFill = Image.new("RGBA", (w, h - ground - 39), (23, 14, 31, 255))
    image.paste(ImageFill, (0, ground + 39))
    image.convert("RGB").save(OUT / "backdrop.png", optimize=True)


def stakes():
    """Sharpened posts cut from the town pack's wood colours."""
    dark, mid, light, cut = (36, 27, 56, 255), (72, 45, 50, 255), (128, 82, 58, 255), (207, 146, 98, 255)
    image = Image.new("RGBA", (48, 24))
    for i, (x, tall) in enumerate([(1, 17), (9, 22), (17, 18), (25, 23), (33, 19), (41, 21)]):
        for y in range(24 - tall, 24):
            tip = y - (24 - tall)
            half = min(3, tip // 2)
            for px in range(x + 3 - half, x + 3 + half + 1):
                edge = px == x + 3 - half or px == x + 3 + half
                shade = cut if tip < 7 else (light if px < x + 3 else mid)
                image.putpixel((px, y), dark if edge else shade)
    image.save(OUT / "spikes.png")


sprite_frames("player", {
    **shared(),
    # Repeated windup frames are dropped so attacks answer the button quickly.
    "attack_1": (20, False, frames("Attack1", [(0, 1), (1, 1), (2, 1), (4, 1), (5, 1), (6, 4)])),
    "attack_2": (20, False, frames("Attack2", [(0, 1), (2, 1), (3, 1), (4, 1), (5, 4)])),
    "attack_3": (18, False, frames("Attack3", [(0, 1), (1, 1), (3, 1), (4, 1), (5, 1), (6, 1), (7, 1), (8, 5)])),
})
# The enemy keeps a long, readable windup.
sprite_frames("enemy", {
    **shared(),
    "attack": (12, False, frames("Attack1", [(0, 1), (1, 1), (2, 2), (3, 2), (4, 1), (5, 1), (6, 5)])),
}, rival)
backdrop()
stakes()
for name in ("barrel", "crate"):
    load(TOWN / "props-sliced" / f"{name}.png").save(OUT / f"{name}.png")
