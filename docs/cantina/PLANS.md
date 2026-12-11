# Cantina plans

A cantina is a box unless its place names a plan. A plan is two data files and
no code:

| File | What it holds |
|---|---|
| `content/core/cantinas/<plan>.json` | The shape: boxes, ramps, rings, floors, doors and markers in the cantina's own frame. Everything that is solid or stood on. |
| `content/look/cantinas/<plan>.json` | The look: which finish each box wears, and the pieces that are only drawn (gables, rails, lamps, yard dressing). |

What a cantina sells and the one thing to do in it are two more keys of the
same block, `drinks` and `interaction`: see [INTERACTIONS.md](INTERACTIONS.md)
(issue #1245).

The first one is `hayloft` (Highfold, `content/core/planets/port_red.json`).
Copy it. `crucible` (Sootwell, the same file) is the round one: a drum with a
walkable catwalk.
`lamp_tower` (the tide world) is the one to copy for a tower: round
solids, flights of ramps round them with a landing at each corner, a round floor
on top with a ring for its rail. A port town's is `wreck_room` (AZ-406, `scatter_field.json`): a hull
lying on its side, so it also shows curved plates, a glass end and float discs.
`lamp_house` (the Pilgrims' Rest) is two joined rooms: a hall and a round domed
room through an open arch, with a roof you can walk on.
`courtyard` (the Crown's Courtyard Club, the red port town) is the one to copy
for a yard open to the sky: only the roofed wing has a `roof` box, upper
storeys are solid blocks with balcony floors along them, and its look wears
the palace next door (`casa` finishes and pieces).

## Asking for one

In a place (a planet's own port town takes `cantina_build` at its top level):

```json
"cantina_build": { "plan": "hayloft", "finish": { "floor": "planks" } },
"dancer": true,
"band": { "players": [
  { "id": "band_drums", "soldier": "club_drummer", "prop": "drum_kit", "at": [0.3, 0.6], "face": [1, 0.6] },
  { "id": "band_bass", "soldier": "club_bassist", "prop": "upright_bass", "at": [0.3, 0.3], "face": [1, 0.3] }
] }
```

- `plan`: the file's name. No plan is the box it always was.
- `finish`: optional `floor`, `wall`, `door`, each one of the plan look's
  finishes; it lays over the look file's own `finish` block.
- `dancer`: `true` (the `cantina_dancer` profile) or a soldier profile's name.
  The plan says how many and where.
- `cantina_build.dancers`: optional, two or more profiles; a plan's dancer spot
  picks one with `"cast": 1` (no `cast` is the first). Sootwell mixes its two
  ember dancers this way.
- `cantina_build.party`: optional, the soldier profile of the party-goers on
  the plan's `party` spots (`local_raver` without it). Give a town its own:
  `soot_raver` is `local_raver` in Sootwell's look.
- `band`: players in order; each takes the plan's next `band` spot. `prop` is
  one of `dj_desk`, `drum_kit`, `upright_bass`. `at` and `face` are only used
  by the box.

A bar with no town round it (the Paper Moon, Lantern Market) is a place of
kind `bar`: the cantina's plot and `apron` m of paving in front of its door,
nothing else. `"on": { "rock", "at", "turn_deg" }` stands a place on a rock the
city already has (a Heights centre's top) instead of a peak of its own: `at` is
metres along the rock's +x and +z, `turn_deg` turns its door. Pick a spot
nothing stands on: the Heights do not move for it.

A planet's own port town (the Lamp Tower, `content/core/planets/port_tide.json`)
asks at its top level, with the keys a planet already had: `cantina_build`,
`"stage_dancer": true` or a soldier profile's name, and `cantina_band` for the
band.

## The frame

`[u, y, v]` in metres. `u` runs from the plot's back wall to its door side,
`v` across from the plot's middle line, `y` up from the paving. `plot:
[length, width]` is the room the plan needs. A plan that is missing, or bigger
than the place's cantina plot, logs an error and the box is built instead.

## The shape file

- `boxes`: `id`, `kind`, `min`, `max`. Kinds are the town's own: `wall`,
  `overhead`, `floor`, `solid`, `counter`, `cover`, `roof`, `ramp` (with
  `rise_toward`) and `ring` (a round wall: `thickness`, `gaps` by degrees,
  `hollow`). `"shape": "round"` makes a drum (a stage, a table);
  `"standable": true` lets people stand on it. They become ordinary town boxes
  in the `cantina` zone, so the town validator's rules hold: inside the plot,
  no two overlapping, every marker on a walkable top with 0.6 m of clearance.
  A pitched roof is two ramps, so what you land on is what you see. A curved
  hull is the same idea in more steps (the Wreck Room: a wall, two ramps and a
  cap each side, the look's arcs drawn round them). A ramp named
  `cantina_roof...` counts as the room's roof (dimmed house lights, "indoors").
  `bar_counter` may carry `room_v`: the middle of the back bar's shelves, when
  the bar is not on the plot's middle line.
- A round hall is a `ring` with a `gap` at each way in and a straight
  `overhead` box across each gap (a ring's gap is cut its whole height). A
  catwalk is a second `ring` inside it, a thin one (`min` and `max` y 0.2 m
  apart) with `"standable": true`, cut open with a `gap` over the top half of
  its ramp. Anything standing on the catwalk's edge (a deck, a platform) is a
  `floor` 2 cm proud of it, so the two tops never share a plane. The Crucible
  is the example.
- `floors`: `rect` `[u0, v0, u1, v1]` or `disc` `[u, v, r]`. One slab, proud of
  the paving, in the floor finish.
- `doors`: `at`, `face`, `half` (half its width), `height`, and `type`: `barn`
  (a wide timber opening), `portal` (stone jambs and a lintel), `ring` (the
  gap in a round wall), `mouth` (a furnace mouth: a dark arch over a lunette
  lit in the look's `door_glow` finish), `round_arch` (a plain stone arch in
  the opening, for a way between two rooms) or `arch`. The box above a door is an `overhead` box of
  the plan's own.
- `box_bar`: `true` keeps the box cantina's dressing (back bar and bottles,
  hanging lamps, stage light, table lamps) for a plan with a straight
  `bar_counter` on the ground and a `cantina_wall_w` behind it. Without it a
  plan draws all of that itself. The Wreck Room sets it.
- `door`, `owner`, `bar_front`: one spot each. `patrons`, `dancers`, `band`,
  `party`, `markers`: lists of `{ pos, face }`. A `party` spot may name its
  own `soldier` and a `profile` laid over it (an `archetype`, a `groove`): the
  Wreck Room's are two squid patrons and a trooper. Each person costs about
  0.15 M primitives, from outside too. Markers named `bar_seat_1`, `bar_seat_2`
  and up are where the bar's regulars stand; give them when the bar is not a
  straight counter on the ground.

Ids the rest of the game looks for, which a plan must keep: boxes
`bar_counter` and `cantina_stage`; markers `cantina_door`, `bar_front` and
`cantina_owner` (the stamp makes these three from `door`, `bar_front` and
`owner`). The first dancer is `cantina_dancer`, the rest `cantina_dancer_2`
and up; a band player keeps the id its place gave it. Wall boxes start
`cantina_wall_`, roofs `cantina_roof`.

## The look file

- `finish`: what the floor, the walls and the doors wear.
- `finishes`: a name, a `kind` and a `colour`. Kinds are the finishes the game
  already has: `planks`, `boards`, `weave`, `tin`, `mottle`, `canvas`,
  `painted`, `glaze`, `rug`, `checker`, `panels`, `plate`, `rust`, `leather`,
  `velvet`, `brushed`, `metal`, `paving`, `flat`, `trim`, `stone`, `stucco`,
  `window_glow`, `door_glow`, `glow`, `haze` (the club's light beam: lit glass,
  with an `alpha`). A wall finish may stand on a `base`
  (another finish) to `base_height`.
- `boxes`: box id, or the start of one, to a finish name (`none` draws
  nothing). The longest match wins; a box not listed wears its kind's finish.
- `casa` finishes (`"kind": "casa"`, `of`: `stucco`, `stone`, `lantern`,
  `checker`, or the name of one of the casa's flat colours) are the palace's
  and the villas' own materials. A `casa` piece (`"shape": "casa"`, `part`:
  `roof`, `coping`, `arch`, `balustrade`, `lantern`, `ring`, `string`) is a
  part they already have, drawn in the plan's frame.
- `roof`: `overhang`, `ends`, `thick` for roof ramps. `counter_top` and
  `door_trim` name finishes.
- `pieces`: shapes that are only drawn: `box`, `cyl` (`size` is top radius,
  bottom radius, height), `dome` (`size` is radius, height; six slices of
  cone, and a room under one wants a ceiling piece), `gable`, `arc` (a curved plate, a rib or a ring:
  `size` is inner radius, outer radius, depth; `span` degrees from straight up;
  `axis` `v` for a hoop round a hull lying along v, `u` for a ring in a wall)
  and `ball` (`size` radius and height, `hemi`, `scale`). The `glass` finish is
  one see-through pane. `at` is in the plan's frame, or about a
  `marker`. `rot` in degrees, `around` and `repeat` for rings and rows,
  `"solid": true` to give one a collider.
- A `heights` piece is a part a Red Heights block already wears
  (`HeightsFacade`), in the materials and neons of the look file's
  `heights_style` (a district of `content/look/heights_city.json`): `part`
  `balcony`, `fire_escape` (`size` height and storey), `tower_sign` (`size`
  height), `awning` (`size` width, `pair` its two cloths) or `glyphs` (`count`,
  `size`). `at` is on the wall's face, +u out of it. The Paper Moon wears them.
- `lights`: real lights, without shadows. One a room is the budget (the
  Crucible has two rooms).
- `beam`: a lighthouse lamp's beam (`at`, `length`, `radius` at the lamp and at
  the far end, `colour`, `alpha`, `turn_s` for one turn). One node, one draw. A
  port town stands it; a ring village does not yet.
- `disc`: how a float disc is drawn (`thick`, `rim`, `tether`). The discs are
  a place's own: `guards_side.room_dancers.disc` (`r`, `h`, `ramp` run and
  width) makes every stop on the dancers' loop a round floor `h` up with a
  gangplank. Keep the gangplank under 20 degrees and 2 m wide: the navmesh
  steps 0.1 m a 0.25 m cell and shrinks every edge by 0.5 m, so a steeper or
  narrower one leaves the dancers standing beside the disc.

## Rules

- Simple shapes only, through the town kit. No new models, shaders or texture
  files.
- Two finishes never share a plane (render rule 7b): butt them, or step one
  2 cm. `tests/test_cantina_plan.gut.gd` runs the check on the Hayloft; add
  your plan's place to it.
- Upper floors are solid blocks with a ramp, not rooms over rooms.
- A second room off the first (the Lamp House's story room) is a `ring` or
  more walls with its own light, its own floor as a piece (the `floors` all
  wear one finish) and, if someone special sits there, a marker in `markers`
  (a place's storyteller takes `storyteller_seat`).
- A roof to walk on is a `roof` box with `"standable": true`, a `ramp` up the
  outside and a `floor` landing 2 cm proud of it.
- Measure draw calls and primitives from inside and from 60 m out, before and
  after. People and instruments are most of the cost: a kit body is about 15
  draws, a drum kit about 150.

## A plan off the town: an island's resort

Issue #1240. A plan cantina does not need a town. An island in a planet's
`islands` block (`content/core/planets/port_tide.json`, the far isle) can name
a `resort`: a plan cantina on its beach with a few houses behind it.

```json
"resort": {
  "id": "far_isle_resort",
  "bearing_deg": 240.0, "shore_m": 274.0, "deck_m": 1.7,
  "cantina_build": { "plan": "tiki_bar" }, "cantina_at": [-13.0, 0.0],
  "dancer": "dancer_tide",
  "band": { "players": [ { "id": "band_drums", "soldier": "band_tide_drummer", "prop": "drum_kit" } ] },
  "barkeep": "tide_barkeep", "trade": { "bar": "food_stall" },
  "party": { "soldier": "tide_local_patron", "groove": [0.9, 0.6] },
  "guests": { "soldier": "tide_local_resident", "spots": ["guest_spot_1"], "beach": [[-3.5, 14.2, 8.0, 15.0]] },
  "houses": [ { "id": "casa_1", "at": [-25.0, 10.5], "size": [6.5, 4.2, 6.0], "look": "hut_block", "face": "-z", "villa": "casa" } ],
  "path": [[-14.5, 0.0], [-52.0, 0.0]], "loungers": [[-3.0, 12.0, 80.0]], "umbrellas": [[-3.6, 13.8]],
  "palms": [[-9.0, 9.0, 0.9, 10, 40]]
}
```

- **Where.** Its frame's origin is `shore_m` from the island's middle at
  `bearing_deg` (the island's own frame), `deck_m` over the still sea; `u` runs
  out to sea, `v` along the shore, `y` 0 is the deck. The plan's plot starts at
  `cantina_at`. Everything else in the block is `[u, v]` in that frame and
  stands on the ground the island already has: the block changes no ground.
- **The plan** is an ordinary one (`tiki_bar`), with two things a beach wants:
  a `party` list (`cantina_party_1`.., who stand there is the block's `party`)
  and plain `markers` the block's `guests.spots` put guests on.
- **Who builds it.** `IslandResort` (`src/systems/planets/island_resort.gd`)
  lays it out as town boxes and markers; `IslandResorts`
  (`src/systems/world/island_resorts.gd`) is the mountain towns' node on a
  beach: the ship's ground from the start, colliders, look and people once you
  are within `build_m`, drawn to `draw_m`, people asleep past `wake_m`.
- **Houses** are the kit's (`look`, `face`, `villa`), each on its own level over
  a plinth, solid, with nobody in them.
- **Keep it out of a fight.** Put it farther from any outpost's posts than a
  trooper sees a vehicle plus what he will chase (`outpost_trooper.json`):
  `tests/test_island_resort.gut.gd` checks the far isle's.

## A plan that is not a cantina: a shop in a block

Issue #1252. The format above is any walk-in building's. A plan says what it
is with `"kind"`: `cantina` (the default, every file in
`content/core/cantinas/`), `shop`, `garage` or `atrium`. The other kinds live
in `content/core/buildings/<plan>.json` and `content/look/buildings/<plan>.json`
and ask for none of the cantina's ids or people. `BuildingPlan`
(`src/systems/planets/building_plan.gd`) reads either folder.

The first one is `corner_shop`. Copy it. What a shop adds to the shape file:

- `height`: how tall the plan is. It must fit under one storey.
- `keeper`, `keeper_face`: where the keeper stands and what they look at.
- `counter_front`: where you stand to trade.
- `patrons`: `[{ pos, face }]`, where a market's patron stands instead of at
  the stall.
- `wares`: `[{ on: <box id>, face }]`, the tops the stall's own wares lie on.
  `face` is the customer's side of it.

**Asking for one.** A market stall in a centre's `city_life` block:

```json
{ "vendor": "food_stall", "wares": "food", "shop": "corner_shop" }
```

The block whose end wall stands within `market.shop_reach_m` of that stall's
side of the square gives the corner of its ground floor to the plan
(`HeightsPlans`, `src/systems/world/heights_plans.gd`). The block keeps its
place, its size and every storey over the first. The stall's keeper, post and
vendor move behind the shop's counter; nothing about trading changes.

- **The fit.** The plan's length lies along the block's front, its open front
  (`+u`) on the block's end wall, facing the square. Its width must fit the
  block's depth, its height one storey, and 2.6 m of ground floor is left
  beside it. No block in reach, or a plan that does not fit, and the stall
  stands in the square as before, with an error naming why.
- **Solid.** The block's body over the room, what is left of its ground floor
  and the plan's walls and furniture are each one collider and one box of the
  ship's ground, so the room is hollow and roofed. A plan with a `ramp` or a
  `ring` does not go in a block yet.
- **The ceiling.** The storey above is the room's roof, but a block wears a
  ledge round its first storey whose slab runs through the block from 3.09 m
  up: give the look a ceiling piece under that.
- **The look.** The plan's look file, drawn into the block's own wedge of the
  city (no new node). `stone` is the block's ground-floor finish. The shop's
  front takes the chunk kit's `shop` recipe
  (`content/look/heights_chunks.json`): an awning, a sign, a pot, crates.
  The wares and the room's one light come with the square (`QuarterLife`).
- **Not yet.** A plan in a home, a tower or a square of its own in the
  Heights (#1253 to #1255).

## The market squares' shop houses

Issue #1253. Three more shop plans, each a different room: `food_shop` (5.5 by
6.5: a counter across the room, a stepped rack by the front), `gear_shop` (5 by
6: a counter across the back, a tall rack and a workbench) and `cloth_shop`
(5.5 by 7: a cutting table down the middle, bolts on both side walls). A
market's stall names one with `"shop"`, as the corner shop.

- **One lot a stall.** The quarter walks its lots once with nothing built and
  each stall's shop takes the nearest lot on its side of the square, in its
  row, within `shop_reach_m`, that the plan fits (`HeightsPlans.scout`,
  `picked`). Stalls 1 and 2 are the first row either side, 3 and 4 the second.
- **A home's lot becomes a shop house:** a block of three storeys in the stone
  look on the home's own footprint, the shop in its ground-floor corner.
- **A square keeps two stalls in the open.** The test checks it.
- **No lot, no shop:** the stall stays, with an error. Try another stall of the
  square (the other side, the other row) or a smaller plan.

## A garage on a speeder square

Issue #1254. Three plans of kind `garage`: `garage_two_bay` (9 by 12, two bays
between piers), `garage_bench` (8 by 11, a shutter half down over the second
bay) and `garage_shed` (8.5 by 9, one wide bay and a tin lean-to). A speeder
square of `city_life` names one with `"garage"`, and a speeder for its lift
with `"lift": [model, paint]`.

- The stall (`SpeederStall`) is then the garage: the plan's boxes are its
  colliders, `keeper` is where the seller or tuner stands, `counter_front`
  where you do, and `bay` (on the forecourt, outside the bays) the pad your
  speeder is worked on. The shop and its [E] do not change.
- `QuarterLife.garage_frame` stands it at the back of its square, its bays to
  the street; a seller's stands clear of its line of speeders.
- A plan adds `lift`: where the speeder on the lift sits.

## A shop on a house lot of a town

The other way in (`src/systems/planets/town_plans.gd`), for a town TownGen
lays out: a planet's own town, or a settlement place's. The place asks:

```json
"shops": [{ "plan": "corner_shop", "vendor": "vendor_1" }]
```

- **`vendor`** is the marker of the market stall whose keeper moves in. The
  trader bound to that marker (`content/core/vendors`) trades where the marker
  is, so the [E] is at the shop's counter.
- **The lot.** The shop takes the house lot nearest that stall. The house is
  not built; every other lot gets the house it had. The plan's front is on the
  lot's street edge. It gets a roof slab of its own (30 cm over its `height`).
- **The stall** (its counter and back panel) leaves the square.
- **The boxes** are ordinary town boxes (`shop<n>_<id>`, tagged `plan` and
  `shop`), so the validator, the colliders, the ship's ground and the navmesh
  take them as a house. `patrons` are `shop<n>_patron_<k>`.
- **The look** is the same look file, in a house's plaster. The keeper's wares
  (content/look/items.json `stalls`) lie on the plan's `wares` tops.
- **Refused, with an error:** a cantina plan, a plan with a ramp or a ring, one
  bigger than every free lot, a `vendor` the town does not have. The town is
  then exactly as it was.
- **Not yet.** A saved layout (`content/core/towns/`), a plan under a tower
  house, chunks on its front.

`tests/test_building_plan.gut.gd` checks the shop; add your plan to it.
