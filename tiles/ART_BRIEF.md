# Honeypot Miami: level art brief

Top-down shooter in the style of Hotline Miami. The whole game is one building, drawn **twice**:

- **HIVE**: what the Runner believes. A beehive. **Monochrome.** This is what the player sees almost all the time.
- **REAL**: what is actually there. A **maternity hospital**, in full colour. It shows up in glitches, and it
  spreads through the level in the ending replay.

The game switches between the two versions **tile by tile**, even halfway through a room. So every slot is
**the same object seen two ways**: the brood cell *is* the crib, and the honey ichor *is* blood.

The sheets in this folder are **placeholder art in the final layout**. Paint over them, keep every tile in its
spot, and send back PNGs with the same names.

| File | What it is | Size |
|---|---|---|
| `hive/floors.png` and `real/floors.png` | Floors | 128 × 32 |
| `hive/walls.png` and `real/walls.png` | Thin walls, windows, wall details | 128 × 80 |
| `hive/props.png` and `real/props.png` | Furniture and breakables | 128 × 32 |
| `hive/decals.png` and `real/decals.png` | Mats, splats, cracks, dirt | 128 × 32 |
| `tile_sheets_guide.png` | Both worlds side by side at 4×, every tile named | reference |
| `example_level.png` | A test room in hive, mid-transition and real | reference |

## Art direction

**Hive (the delusion)**
- **Greys only**, neutral and untinted.
- **Floors mid-to-dark** (roughly 60–130 out of 255), so characters stand out. **Walls light** (200+), so room
  shapes read at a glance.
- The shapes tell you it's a hive: hexagon comb, wax, capped brood cells, propolis, bark at the exit.
- **The only colour is honey gold** (around `#D79B23`): honey, ichor, honey jars, the honey tap. Keep it rare.
  It's a signal, and the honeypot and characters must still be the brightest things on screen.

**Real (the hospital)**
- A believable maternity ward: pale plaster walls, linoleum, white tiles, a pastel nursery, brick outside.
- Colour comes back and **blood is red**. Keep it slightly muted and clinical: the shock should come from
  *what things are* (cribs, incubators, blood), not from bright colour.

**Both**
- Pure top-down, no perspective. Light comes from the **top-left**.
- **16 × 16 px tiles**, pixel art at 1:1. The game draws at 640 × 360 and scales up with no smoothing.
- **Export as PNG with transparency.** No soft anti-aliasing against transparent areas. Soft alpha is fine
  only for glass, membranes, puddles and shadows.

## Rules that keep the game working

1. **Never move or reorder tiles.** Levels remember tiles by their spot in the sheet.
2. **Hive and real must match slot for slot.** Same object role, same **footprint** (props share one collision
   shape between both worlds), and the same wall band.
3. **Need more tiles? Add rows at the bottom of both versions**, keeping 8 columns and the 16 px grid. Tell
   the programmers what you added. Slots named `spare` are free to use.

## Floors (opaque, seamless, no collision)

Each floor has an `alt` variant next to it that gets mixed in randomly. Keep the variant subtle. Every tile
must tile with itself and with its alt. Floors never need edges or transitions, because they meet under walls
and in doorways.

| Slot | Real | Hive |
|---|---|---|
| row 0: 1–2 | corridor (linoleum) | wax tunnel |
| row 0: 3–4 | ward (cream tiles) | comb |
| row 0: 5–6 | nursery (pastel) | brood comb (capped cells) |
| row 0: 7–8 | lobby (terrazzo) | propolis slabs |
| row 1: 1–2 | bathroom (small white tiles) | wet wax |
| row 1: 3–4 | staff room (wood) | pollen-dusted comb |
| row 1: 5–6 | office (carpet) | dark comb |
| row 1: 7–8 | entrance (concrete) | bark (outside the hive) |

## Walls (the important one)

![guide](tile_sheets_guide.png)

- The wall is a **band 6 px thick through the middle of the tile**: pixels **5 to 10** (counting from 0),
  across and down. Everything else stays **transparent**.
- The game picks the right piece from the walls around it. Each 4×4 block holds **all 16 pieces**: the
  **column** says which sides connect left/right (none, right, both, left), and the **row** says up/down (none,
  down, both, up).
- **Arms reach the tile edge** on connected sides. **Ends stop 3 px past the centre.** Keep the band in exactly
  the same place on every piece, in both worlds.
- **Left block = interior wall** (real: painted plaster; hive: wax). **Right block = exterior wall** (real:
  brick; hive: bark or propolis). The two styles don't join each other.
- **Row 4 = special pieces with exactly the same shape as the straight walls:**
  - `window H/V`: real glass, hive membrane. Players can't walk through, bullets go through, and they break.
  - `detail H/V`: real sign or fire extinguisher, hive wax drip. Solid like a wall, there only to break up
    long walls.

## Props (one tile each, seen from straight above)

**Top row: low.** Players can't walk through them, but bullets fly over.

| real | counter H | counter V | bed | crib | incubator | chairs | gurney | desk |
|---|---|---|---|---|---|---|---|---|
| **hive** | wax ledge H | wax ledge V | brood cell | larva cell | royal cell | wax stools | drone cot | comb slab |

**Bottom row: breakables.** These block bullets until they're shot.

| real | IV stand | monitor | cabinet | trolley | plant | water cooler | boxes | vending machine |
|---|---|---|---|---|---|---|---|---|
| **hive** | nectar drip | glow pod | honey jars | pollen cart | flower | nectar bulb | wax blocks | honey tap |

The hive names are suggestions. Reinterpret them freely, as long as each one fills the same footprint and does
the same job. `counter H/V` repeat in a line, so their ends must join seamlessly.

## Decals (transparent, painted over floors, no collision)

| real | mat (2×2) | blood ×4 | crack ×2 | debris | puddle | bullet hole | scorch | papers | footprints |
|---|---|---|---|---|---|---|---|---|---|
| **hive** | pollen patch (2×2) | honey ichor ×4 | crack ×2 | debris | honey puddle | bullet hole | scorch | petals | sticky prints |

The 2×2 mat is four tiles (`TL/TR/BL/BR`) that must join into one. More splat variety is always welcome: add
rows.

## Not in this brief

Characters, the honeypot, weapons, effects and UI. Those get their own brief.
