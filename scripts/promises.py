#!/usr/bin/env python3
"""What a fixed bug's test pins stays pinned, unless someone changes it on purpose.

A test that pins a fix is marked with a bug ID (`bug-` and a number), or a crash ID (`crash-` and a few lowercase words):

    @Test(.bug(id: "bug-155")) ...                         Swift Testing
    @Test(.bug(id: "crash-perf-counter-overflow")) ...
    // promise: bug-155 crash-zen-favicon-size             a harness func (Tests/*.swift): the line
    private static func themePreview() { ... }             right above it (or its attributes)

Notes in the code name the same IDs. Tests/promises.lock holds each such test with a hash of
its code (comments and whitespace left out). A marked test that is new, changes, is renamed or is deleted fails the check
until the lock is updated:

    scripts/promises.py            check the working tree (scripts/test.sh runs it)
    scripts/promises.py --update   take the marked tests as they are now

Update the lock only when the behaviour itself is meant to change, and say so in the commit.
"""
import hashlib
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LOCK = ROOT / "Tests" / "promises.lock"
SOURCES = ["Packages/PestoCore/Tests", "Tests"]
BUG = r"bug-\d+"
CRASH = r"crash-[a-z0-9]+(?:-[a-z0-9]+)*"
# A promise's ID: a bug ("bug-155") or a crash report's fix ("crash-fedcm-dialog").
TAG = re.compile(BUG + "|" + CRASH)
BUG_TRAIT = re.compile(r'\.bug\(\s*id:\s*"(' + BUG + "|" + CRASH + r')"')
def order(promise: str):
    """Bugs by number, then crash IDs by name."""
    return (0, int(promise[4:]), "") if promise.startswith("bug-") else (1, 0, promise)


def skip_string(s: str, i: int) -> int:
    """Index just past the string literal whose opening quote (or first #) is at i."""
    hashes = 0
    while s[i] == "#":
        hashes += 1
        i += 1
    if s.startswith('"""', i):
        close = '"""' + "#" * hashes
        end = s.find(close, i + 3)
        return len(s) if end < 0 else end + len(close)
    close = '"' + "#" * hashes
    i += 1
    while i < len(s):
        if s[i] == "\\" and hashes == 0:
            i += 2
            continue
        if s.startswith(close, i):
            return i + len(close)
        if s[i] == "\n":  # unterminated single-line string: give up on it
            return i
        i += 1
    return i


def skip_comment(s: str, i: int) -> int:
    if s.startswith("//", i):
        end = s.find("\n", i)
        return len(s) if end < 0 else end
    end = s.find("*/", i + 2)
    return len(s) if end < 0 else end + 2


def balanced(s: str, i: int, open_: str, close: str) -> int:
    """Index just past the bracket matching the one at i, skipping strings and comments."""
    depth = 0
    while i < len(s):
        c = s[i]
        if c == '"' or (c == "#" and re.match(r'#+"', s[i:])):
            i = skip_string(s, i)
            continue
        if s.startswith("//", i) or s.startswith("/*", i):
            i = skip_comment(s, i)
            continue
        if c == open_:
            depth += 1
        elif c == close:
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    raise ValueError("unbalanced")


def normalise(code: str) -> str:
    code = re.sub(r"^\s*//.*$", "", code, flags=re.M)
    return " ".join(code.split())


def files():
    """(repo-relative path, text) of every Swift test file."""
    for base in SOURCES:
        for path in sorted((ROOT / base).rglob("*.swift")):
            if path.is_file() and ".build" not in path.parts:
                yield path.relative_to(ROOT).as_posix(), path.read_text()


MARK = re.compile(r"^[ \t]*//[ \t]*promise:[ \t]*((?:(?:" + BUG + "|" + CRASH + r")[ \t,]*)+)$", re.M)
# A `promise:` line that MARK doesn't read (a crash ID in capitals, a typo) would leave its test unpinned.
LOOSE = re.compile(r"^[ \t]*//[ \t]*promise:.*$", re.M)


def digest(code: str) -> str:
    return hashlib.sha256(normalise(code).encode()).hexdigest()[:12]


