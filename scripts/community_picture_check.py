#!/usr/bin/env python3
"""Issue #1178: the picture rule for community pull requests.

Every file a pull request adds or changes under docs/community/ must be a
picture of a stall keeper or a planet in the same pull request:

  docs/community/npcs/<id>.png  goes with  content/community/npcs/<id>.json
  docs/community/planets/<id>_orbit.png and <id>_town.png  go with
      content/community/planets/<id>.json  (issue #1193)

It must be a real PNG, and its width, height and size must be within the
"still" limits in content/core/flow/community.json, the same numbers the
game uses when it takes the picture. Nothing else may go in docs/community/.

The workflow (.github/workflows/community.yml) runs it on every community
pull request. Run it by hand from the repo root:

  python3 scripts/community_picture_check.py [--association OWNER] FILE...

FILE is every file the pull request changes. Files outside docs/community/
are only used to find the stall keeper and planet files. A maintainer's pull
request (author association OWNER, MEMBER or COLLABORATOR) may add or change
a picture for a file that is already in the repo (issue #1193: the example
planet's pictures came after its file); the other rules still apply.
Exit 0: all good. Exit 1: something failed, and each line says the file and
why.
"""

import json
import os
import struct
import sys

CONFIG = "content/core/flow/community.json"
PIC_DIR = "docs/community/"
KINDS = {
    # docs/community/<kind>/<id><suffix>.png -> the folder its file must be in,
    # and the picture names a file may have (issue #1193: a planet has two).
    "npcs": ("content/community/npcs/", [""]),
    "planets": ("content/community/planets/", ["_orbit", "_town"]),
}
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
MAINTAINERS = ("OWNER", "MEMBER", "COLLABORATOR")


def limits():
    with open(CONFIG, encoding="utf-8") as f:
        still = json.load(f).get("still", {})
    return int(still.get("width", 0)), int(still.get("height", 0)), int(still.get("max_bytes", 0))


def png_size(path):
    """(width, height) from the PNG header, or None if it is not a PNG."""
    with open(path, "rb") as f:
        head = f.read(24)
    # 8-byte signature, then the IHDR chunk: length (4), type (4), width (4), height (4).
    if len(head) < 24 or head[:8] != PNG_SIGNATURE or head[12:16] != b"IHDR":
        return None
    return struct.unpack(">II", head[16:24])


def check(files, maintainer=False):
    """Every problem, one plain line each. [] is good. `maintainer`: a picture
    may go with a file that is already in the repo."""
    max_w, max_h, max_bytes = limits()
    changed = set(files)
    problems = []
    for path in files:
        if not path.startswith(PIC_DIR) or not os.path.exists(path):
            continue  # not a picture, or the pull request deletes it
        parts = path[len(PIC_DIR):].split("/")
        if len(parts) != 2 or parts[0] not in KINDS:
            problems.append("%s: only %s<kind>/<id>.png may go in %s (kinds: %s)."
                            % (path, PIC_DIR, PIC_DIR, ", ".join(sorted(KINDS))))
            continue
        kind, name = parts
        if not name.endswith(".png"):
            problems.append("%s: the picture must be a .png file." % path)
            continue
        folder, suffixes = KINDS[kind]
        stem = name[:-len(".png")]
        # The longest suffix that fits, so "<id>_town" is never read as id "<id>_town".
        suffix = next((s for s in sorted(suffixes, key=len, reverse=True) if s and stem.endswith(s)), "")
        if suffix not in suffixes:
            problems.append("%s: a picture in %s%s/ is named %s." % (
                path, PIC_DIR, kind, " or ".join("<id>%s.png" % s for s in suffixes)))
            continue
        pid = stem[:len(stem) - len(suffix)]
        partner = folder + pid + ".json"
        if not os.path.exists(partner) or (partner not in changed and not maintainer):
            problems.append("%s: there is no %s in this pull request. The picture's name must be "
                            "the id of the file it shows%s." % (
                                path, partner, "" if suffixes == [""] else
                                " and then %s" % " or ".join(s for s in suffixes)))
        size = png_size(path)
        if size is None:
            problems.append("%s: this is not a PNG picture." % path)
            continue
        w, h = size
        if w > max_w or h > max_h:
            problems.append("%s: the picture is %d x %d; at most %d x %d (%s 'still')."
                            % (path, w, h, max_w, max_h, CONFIG))
        n = os.path.getsize(path)
        if n > max_bytes:
            problems.append("%s: the picture is %d bytes; at most %d (%s 'still')."
                            % (path, n, max_bytes, CONFIG))
    return problems


def main(argv=None):
    files = list(sys.argv[1:] if argv is None else argv)
    association = ""
    if files[:1] == ["--association"] and len(files) >= 2:
        association = files[1].upper()
        files = files[2:]
    problems = check(files, association in MAINTAINERS)
    for line in problems:
        print("picture rule: FAILED -- " + line, file=sys.stderr)
    if problems:
        return 1
    n = sum(1 for f in files if f.startswith(PIC_DIR) and os.path.exists(f))
    print("picture rule: ok (%d picture%s)" % (n, "" if n == 1 else "s"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
