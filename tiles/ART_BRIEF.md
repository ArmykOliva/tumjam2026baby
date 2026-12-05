# Tileset art brief

Top-down shooter in the style of Hotline Miami. The sheets in this folder are **placeholder art in the final
layout**. Paint over them, keeping every tile in its spot, and send them back as PNGs with the same names.

| File | What it is | Size |
|---|---|---|
| `floors.png` | Floor tiles | 128 × 32 |
| `walls.png` | Thin walls, windows | 128 × 80 |
| `props.png` | Furniture and breakables | 128 × 32 |
| `decals.png` | Rug, blood, cracks, dirt | 128 × 32 |
| `tile_sheets_guide.png` | All sheets at 5× with every tile named | reference |
| `example_level.png` | How the sheets combine into a level | reference |

## Basics

- **Tile size is 16 × 16 px.** Sheets are 8 tiles wide.
- **Pure top-down view**, no perspective. Pick one light direction (for example, top-left) and use it everywhere.
- **The game draws at 640 × 360** and scales up 2× or 3× with no smoothing, so this is crisp pixel art.
- Keep floors calmer and darker than characters, props and blood, so the action stays readable.
- **Export as PNG with transparency.** No anti-aliasing against the background, because edges must be clean
  pixels. Soft alpha is fine only for glass, shadows and decals.

## Rules that keep the game working

1. **Never move or reorder tiles.** Levels remember each tile by its spot in the sheet, so moving a tile
   changes every level already built.
2. **Need more tiles? Add new rows at the bottom.** Keep 8 columns and the 16 px grid. Tell the programmers
   what you added.
3. **Don't leave a slot empty if it has a name.** Slots marked `spare` are free to use.

## floors.png

- **Fully opaque** and **seamless**: each tile must tile with itself and with its `alt` variant, in every
  direction.
- Each floor sits next to its variant (`wood`, `wood alt`). Variants get mixed randomly to break up repetition,
  so keep them subtle.
- You never need floor edges or transitions. Floors meet under walls and in doorways.

## walls.png: thin walls (the important one)

![walls](tile_sheets_guide.png)

- The wall is a **band 6 px thick through the middle of the tile**: pixels **5 to 10** (counting from 0),
  across and down. Everything outside the band stays **transparent**, so the floor shows through.
- The game picks the right piece automatically from the walls around it. Each 4×4 block holds **all 16
  possible pieces**: the **column** says which sides connect left/right (none, right, both, left), and the
  **row** says which connect up/down (none, down, both, up).
- **Arms reach the tile edge** on connected sides, so pieces join seamlessly. **Ends stop 3 px past the
  centre.** Keep the band in exactly the same place on every piece, because the collision shapes match it.
- **Left block = interior walls, right block = exterior walls.** Two styles don't join each other. For
  another style (a fence, for example), add a new 4×4 block below.
- **Bottom row = variants** (`window H/V`, `variant H/V`). They have **exactly the same shape as the straight
  pieces**, with different art, so they drop into a wall line. Use the `variant` slots for posters, vents,
  cracks and so on.
- Anything outside the band, like a drop shadow, must line up where pieces join. When in doubt, leave it out.

## props.png

- Each prop fits inside one 16 × 16 tile, viewed from straight above.
- **Top row: low objects** (railings, tables, counters, sofa, desk, bed). Players can't walk through them, but
  bullets fly over.
- **Bottom row: breakables** (bottles, lamp, crate, plant, barrel, TV, vase, box). These block bullets until
  they're shot.
- `counter H` / `counter V` and `railing H` / `railing V` repeat in a line, so their ends must join
  seamlessly.

## decals.png

- **Transparent background.** These are painted on top of floors: blood, cracks, debris, puddles, bullet
  holes, scorch marks, paper.
- The **rug is 2 × 2 tiles** (`rug TL/TR/BL/BR`) and must join into one rug.
- More blood variety is always welcome. Add rows.

## Not in this brief

Characters, weapons, the honey pot, UI and effects. Those get their own brief.
