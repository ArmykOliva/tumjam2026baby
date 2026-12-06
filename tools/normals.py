"""Normal maps for the pixel art, so it catches the level's lights.

Run it again after changing any sprite sheet (needs Python with numpy, scipy and Pillow):
    python tools/normals.py            # every sheet listed in SHEETS below
    python tools/normals.py <png> <cell_w> <cell_h> <bevel_px> <bevel_strength> <detail_strength> [--wrap]

How it works: height = a soft bevel toward each shape's edges + a little detail from brightness (dark
seams sink in). Normal = slope of that height. Done per cell (16 px tiles, 64 px characters), so tiles
never bleed into their neighbours. Writes <name>_n.png next to each sheet, OpenGL style (green = up).
Characters use almost no brightness detail, so faces and eyes stay exactly as drawn.
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

# sheet: (cell_w, cell_h, bevel_px, bevel_strength, detail_strength, wrap)
TILE = (16, 16)
CHAR = (64, 64, 4, 0.35, 0.04, False)
SHEETS = {
    "tiles/floors.png": (16, 16, 0, 0, 0.35, True),
    "tiles/walls.png": (16, 16, 3, 0.9, 0.25, False),
    "tiles/props.png": (16, 16, 4, 0.55, 0.35, False),
    "tiles/decals.png": (16, 16, 2, 0.25, 0.15, False),
    "tiles/objects.png": (128, 48, 3, 0.6, 0.35, False),
    "Sprites/player/player.png": CHAR,
    "Sprites/player/player_gun.png": CHAR,
    "Sprites/player/player_pot.png": CHAR,
    "Sprites/player/legs.png": (64, 64, 2, 0.4, 0.05, False),
    "Sprites/player/legs_45.png": (64, 64, 2, 0.4, 0.05, False),
    "Sprites/honeypot/honey.png": (16, 16, 3, 0.45, 0.1, False),
    "aseprite/playerHoldingGun.png": CHAR,
    "aseprite/playerDead.png": (64, 64, 3, 0.35, 0.04, False),
    "aseprite/legsSheet.png": (64, 64, 2, 0.4, 0.05, False),
    "aseprite/legsSheet_45.png": (64, 64, 2, 0.4, 0.05, False),
    "aseprite/honey.png": (16, 16, 3, 0.45, 0.1, False),
    "aseprite/animals/pig_police.png": CHAR,
    "aseprite/animals/pig_police_dead.png": (64, 64, 3, 0.35, 0.04, False),
    "aseprite/animals/pig_police_legs.png": (64, 64, 2, 0.4, 0.05, False),
    "aseprite/animals/pig_police_legs_45.png": (64, 64, 2, 0.4, 0.05, False),
    "aseprite/animals/bear_shield.png": CHAR,
    "aseprite/animals/owl_sniper.png": CHAR,
    "aseprite/animals/owlDead.png": (64, 64, 3, 0.35, 0.04, False),
    "aseprite/animals/pig_boss.png": CHAR,
    "aseprite/animals/pig_boss_dead.png": (64, 64, 3, 0.35, 0.04, False),
    "aseprite/animals/bear_boss.png": CHAR,
    "aseprite/animals/helmet_pig.png": (16, 16, 3, 0.45, 0.1, False),
    "aseprite/animals/helmet_bear.png": (16, 16, 3, 0.45, 0.1, False),
    "aseprite/humans/police_boss.png": CHAR,
    "aseprite/humans/police_boss_dead.png": (64, 64, 3, 0.35, 0.04, False),
    "aseprite/humans/swat_boss.png": CHAR,
    "aseprite/humans/swat_boss_dead.png": (64, 64, 3, 0.35, 0.04, False),
    "aseprite/humans/sniper_dead.png": (64, 64, 3, 0.35, 0.04, False),
    "aseprite/animals/penguin_doctor.png": CHAR,
    "aseprite/animals/cat_patient_orange.png": CHAR,
    "aseprite/animals/cat_patient_grey.png": CHAR,
    "aseprite/animals/dog_patient_brown.png": CHAR,
    "aseprite/animals/dog_patient_spotted.png": CHAR,
}



def cell_height(rgba, bevel_px, bevel_strength, detail_strength, wrap):
    alpha = rgba[..., 3] > 0
    lum = (0.299 * rgba[..., 0] + 0.587 * rgba[..., 1] + 0.114 * rgba[..., 2]) / 255.0
    h = np.zeros(alpha.shape)
    if bevel_px > 0 and alpha.any() and not wrap:
        # distance to the nearest transparent pixel (or the cell edge), as a rounded bevel
        # the cell's border counts as "more of the same" (walls and counters run on into the next tile)
        padded = np.pad(alpha, 8, mode='edge')
        dist = ndimage.distance_transform_edt(padded)[8:-8, 8:-8]
        t = np.clip(dist / bevel_px, 0.0, 1.0)
        h += bevel_strength * (t * t * (3.0 - 2.0 * t)) * bevel_px  # soft s-curve: rounded rim, flat middle
    # small detail from brightness, relative to the cell's average so flat colours stay flat
    if alpha.any():
        mean = lum[alpha].mean()
        h += detail_strength * (lum - mean) * 4.0
    h[~alpha] = 0.0
    return h, alpha


def normals_from_height(h, alpha, wrap):
    if wrap:
        gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2.0
        gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2.0
    else:
        hp = np.pad(h, 1, mode='edge')
        gx = (hp[1:-1, 2:] - hp[1:-1, :-2]) / 2.0
        gy = (hp[2:, 1:-1] - hp[:-2, 1:-1]) / 2.0
    # image y points down; OpenGL normal maps have green pointing up
    nx, ny, nz = -gx, gy, np.ones_like(h)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / length, ny / length, nz / length], -1)
    out = np.zeros(h.shape + (4,), dtype=np.uint8)
    out[..., :3] = np.clip((n * 0.5 + 0.5) * 255.0 + 0.5, 0, 255).astype(np.uint8)
    out[..., 3] = np.where(alpha, 255, 0)
    out[~alpha, :3] = (128, 128, 255)
    return out


def make(path, cell_w, cell_h, bevel_px, bevel_strength, detail_strength, wrap=False, out_path=None):
    img = np.array(Image.open(path).convert('RGBA')).astype(np.float64)
    H, W = img.shape[:2]
    out = np.zeros((H, W, 4), dtype=np.uint8)
    for y0 in range(0, H, cell_h):
        for x0 in range(0, W, cell_w):
            cell = img[y0:y0 + cell_h, x0:x0 + cell_w]
            h, alpha = cell_height(cell, bevel_px, bevel_strength, detail_strength, wrap)
            out[y0:y0 + cell_h, x0:x0 + cell_w] = normals_from_height(h, alpha, wrap)
    out_path = out_path or path[:-4] + '_n.png'
    Image.fromarray(out, 'RGBA').save(out_path)
    return out_path


if __name__ == '__main__':
    import os
    a = sys.argv[1:]
    if a:
        print(make(a[0], int(a[1]), int(a[2]), float(a[3]), float(a[4]), float(a[5]), '--wrap' in a))
    else:
        root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        for sheet, (cw, ch, bevel, bs, ds, wrap) in SHEETS.items():
            path = os.path.join(root, sheet)
            if os.path.exists(path):
                print(make(path, cw, ch, bevel, bs, ds, wrap))
