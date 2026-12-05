# Honeypot Miami: level art brief

Top-down shooter in the style of Hotline Miami. The whole game is one building, drawn **twice**:

- **HIVE**: what the Runner believes. A beehive. **Monochrome.** This is what the player sees almost all the time.
- **REAL**: what is actually there. A **maternity hospital**, in full colour. It shows up in glitches, and it
  spreads through the level in the ending replay.

The game switches between the two versions **pixel by pixel**, even halfway through a room. So every slot is
**the same object seen two ways**: the brood cell *is* the crib, and the honey ichor *is* blood.

The sheets in this folder are **placeholder art in the final layout**. Paint over them, keep everything in its
spot, and send back PNGs with the same names.

| File | What it is | Size |
|---|---|---|
| `hive/floors.png` and `real/floors.png` | Floor tiles | 128 × 32 |
| `hive/walls.png` and `real/walls.png` | Thin walls, windows, wall details | 128 × 80 |
| `hive/props.png` and `real/props.png` | Furniture tiles | 128 × 32 |
| `hive/decals.png` and `real/decals.png` | Mats, splats, cracks, dirt | 128 × 32 |
| `hive/objects.png` and `real/objects.png` | Things that *do* something: doors, exit, medkit, alarm, breakables | 128 × 48 |
| `tile_sheets_guide.png` | Both worlds side by side at 4×, every slot named | reference |
| `example_level.png` | A test room in hive, mid-transition and real | reference |

**Tiles and objects:** floors, walls, furniture and decals are **tiles**. Level designers paint them on a 16 px
grid, and they never move or react. Everything in `objects.png` is an **object** with its own behaviour: it can
swing, break or blink, and it can be any size.

## Art direction

**Hive (the delusion)**
- **Greys only**, neutral and untinted.
- **Floors mid-to-dark** (roughly 60–130 out of 255), so characters stand out. **Walls light** (200+), so room
  shapes read at a glance.
- The shapes tell you it's a hive: hexagon comb, wax, capped brood cells, propolis, bark at the exit.
- **The only colour is honey gold** (around `#D79B23`): honey, ichor, honey jars, the honey tap, royal jelly, the
  alarm beacon. Keep it rare. It's a signal, and the honeypot and characters must still be the brightest things
  on screen.

**Real (the hospital)**
- A believable maternity ward: pale plaster walls, linoleum, white tiles, a pastel nursery, brick outside.
- Colour comes back and **blood is red**. Keep it slightly muted and clinical: the shock should come from
  *what things are* (cribs, incubators, blood), not from bright colour.

**Both**
- Pure top-down, no perspective. Light comes from the **top-left**.
- **16 × 16 px grid**, pixel art at 1:1. The game draws at 640 × 360 and scales up with no smoothing.
- **Export as PNG with transparency.** No soft anti-aliasing against transparent areas. Soft alpha is fine
  only for glass, membranes, puddles, glows and shadows.

## Rules that keep the game working

1. **Never move or reorder anything.** Levels remember tiles and object frames by their spot in the sheet.
2. **Hive and real must match slot for slot.** Same object role, same **footprint** (one collision shape is
   shared by both worlds), and the same wall band.
3. **Need more? Add rows at the bottom of both versions**, keeping 8 columns and the 16 px grid. Tell the
   programmers what you added. Slots named `spare` are free to use.

## Floors (tiles: opaque, seamless, no collision)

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

## Walls (tiles; the important one)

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

## Furniture (`props.png`: tiles, one tile each, seen from straight above)

**Top row: low.** Players can't walk through it, but bullets fly over.

| real | counter H | counter V | bed | crib | incubator | chairs | gurney | desk |
|---|---|---|---|---|---|---|---|---|
| **hive** | wax ledge H | wax ledge V | brood cell | larva cell | royal cell | wax stools | drone cot | comb slab |

**Bottom row: tall.** Blocks walking *and* bullets. This is solid cover for gunfights.

| real | cabinet | vending machine | lockers | shelves | wardrobe | fridge | supply rack | pillar |
|---|---|---|---|---|---|---|---|---|
| **hive** | honey jars | honey tap | wax lockers | comb shelf | wax pod | cold cell | pollen rack | wax pillar |

The hive names are suggestions. Reinterpret them freely, as long as each one fills the same footprint and does
the same job. `counter H/V` repeat in a line, so their ends must join seamlessly.

## Decals (tiles: transparent, painted over floors, no collision)

| real | mat (2×2) | blood ×4 | crack ×2 | debris | puddle | bullet hole | scorch | papers | footprints |
|---|---|---|---|---|---|---|---|---|---|
| **hive** | pollen patch (2×2) | honey ichor ×4 | crack ×2 | debris | honey puddle | bullet hole | scorch | petals | sticky prints |

The 2×2 mat is four tiles (`TL/TR/BL/BR`) that must join into one. More splat variety is always welcome: add
rows.

## Objects (`objects.png`: things with behaviour)

The game cuts frames out of this sheet by fixed rectangles, so **keep every frame inside its box**.

| Box (x, y, w × h px) | Real | Hive | Notes |
|---|---|---|---|
| 0, 0, 32 × 16 | **door** leaf | wax flap | Draw it **horizontal**. The **hinge is pixel (3, 8)** and the leaf is **26 × 4 px** running right from it. The game rotates and swings it. |
| 32, 0, 32 × 16 | **exit** door | hive exit | Fills a 26 px gap in an outer wall, centred in the box. It must read as "the way out" at a glance. |
| 64, 0, 16 × 16 | **medkit** | royal jelly | Pickup that heals 1 HP. |
| 80, 0, 16 × 16 | **alarm off** | beacon off | Wall-mounted. |
| 96, 0, 16 × 16 | **alarm on** | beacon on | Blinks against `alarm off` when the hive turns hostile. A glow outside the bulb is fine. |
| row 1 (y 16) | **breakables, intact**: IV stand, monitor, plant, water cooler, boxes, trolley | nectar drip, glow pod, flower, nectar bulb, wax blocks, pollen cart | Block bullets until shot. Their collision is a centred 12 × 12 px box, so keep the solid part roughly inside it. |
| row 2 (y 32) | **the same breakables, broken** | broken versions | Debris you can walk over, in the same column as its intact version. |

## Not in this brief

Characters, the honeypot itself, weapons, effects and UI. Those get their own brief.
