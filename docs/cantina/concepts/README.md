# Cantina concepts

Block-out pictures for the cantina redesign epic: boxes, cylinders and cones
that show each cantina's shape, layout and mood. They are not final art.

`<name>_ext.jpg` is the outside, `<name>_int.jpg` the inside with the roof off.
`tide_tiki_*` and the other `alt_*` pictures are options that were not chosen,
except `alt_tide_lamp_*`, which is the tide world's approved design.

`blockout/` holds what drew them: `bk.py` (shape helpers), `c_*.py` (one
function per concept), `build.py` (writes `scenes.json`) and `render.gd` (a
SceneTree script for an empty scratch Godot project). Change a concept, run
`python3 build.py c_red c_more c_alt`, then
`godot --path <scratch project> -s render.gd`.
