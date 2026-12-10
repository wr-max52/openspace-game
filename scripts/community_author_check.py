#!/usr/bin/env python3
"""Issue #1178: the author rule for community pull requests.

Every stall keeper or planet file a pull request adds or changes
(content/community/npcs/<id>.json, content/community/planets/<id>.json, the
second since issue #1193) must name, in its "author" field, the GitHub account
that opened the pull request (case does not matter). A file that was already
in the repo must have been theirs too, so nobody can take over someone else's
stall keeper or planet by writing their own name in it. Deleting a file counts
the same way.

A maintainer's own pull request (author association OWNER, MEMBER or
COLLABORATOR) may carry anyone's file, so the rule is skipped for them.

The workflow (.github/workflows/community.yml) runs it on every community
pull request. Run it by hand from the repo root:

  python3 scripts/community_author_check.py --opener some-handle \\
      [--association NONE] [--base origin/main] FILE...

FILE is every file the pull request changes. Files outside
content/community/npcs/ and content/community/planets/ are ignored here (the
folder rule covers them).
--base is the commit the pull request goes into; with it, files that were
already there are checked as they were before, too.
Exit 0: all good. Exit 1: something failed, and each line says the file,
the field and why.
"""

import argparse
import json
import os
import subprocess
import sys

KIND_DIRS = {
    # The folder of each kind's files -> what a file there is called.
    "content/community/npcs/": "stall keeper",
    "content/community/planets/": "planet",      # issue #1193
}
MAINTAINERS = ("OWNER", "MEMBER", "COLLABORATOR")


def kind_of(path):
    """What the file is ("stall keeper", "planet"), or "" if it is not a community file."""
    for folder, what in KIND_DIRS.items():
        rest = path[len(folder):] if path.startswith(folder) else ""
        if rest.endswith(".json") and "/" not in rest:
            return what
    return ""


def is_community_file(path):
    """A stall keeper or planet file: the files this rule covers."""
    return kind_of(path) != ""


def author_of(text):
    """The "author" field of a file's text, or None with the reason."""
    try:
        data = json.loads(text)
    except ValueError as e:
        return None, "is not valid JSON (%s)" % e
    if not isinstance(data, dict):
        return None, "is not a JSON object"
    author = data.get("author")
    if not isinstance(author, str) or not author.strip():
        return None, "has no 'author' field. Put your GitHub handle in it"
    return author.strip(), ""


def old_text(base, path):
    """The file as it was at `base`, or None if it was not there."""
    try:
        out = subprocess.run(["git", "show", "%s:%s" % (base, path)],
                             capture_output=True, check=True)
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None
    return out.stdout.decode("utf-8", "replace")


def check(files, opener, association, base):
    """Every problem, one plain line each. [] is good."""
    problems = []
    if association.upper() in MAINTAINERS:
        return problems
    me = opener.strip().lower()
    for path in files:
        if not is_community_file(path):
            continue
        if os.path.exists(path):
            with open(path, encoding="utf-8", errors="replace") as f:
                author, why = author_of(f.read())
            if author is None:
                problems.append("%s: field 'author': the file %s." % (path, why))
            elif author.lower() != me:
                problems.append(
                    "%s: field 'author' is '%s', but this pull request was opened by '%s'. "
                    "The author must be the account that opens the pull request." % (path, author, opener))
        if base:
            before = old_text(base, path)
            if before is None:
                continue
            author, _ = author_of(before)
            if author is None or author.lower() != me:
                what = "deletes" if not os.path.exists(path) else "changes"
                problems.append(
                    "%s: field 'author': this pull request %s a %s made by '%s'. "
                    "Only they (or a maintainer) can change or remove it." % (path, what, kind_of(path), author or "nobody"))
    return problems


def main(argv=None):
    p = argparse.ArgumentParser(description="Community pull requests: the file's author is who opened it.")
    p.add_argument("--opener", required=True, help="GitHub login of who opened the pull request")
    p.add_argument("--association", default="NONE",
                   help="their author association (OWNER, MEMBER and COLLABORATOR skip the rule)")
    p.add_argument("--base", default="", help="the commit the pull request goes into (checks files already there)")
    p.add_argument("files", nargs="*", help="every file the pull request changes")
    a = p.parse_args(argv)

    if a.association.upper() in MAINTAINERS:
        print("author rule: skipped, %s is a maintainer (%s)" % (a.opener, a.association.upper()))
        return 0
    problems = check(a.files, a.opener, a.association, a.base)
    for line in problems:
        print("author rule: FAILED -- " + line, file=sys.stderr)
    if problems:
        return 1
    n = sum(1 for f in a.files if is_community_file(f))
    print("author rule: ok (%d community file%s checked, all %s's)" % (n, "" if n == 1 else "s", a.opener))
    return 0


if __name__ == "__main__":
    sys.exit(main())