def promises():
    """(issue, test id, hash) for every tagged test."""
    found = []
    for rel, s in files():
        marks = list(MARK.finditer(s))
        for loose in LOOSE.finditer(s):
            if not MARK.fullmatch(loose.group(0)):
                sys.exit(f"promises: {rel}: `{loose.group(0).strip()}` names no bug ID (bug-n) or crash ID (crash-a-b)")
        for m in marks:
            fn = re.compile(r"(?:\s*(?://[^\n]*|@\w+(?:\([^)]*\))?))*\s*(?:(?:private|fileprivate|static|public|internal|nonisolated)\s+)*func\s+(\w+)").match(s, m.end())
            if not fn:
                sys.exit(f"promises: {rel}: a `// promise:` line with no func right below it")
            body_end = balanced(s, s.index("{", fn.end()), "{", "}")
            # A harness runs only what its main() calls: a promise nobody calls proves nothing.
            if len(re.findall(r"\b%s\s*\(" % fn.group(1), re.sub(r"//[^\n]*", "", s))) < 2:
                sys.exit(f"promises: {rel}::{fn.group(1)} is a promise that nothing calls")
            for issue in sorted(set(TAG.findall(m.group(1))), key=order):
                found.append((issue, f"{rel}::{fn.group(1)}", digest(s[fn.start():body_end])))
        for m in re.finditer(r"@Test\s*\(", s):
            attr_end = balanced(s, m.end() - 1, "(", ")")
            attr = s[m.start():attr_end]
            issues = sorted(set(BUG_TRAIT.findall(attr)), key=order)
            if ".bug(" not in s[m.start():attr_end] or not issues:
                continue
            if re.search(r"\.disabled\b", s[m.start():attr_end]):
                sys.exit(f"promises: {rel}: a .bug test is .disabled; a shipped promise runs or is changed on purpose")
            fn = re.compile(r"\s*func\s+(\w+)").match(s, attr_end)
            if not fn:
                sys.exit(f"promises: {rel}: a .bug test whose func doesn't follow its @Test(...)")
            body_end = balanced(s, s.index("{", fn.end()), "{", "}")
            for issue in issues:
                found.append((issue, f"{rel}::{fn.group(1)}", digest(s[m.start():body_end])))
    return found


def pinned(ids) -> str:
    issues = sum(1 for i in ids if i.startswith("bug-"))
    return f"{issues} bugs and {len(ids) - issues} crash fixes"


def write_lock(current):
    lines = [f"{issue:<8} {test}  {value}" for issue, test, value in sorted(current, key=lambda p: (order(p[0]), p[1]))]
    LOCK.write_text("# Tests that pin what a fix shipped (scripts/promises.py --update writes this file).\n" + "\n".join(lines) + "\n")


def read_lock():
    entries = {}
    for line in LOCK.read_text().splitlines() if LOCK.exists() else []:
        if line.strip() and not line.startswith("# "):
            issue, test, value = line.split()
            entries[(issue, test)] = value
    return entries


def main():
    current = promises()
    if "--update" in sys.argv[1:]:
        write_lock(current)
        print(f"promises: {len(current)} tests pinned for {pinned({i for i, _, _ in current})}")
        return 0
    locked = read_lock()
    now = {(issue, test): value for issue, test, value in current}
    problems = []
    for key, value in sorted(now.items(), key=lambda kv: (order(kv[0][0]), kv[0][1])):
        if key not in locked:
            problems.append(f"{key[0]} {key[1]} is new: lock it with scripts/promises.py --update")
        elif locked[key] != value:
            problems.append(f"{key[0]} {key[1]} changed")
    for key in sorted(set(locked) - set(now), key=lambda k: (order(k[0]), k[1])):
        problems.append(f"{key[0]} {key[1]} is gone (deleted, renamed or untagged)")
    if problems:
        print("promises: tests that pin a bug fix's or crash fix's behaviour differ from Tests/promises.lock:")
        for p in problems:
            print(f"  {p}")
        print("If the behaviour is meant to change: scripts/promises.py --update, and say why in the commit.")
        print("Otherwise put the test back.")
        return 1
    print(f"promises: {len(now)} tests pinned for {pinned({i for i, _ in now})}, unchanged")
    return 0


if __name__ == "__main__":
    sys.exit(main())
