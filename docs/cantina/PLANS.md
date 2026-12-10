# Cantina plans

A cantina is a box unless its place names a plan. A plan is two data files and
no code:

| File | What it holds |
|---|---|
| `content/core/cantinas/<plan>.json` | The shape: boxes, ramps, rings, floors, doors and markers in the cantina's own frame. Everything that is solid or stood on. |
| `content/look/cantinas/<plan>.json` | The look: which finish each box wears, and the pieces that are only drawn (gables, rails, lamps, yard dressing). |

The first one is `hayloft` (Highfold, `content/core/planets/port_red.json`).
Copy it. `crucible` (Sootwell, the same file) is the round one: a drum with a
walkable catwalk.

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
  A pitched roof is two ramps, so what you land on is what you see.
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
  lit in the look's `door_glow` finish) or `arch`. The box above a door is an `overhead` box of
  the plan's own.
- `door`, `owner`, `bar_front`: one spot each. `patrons`, `dancers`, `band`,
  `party`, `markers`: lists of `{ pos, face }`.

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
  `window_glow`, `door_glow`, `glow`. A wall finish may stand on a `base`
  (another finish) to `base_height`.
- `boxes`: box id, or the start of one, to a finish name (`none` draws
  nothing). The longest match wins; a box not listed wears its kind's finish.
- `roof`: `overhang`, `ends`, `thick` for roof ramps. `counter_top` and
  `door_trim` name finishes.
- `pieces`: shapes that are only drawn: `box`, `cyl` (`size` is top radius,
  bottom radius, height) and `gable`. `at` is in the plan's frame, or about a
  `marker`. `rot` in degrees, `around` and `repeat` for rings and rows,
  `"solid": true` to give one a collider.
- `lights`: real lights, without shadows. One a room is the budget (the
  Crucible has two rooms).

## Rules

- Simple shapes only, through the town kit. No new models, shaders or texture
  files.
- Two finishes never share a plane (render rule 7b): butt them, or step one
  2 cm. `tests/test_cantina_plan.gut.gd` runs the check on the Hayloft; add
  your plan's place to it.
- Upper floors are solid blocks with a ramp, not rooms over rooms.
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
