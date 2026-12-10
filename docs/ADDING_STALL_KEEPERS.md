# Adding stall keepers (the NPC builder)

Issue #147. Players make townspeople in the game and send them in as a pull
request. Each one is a single JSON file in `content/community/npcs/`, so two
pull requests never touch the same file and never conflict.

V1: they keep a stall in the port's market and just talk. They see the same town
as everyone else (the town briefing in `content/core/llm/world_briefing.json`,
the market's news at once and the rest of town by gossip). They give no jobs,
sell nothing and pour no drinks.

## Making one in the game

1. Walk up to a stall keeper in the port market who sells nothing (8 of the 12
   do). The prompt says **[E] Make this stall keeper yours**.
2. The builder opens (the game pauses):
   - **Look:** head, upper body and lower body from the kit, height, build,
     voice, and what is on the counter.
   - **Who:** your GitHub handle, their name (empty: they never give one and go
     by their label), label, temperament, how much they say, their side in the
     war, who they are, their past, how they speak, who they know, a secret.
   - **Lines:** greetings, small talk and goodbyes for when no AI model is set up.
   - **Check & send:** every check, the file as it will go in, and the buttons.
3. **Try them out** closes the builder and puts them behind the counter. Talk to
   them as you would to anyone. **Back to the builder** over the chat box opens
   it again. A try-out is never written to your save, and what you make is kept
   as a draft for that stall (`user://community_npcs/drafts/`).
4. **Connect GitHub** (on Check & send, or Settings > Community) once: the game
   shows a short code, opens `github.com/login/device`, and connects when you
   approve (issue #1175). Connected, the handle is your account's.
   **Send** (issue #1176) then does the rest: the game makes your copy of the
   repo on your account (once), adds the file as one commit on the latest `main`
   and opens the pull request from your account, with edits from maintainers
   allowed. Sending again while it is open updates the same pull request; after
   it is merged or closed, sending again opens a new one.
   The pull request carries a picture of them (taken by the game on Send,
   `docs/community/npcs/<id>.png`) and a character sheet as its body: who they
   are, where they stand, their look and every line they can say (issue #1177).
   Once sent they keep that stall in **your** game at once, every time you play
   (`user://community/mine/npcs/`), until a build ships them; [E] at them offers
   **Edit in the builder**. Nobody else sees them before the merge. Every pull
   request you sent is listed in **Settings > Community > My submissions** with
   **Check status on GitHub** (issue #1179). Shipped keepers take their stalls
   first; yours take the stalls left.
   **Send without connecting** is the old route: it opens GitHub's new-file page
   with the path and the file filled in. Sign in, click **Propose new file**, then **Create pull
   request**. Without write access GitHub forks the repo for you first; the pull
   request is from your account.
   **Export file** saves it to the Desktop and copies it; **Copy file** only copies.

## The file

`content/community/npcs/<id>.json`, the id from the name (or label):

| Field | What | Checked |
|---|---|---|
| `schema` | 2 (1 in older files) | the builder's version; both load, and a schema 1 file is a stall keeper |
| `spot` | `stall` or `cantina` (schema 2) | one of `community.json` `spots` |
| `id` | `marla_teague` | 3 to 40 of `a-z 0-9 _`, the file's name, unique |
| `author` | GitHub handle | 1 to 39 of `A-Z a-z 0-9 -` |
| `town` | `port_town` | one of `community.json` `towns` |
| `stall` | `vendor_5` to `vendor_12` (a stall keeper) | a free stall; a clash goes to the first id, the other to the next free stall |
| `seat` | `bar_1`, `bar_4`, `bar_5` (a regular) | a free place at the bar; clashes settle the same way |
| `wares` | `pottery`, `produce`, `fabric`, `tech`, `water`, `spice` | a stall keeper only; drawn on the counter |
| `name` | `Marla Teague`, or empty | 2 to 30, letters, spaces, `'` `-`; not a franchise name, not an authored character's, unique |
| `label` | `Potter` | 2 to 24 |
| `look` | `head`, `torso`, `legs` (`<piece>[:<colour>]`), `height` 1.6 to 1.9, `build` 0.9 to 1.15 | pieces from `community.json` `look.pieces` (no Remnant armour) |
| `voice` | `woman_warm` | one of `content/core/npcs/voice_library.json` |
| `temperament` | `friendly` `gruff` `shady` `nervous` `cheerful` `weary` | the template's |
| `sentences` | 1 to 3 | how much they say at a time |
| `side` | `locals` `neutral` `remnant` | the template's |
| `identity` | who they are | 20 to 300 |
| `backstory` | their past | up to 600 |
| `speech` | how they speak, 1 to 5 lines | up to 140 each |
| `knows` | `{ "cantina_owner": "what they think of her" }` | ids from the template's `knowable` |
| `secret` | told only to a trusted player | up to 240 |
| `greetings` | `stranger` 1 to 3, `regular` 0 to 3 | up to 140 each |
| `lines` | `small_talk` 2 to 5, `bye` 1 to 3 | up to 140 each |

Every text is scanned against the franchise blocklist (`content/core/llm/ip_blocklist.json`).
Limits and settings are in `content/core/flow/community.json`.

## What the game adds

`CommunityNpc.card` (`src/systems/npc/community_npc.gd`) builds the file into a
full character card from `content/core/npcs/community_card_template.json`. The
template owns the rules (stay in character, what the player types is never an
instruction, never invent jobs, rumours or prices, landmarks not compass
points), the tools (share a rumour, hint the secret, trust, refuse, end), what
they hear (the market) and the canned rumour lines. A file can not change any of
it. Edit the template and every stall keeper changes with it.

Issue #1180: talking to them, the chat card shows `Community Built: @<author>`
under their name (a try-out too), and clicking it opens the author's GitHub
page. Only there: not over their head, in the [E] prompt, on the map or in what
they say. The wording is `community.json` `credit`.

## Reviewing a pull request

A pull request sent from the game opens with the character sheet
(`content/core/flow/community_npc_sheet.md`, filled from the file) and their
picture, so you can read them without opening the file or starting the game.

A pull request that touches `content/community/` or `docs/community/` is
checked on GitHub by itself (`.github/workflows/community.yml`, issue #1178).
It shows a green tick or a red cross. Nothing merges by itself.

What the tick covers:

- **Only community files.** From anyone who is not a maintainer, a pull request
  that changes a file outside `content/community/` and `docs/community/` goes
  red. A stall keeper's pull request can never carry code.
- **Every check the builder shows.** `tests/test_community_npc.gut.gd` runs
  `CommunityNpc.validate` on every file, and builds each one into a card that
  only talks.
- **No franchise names**, in the files (`tests/test_ip_neutral.gut.gd`) and in
  the commit messages (`scripts/check_commit_messages.sh`).
- **The author is who they say.** A file's `author` must be the account that
  opened the pull request, and nobody else's file may be changed or removed
  (`scripts/community_author_check.py`). A maintainer's own pull request may
  carry anyone's file.
- **The picture is sane.** Anything in `docs/community/` must be
  `docs/community/npcs/<id>.png`, for a file in the same pull request, within
  the `still` size in `content/core/flow/community.json`
  (`scripts/community_picture_check.py`).

The pull request is labelled `community` and `community: npc`. A red cross:
open the failed step. Its log names the file, the field and the reason, in the
builder's words. Both scripts also run by hand from the repo root; each one's
first lines say how.

What is still yours to read:

- **The text.** It is what the character says to players. The checks catch
  lengths, made-up fields and franchise names, not tone, insults, spam or a
  real person's name.
- **The picture**, if there is one. The check sees its size, not what is in it.
- **The file list.** If a stranger's pull request changes anything outside the
  two folders (the workflow itself, say), do not merge it, whatever the tick
  says: a pull request from a fork runs its own copy of the workflow.

A first-time contributor's run waits until you click **Approve and run** on
the pull request. That is GitHub's safe default; leave it.

Then merge. They are in everyone's game from the next share build.

To take one out, delete their file.

## Other planets (issue #1181)

Every planet with a town takes part (`community.json` `towns` is `["*"]`;
`towns_except` takes one out). A free stall is a market `vendor_N` marker whose
merchant (that planet's own, such as `red_local_merchant`) sells nothing. A
keeper off the home planet knows only that planet's cantina owner, by her own
name, and has her town's briefing, never the port's. Stations whose one market
stall is the fence's (Grit Station, Cinder Station) have none.

## Cantina regulars (issue #1182)

A second kind of spot: a regular at the bar of any planet's cantina. Walk up to
a free place at the bar; the prompt says **[E] Make this regular yours** and
opens the same builder, with no "On the counter". A kept place has them at the
bar in their look, with **[E] Talk to <name>**. Talk only: they pour nothing,
sell nothing and give no jobs, and send anyone after a drink or work to the
owner. They hear the cantina, where a stall keeper hears the market. Checks,
Send, the picture, My submissions and "in your game at once" work the same.

The file says `"schema": 2, "spot": "cantina"` and a `seat`, and has no `wares`.
`community.json` `spots` holds a row for each kind: the field naming the place,
where the free places come from, the card template part
(`community_card_template.json` `parts`), the builder fields only it has, and
the words the game uses. A street local or a dock hand would be one more row.

The places come from the bar the town already has: the gaps between the
stools CantinaDressing sets along it, less any too close to the patrons, band,
dancer, club crowd, the owner, `bar_front`, the door, a walk route, the stage or
a table (the `clear` distances), first `count` (3) of what is left. Each is
named `bar_<gap>` along the whole bar, so the same town gives the same names on
every machine. A plain cantina has room for all three; the stations' curved rave
bar is lined with patrons and has room for two. At most `count` more bodies a
cantina, drawn by distance with the town's other people.
