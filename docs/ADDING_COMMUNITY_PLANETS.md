# Adding community planets (the planet builder)

Issue #1193, part of #1185. Players chart planets in the game and send each one
in as its own pull request. A planet is one small JSON file in
`content/community/planets/` and two pictures in `docs/community/planets/`, so
two pull requests never touch the same file and never conflict.

One planet per pull request: the game sends one at a time, and the check on
GitHub fails a pull request with more than one planet file.

## Making one in the game

1. Fly to a frontier system on the galaxy map (issue #1186). In its open space,
   near a free orbit's beacon, the prompt says **[Z] Chart a planet here**.
2. The builder opens (the game pauses). Its pages:
   - **World:** the kind of world, its colours, bands and a ring, and the ball
     as the system chart draws it.
   - **Town:** one main town of four (a generated town at a size, the square
     port, the round port, a sealed station), its style, and Reroll layout.
     The town from above, as the map draws it.
   - **Cantina:** a club night and who plays, the mix, the owner's look.
   - **Name:** your GitHub handle and the planet's name (empty: the name engine
     names it in each game).
   - **Check & send:** every check, the file as it will go in, and the buttons.
   Every choice comes from data, so a pick the pages offer always makes a file
   that passes the checks. What does not fit is greyed out with the reason.
3. **Try it** (issue #1189) puts the planet in your game at once and you in your
   ship in orbit over it. Only on this computer.
4. **Connect GitHub** once, on Check & send or in Settings > Community. The game
   shows a short code, opens `github.com/login/device`, and connects when you
   approve. Connected, the handle is your account's.
5. **Send** takes two pictures (the planet from orbit, and the town from above
   its landing bay), then opens the pull request from your account: your copy
   of the repo (made once), one commit with the file and the two pictures on
   the latest `main`, and the pull request with a planet sheet as its body.
   Sending again while it is open updates the same pull request. After it is
   merged or closed, sending again opens a new one.
6. The pull request is listed in **Settings > Community > My submissions**, with
   **Check status on GitHub**.

**Export file** saves the file to the Desktop and copies it; **Copy file** only
copies it.

## The file

`content/community/planets/<id>.json`, the id from the name (or from the handle,
the system and the orbit when there is no name). The example is
`ember_hollow.json`.

| Field | What | Checked |
|---|---|---|
| `schema` | 1 | the builder's version |
| `id` | `ember_hollow` | 3 to 40 of `a-z 0-9 _`, the file's name, not a planet of the game's, unique |
| `author` | GitHub handle | `A-Z a-z 0-9 -`; must be who opens the pull request |
| `name` | `Cinderfall`, or empty | up to 24; not a franchise name; empty: the name engine's |
| `system`, `orbit` | `frontier_1`, 3 | a frontier system and one of its orbits |
| `type` | `sand` `red_desert` `water_ball` `asteroid` `lava_moon` | `community.json` `planets.types` |
| `look` | `color`, `dark`, `bands` 0 to 12, `ring` | colours, or empty for its usual ones |
| `town` | `kind`, `size` 1 to 50, `style`, `seed` 0 to 99999 | the kind fits the world; style words from `town_styles.json` |
| `cantina` | `club`, `act`, `mix`, `owner_look` | the act fits the main town |
| `mountains` | `none` `some` `many` `country` | |
| `places` | camps and posts | a block |

The limits are in `content/core/flow/community.json` `planets`. Two files asking
for one orbit go by id: the later takes the next free orbit in that system.

## What the game adds

`CommunityPlanet.planet` (`src/systems/community/community_planet.gd`) reads the
file through `content/core/planets/community_planet_template.json`. The
template owns everything else: no fights, no story, a band or a DJ from its
acts, a new cantina owner made for the planet. A file can not switch on a block
the builder does not offer. Edit the template and every community planet
changes with it. The system chart's card says "Community Built: @handle".

## The pull request

- **Title:** `Community planet: <name>, <kind> (<system>, orbit N)`, for example
  `Community planet: Ember Hollow, red desert world (<system>, orbit 3)`. The system's
  and an unnamed planet's names are the ones the name engine gave in the
  sender's game.
- **Body:** the planet sheet (`content/core/flow/community_planet_sheet.md`,
  filled by `CommunityPlanet.pr_body`): who made it, the system and orbit, the
  kind of world, the main town's kind, size and style, the mountains, the
  cantina, the camps and posts with their counts, the name, and the two pictures.
- **Files:** `content/community/planets/<id>.json`,
  `docs/community/planets/<id>_orbit.png` and `docs/community/planets/<id>_town.png`.
  The pictures are at most 960 x 540 and 400 000 bytes (`community.json`
  `still`). When the game could not take them (it has no screen), the file goes
  alone and the sheet says "No picture".

The pull request's kind is the `planet` row in `community.json` `kinds`: its
folders, branch (`community/planet-<id>`), title and commit message, and
`one_file_in`, which refuses a second planet file before anything leaves the
computer.

## Reviewing one

A pull request that touches `content/community/` or `docs/community/` is checked
on GitHub by itself (`.github/workflows/community.yml`). It shows a green tick
or a red cross, and it is labelled `community` and `community: planet`. Nothing
merges by itself.

What the tick covers:

- **Only community files** from anyone who is not a maintainer.
- **Every check the builder shows.** `tests/test_community_planet.gut.gd` runs
  `CommunityPlanet.validate` on every file in the folder, and builds each
  planet's town and checks it is valid. A bad file fails it, naming the file,
  the field and the builder's words.
- **No franchise names**, in the files (`tests/test_ip_neutral.gut.gd`) and in
  the commit messages (`scripts/check_commit_messages.sh`).
- **The author is who they say** (`scripts/community_author_check.py`): the
  file's `author` is the account that opened the pull request, and nobody
  else's planet is changed or removed.
- **The pictures are sane** (`scripts/community_picture_check.py`): only
  `<id>_orbit.png` and `<id>_town.png` for a planet file in the same pull
  request, real PNGs within the `still` size. A maintainer's pull request may
  add pictures for a planet that is already in.
- **One planet per pull request.** More than one planet file goes red.

What is still yours to read:

- **The name and the sheet.** The checks catch lengths and franchise names, not
  a rude name or a real person's.
- **The pictures.** The check sees their size, not what is in them.
- **The file list.** If a stranger's pull request changes anything outside the
  two folders, do not merge it, whatever the tick says.

### Playing it before you merge

Copy the pull request's file into your own game's mine folder, then start the
game:

- the folder is `user://community/mine/planets/` (`community.json` `mine`);
- on a Mac that is
  `~/Library/Application Support/Godot/app_userdata/Desert Spaceport Slice/community/mine/planets/`
  when run from the editor (an exported build uses its own name in place of
  `Desert Spaceport Slice`).

It is in your game as if you had pressed Try it: fly to its system and orbit.
Only on your computer, and never in a LAN world. Take the file out again when
you are done (or use **Remove from my game** in the builder at that orbit).

Then merge. It is in everyone's game from the next share build.

## Taking one out

Delete its file and its two pictures in a pull request. The orbit is free again
from the next build. A player who tried it keeps their own copy until they
remove it in the builder.
