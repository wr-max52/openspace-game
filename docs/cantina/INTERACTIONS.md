# Cantina drinks and interactions (issue #1245)

Every cantina is a block of data. `CantinaIndex.all()` lists them:

| Cantina | Block |
|---|---|
| Home port (Oda's) | `content/core/planets/port_desert.json` → `town_cantina` |
| The Courtyard Club | `port_red.json` → `cantina_build` |
| The Lamp House | `port_red.json` → `settlements.places[id=pilgrims_rest].cantina_build` |
| The Hayloft | `port_red.json` → `settlements.places[id=highfold].cantina_build` |
| The Crucible | `port_red.json` → `settlements.places[id=sootwell].cantina_build` |
| The Undertow | `content/core/stations/dark_station.json` → `cantina` (hung over `port_red`) |
| The Lamp Tower | `port_tide.json` → `cantina_build` |
| The tiki bar | `port_tide.json` → `islands[id=far_isle].resort.cantina_build` |
| The Wreck Room | `scatter_field.json` → `cantina_build` |
| The Long Pour | `content/core/stations/orbital_station.json` → `cantina` (the ringed giant's town) |

An entry is `{ id, label, planet, where, block, place?, station?, plan? }`; `where` is
`town`, `place`, `resort` or `station`.

## Drinks

```json
"drinks": [{ "id": "tide_rum", "name": "tide rum", "price": 5, "heal": 6, "line": "Aged in a wreck's hold." }]
```

`line` is what the server says as they pour. One buy path, `CantinaDrinks.buy(drink, player)`:
takes the credits from `WorldState.credits`, heals `player.health` by `heal`, returns
`{ ok, why, line, price, healed, credits }` (`why` is `"poor"` when you can't pay).

- **An AI owner** (home, Courtyard, Lamp Tower, Wreck Room, the Long Pour) pours from this
  list through their brain (`pour_drink`, the tab as before) and heals on a paid pour.
- **A barkeep** (Hayloft, Crucible, Lamp House, tiki bar) has the drinks at the top of their
  stall menu (`drink:<id>` rows), above what they sold before.
- **The Undertow** has no one behind its bar: the bar front itself is a stall that sells
  the list (no new person).
- No `drinks` key: the owner card's list (`cantina_owner_card.json`).

## Interaction

```json
"interaction": {
  "kind": "race",
  "soldier": "red_racer",
  "look": "racer_jacket",
  "at": { "marker": "bar_seat_2" },
  "price": 20,
  "lines": { "offer": "One lap of the skyway. Twenty says I beat you.", "yes": "Outside. Now.",
             "no": "Thought not.", "poor": "Come back with money.", "busy": "Not now." },
  "cooldown_s": 120,
  "near_m": 22
}
```

- `kind`: the file `src/systems/world/cantina_kinds/<kind>.gd` (a `CantinaKind`). No registry.
- `soldier`: a soldier profile that exists; `look`: an archetype laid over it (optional).
  No `soldier`: whoever already stands on the spot is the regular (the Undertow's bouncer).
- `talker: true` (with no `soldier`): that person already talks (their own TalkSpot, an AI
  card), so the kind's choices join their talk's keyword row instead of a second spot; their
  greeting and topics stay theirs (the Lamp House's storyteller, kind `story`).
- `at`: `{ "marker": id }` (a marker of the cantina; a station's `cantina_owner`, `bar_front`
  or a `cantina_people` id), `{ "role": r }` (a station layout's crowd role; elsewhere the
  first marker whose id starts with `r`), or `{ "pos": [x,y,z], "face": [x,y,z] }` in the
  cantina's own frame.
- `lines`: `offer` (needed unless `"self_start": true`), `yes`, `no`, `poor`, `busy`,
  `later`, `none`, and any of the kind's own.
- `cooldown_s`: after a run ends, nothing from this cantina for that long.
- `near_m`: how near its bar front counts as "in" it (default 22).
- Any kind-specific keys.

The director (`CantinaInteractions`, made once by `TownDemo`) stands the regular when you
come within 90 m, puts them on the talk host ([E] Talk to <name>), shows the kind's offer
and its choices as buttons, and runs the kind. Its `busy()` is true while a kind runs, a
street event is on, the skyway race is counting or racing, the city's guards are chasing
you, or an escort, market run or heist is on. The contract is the header of
`src/systems/world/cantina_kinds/cantina_kind.gd`.
