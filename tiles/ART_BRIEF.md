# Honeypot Killer: level art brief

Top-down shooter in the style of Hotline Miami, in **one hospital** seen two ways:

- **Delusion**, what the player sees almost all the time after taking the pill. **Superhot style:** every
  category of thing (floor, walls, furniture, interactables, honey/blood, enemies, player + pot) is drawn in
  **one flat colour**. Enemies are animals, blood is honey, and the pot is a honeypot.
- **Real world**, shown in glitches, the reveal at the exit and the replay: the **maternity home in full
  colour**, with security guards, police, red blood and a baby.

**You draw the real world, in full colour. The game makes the delusion from it.** Your light and dark become the
shading of the category colour. Only things whose shape changes in the delusion get a second drawing.

The sheets in this folder are **placeholder art in the final layout**. Paint over them, keep every tile in its
spot, and send back PNGs with the same names.

| File | What it is | Size |
|---|---|---|
| `floors.png` | Floor tiles | 128 × 32 |
| `walls.png` | Thin walls, windows, wall details | 128 × 80 |
| `props.png` | Furniture tiles | 128 × 32 |
| `delusion/props.png` | The same sheet with the **crib and incubator disguised** | 128 × 32 |
| `decals.png` | Mats, blood splats, cracks, dirt | 128 × 32 |
| `objects.png` | Doors, exit, medkit, alarm, breakables (intact and broken) | 128 × 48 |
| `tile_sheets_guide.png` | Every sheet as you draw it, next to how the delusion shows it | reference |
| `example_level.png` | The test room after a fight, in both worlds | reference |

## Art direction

- **A believable maternity home:** pale plaster, linoleum, white tiles, a pastel nursery, brick outside.
  Slightly muted and clinical. **Blood is red.**
- **Values matter more than hues.** In the delusion only light and dark survive, so give every sprite clear
  light and dark shapes. **Check your art in greyscale**, or in the game with **F1**.
- Rooms with different floors look alike in the delusion, so give each floor its own **pattern and value**.
- Pure top-down, no perspective. Light comes from the **top-left**.
- **16 × 16 px tiles**, pixel art at 1:1. The game draws at 640 × 360 and scales up with no smoothing.
- **Export as PNG with transparency.** No soft anti-aliasing against transparent areas. Soft alpha is fine
  only for glass, puddles and shadows.
- **Blood from fights is procedural.** The game sprays droplets, stains, pools and footprints itself. The decal
  splats are only for blood that's already there when the level starts.

## Rules that keep the game working

1. **Never move or reorder tiles.** Levels remember tiles by their spot in the sheet.
2. **`delusion/props.png` must keep the same layout and footprints as `props.png`.** Copy the sheet and repaint
   only the disguised slots; one collision shape is shared by both.
3. **Need more tiles? Add rows at the bottom** (of both prop sheets if you add props), keeping 8 columns and the
   16 px grid. Tell the programmers what you added. Slots named `spare` are free to use.

## Floors (opaque, seamless, no collision)

Each floor has a subtle `alt` variant next to it that gets mixed in randomly. Every tile must tile with itself
and with its alt.

Row 0: corridor (linoleum), ward (cream tiles), nursery (pastel), lobby (terrazzo).
Row 1: bathroom (small white tiles), staff room (wood), office (carpet), entrance (concrete).

## Walls (the important one)

![guide](tile_sheets_guide.png)

- The wall is a **band 6 px thick through the middle of the tile**: pixels **5 to 10** (counting from 0),
  across and down. Everything else stays **transparent**.
- The game picks the right piece from the walls around it. Each 4×4 block holds **all 16 pieces**: the
  **column** says which sides connect left/right (none, right, both, left), and the **row** says up/down (none,
  down, both, up).
- **Arms reach the tile edge** on connected sides. **Ends stop 3 px past the centre.** Keep the band in exactly
  the same place on every piece.
- **Left block = interior wall** (painted plaster). **Right block = exterior wall** (brick). The two styles
  don't join each other.
- **Row 4 = special pieces with exactly the same shape as the straight walls:** `window H/V` (glass) and
  `detail H/V` (signs, fire extinguisher).

## Furniture (`props.png`, one tile each, seen from straight above)

- **Top row, low:** counter H, counter V, bed, **crib**, **incubator**, chairs, gurney, desk.
- **Bottom row, tall cover** (blocks bullets): cabinet, vending machine, lockers, shelves, wardrobe, fridge,
  supply rack, pillar.
- **`delusion/props.png`:** the crib and incubator would give away that this is a maternity home, so in the
  delusion they're something harmless (placeholders: a honey crate and a honey jar). Same footprint.

## Decals (`decals.png`, transparent, no collision)

2×2 mat, 4 blood splats, 2 cracks, debris, puddle, bullet hole, scorch, papers, footprints. Blood splats are
painted on their own layer in the level, so the delusion can turn them into honey.

## Objects (`objects.png`: things with behaviour)

The game cuts frames out of this sheet by fixed rectangles, so **keep every frame inside its box**.

| Box (x, y, w × h px) | What | Notes |
|---|---|---|
| 0, 0, 32 × 16 | **Door** leaf | Draw it **horizontal**. The **hinge is pixel (3, 8)** and the leaf is **26 × 4 px** running right from it. The game swings it. |
| 32, 0, 32 × 16 | **Exit** | Fills a 26 px gap in an outer wall, centred in the box. It must read as "the way out". |
| 64, 0, 16 × 16 | **Medkit** | Pickup that heals 1 HP. |
| 80, 0 and 96, 0 | **Alarm off / on** | Wall-mounted, blinks when the building turns hostile. |
| row 1 (y 16) | **Breakables, intact**: IV stand, monitor, plant, water cooler, boxes, trolley | Block bullets until shot. Collision is a centred 12 × 12 px box. |
| row 2 (y 32) | **The same breakables, broken** | Debris you can walk over, in the same column. |

## Not in this brief

Characters (animals in the delusion, guards and police in reality), the honeypot and baby, weapons, effects,
the intro scene and UI. Those get their own brief.
