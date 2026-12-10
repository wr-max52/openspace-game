# Paint the red city: concepts

Block-out pictures for the epic: boxes, cylinders and gables that show what each
kind of block in the Red City should become. They are not final art, and no
game code or content changes with them.

- `kit_sheet_*`: the chunk kit, every chunk once with its name.
- `kit_variations_all`: one lot and one box, twelve seeds of the same chunks.
- `block_<type>_ext`: a block type painted, from the street's far side.
- `block_<type>_walk`, `_atrium`, `_climb`: the same, at eye height where you
  would walk in or up.
- `today/`: the same block types in the game as it is now, shot from the build
  on `main` on 10 December 2026.

| Picture | Block type |
|---|---|
| `block_rows` | the rows of homes on the tops (the Crown's quarter, Sootwell's, the Pilgrims' Rest's, Highfold's, Scree Hold's) |
| `block_shops` | a market square: stalls become shop houses |
| `block_garage` | a speeder lot: the stall becomes a garage |
| `block_towers` | towers: a stone arcade and atrium, a noir night market under stilts, a works loading dock |
| `block_shelf_stone` | stone shelf blocks (the Crown above 41 m, the Pilgrims' Rest, the stone villages) |
| `block_shelf_works` | the works (Sootwell Foundry, Kiln Stair) |
| `block_shelf_market` | the market (Lantern Market) |
| `block_artery` | an artery street: neon, painted signs and banners, thickest at the doors you can walk through |
| `block_shanty` | the shanty belt at a rock's foot, with a stair path up through it |

## The rule the pictures follow

The plot and the box do not move. A painted building is the box it has today
plus chunks hung on its faces, picked by a seed. A chunk only knows the face it
hangs on (`rc.py`, `Face`), so the same chunk works on any side of any block.
Where the ground floor opens (a shop, a garage bay, an arcade, an atrium) the
box is split into a room and the floors over it; the outline is the same.

## Drawing them again

`blockout/` holds what drew them: `bk.py` and `render.gd` (the cantina
concepts' block-out tools, with text labels added), `rc.py` (the chunks),
`c_kit.py` and `c_blocks.py` (one function a picture) and `build.py`.

```bash
cd docs/red_city/concepts/blockout && python3 build.py c_kit c_blocks
```

Then copy `scenes.json` and `render.gd` into an empty scratch Godot project
with an `out/` folder and run `godot --path <scratch project> -s render.gd`.
