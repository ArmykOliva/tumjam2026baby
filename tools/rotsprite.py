"""45-degree copies of sprite sheets, turned the pixel-art way (RotSprite), so diagonals stay clean.

Godot turns sprites by picking the nearest pixel, which breaks thin parts (like feet) into holes at odd
angles. Turns by 90, 180 and 270 degrees are always clean. So the legs only ever turn in 90-degree steps,
and the diagonals use a copy drawn at 45 degrees: this script makes that copy.

How: each cell is scaled up 8x with Scale2x (keeps edges sharp), turned 45 degrees clockwise (walking
right becomes walking down-right), and scaled back down by taking the middle pixel of each 8x8 block.

    python tools/rotsprite.py                 # every sheet in SHEETS
    python tools/rotsprite.py <png> <cell>    # one sheet, square cells of <cell> px
Writes <name>_45.png next to the sheet. Run tools/normals.py afterwards for the normal maps.
"""
import os
import sys
import numpy as np
from PIL import Image

SHEETS = {
    "Sprites/player/legs.png": 64,
    "aseprite/legsSheet.png": 64,
    "aseprite/animals/pig_police_legs.png": 64,
}


def scale2x(a):
    """EPX / Scale2x on an RGBA array (h, w, 4) -> (2h, 2w, 4)."""
    h, w = a.shape[:2]
    p = np.pad(a, ((1, 1), (1, 1), (0, 0)), mode='edge')
    P = p[1:-1, 1:-1]
    A = p[:-2, 1:-1]   # up
    B = p[1:-1, 2:]    # right
    C = p[1:-1, :-2]   # left
    D = p[2:, 1:-1]    # down

    def eq(x, y):
        return np.all(x == y, axis=-1)
    e0 = np.where((eq(C, A) & ~eq(C, D) & ~eq(A, B))[..., None], A, P)
    e1 = np.where((eq(A, B) & ~eq(A, C) & ~eq(B, D))[..., None], B, P)
    e2 = np.where((eq(D, C) & ~eq(D, B) & ~eq(C, A))[..., None], C, P)
    e3 = np.where((eq(B, D) & ~eq(B, A) & ~eq(D, C))[..., None], D, P)
    out = np.zeros((h * 2, w * 2, 4), dtype=a.dtype)
    out[0::2, 0::2] = e0
    out[0::2, 1::2] = e1
    out[1::2, 0::2] = e2
    out[1::2, 1::2] = e3
    return out


def rotsprite_cell(cell, degrees=45.0):
    big = np.array(cell)
    for _ in range(3):
        big = scale2x(big)
    img = Image.fromarray(big, 'RGBA')
    # PIL turns counter-clockwise; on screen (y down) clockwise is walking right -> down-right
    img = img.rotate(-degrees, resample=Image.NEAREST, center=(img.width / 2, img.height / 2))
    a = np.array(img)
    small = a[4::8, 4::8]
    small[small[..., 3] < 128] = 0
    small[..., 3] = np.where(small[..., 3] > 0, 255, 0)
    return small


def make(path, cell):
    src = np.array(Image.open(path).convert('RGBA'))
    h, w = src.shape[:2]
    out = np.zeros_like(src)
    for y in range(0, h, cell):
        for x in range(0, w, cell):
            out[y:y + cell, x:x + cell] = rotsprite_cell(src[y:y + cell, x:x + cell])
    out_path = path[:-4] + '_45.png'
    Image.fromarray(out, 'RGBA').save(out_path)
    return out_path


if __name__ == '__main__':
    a = sys.argv[1:]
    if a:
        print(make(a[0], int(a[1])))
    else:
        root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        for sheet, cell in SHEETS.items():
            print(make(os.path.join(root, sheet), cell))
