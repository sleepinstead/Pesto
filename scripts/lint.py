#!/usr/bin/env python3 -I
"""Pesto's own lint: the bug classes that kept shipping, as rules over Sources/Pesto and PestoCore.

Existing code is grandfathered in Tests/lint-baseline.txt (rule, file, count); a file that
gains a finding fails, one that loses one is reported so the baseline can come down
(scripts/lint.py --update-baseline). Rules:

  layer-colour-outside-transaction
      A colour or opacity set on a CALayer Pesto made itself (not a view's backing layer)
      outside CATransaction.begin()/commit() with actions disabled animates for 0.25 s:
      a flash on every theme or window-activation change. Inits are exempt (not on screen), and
      so is a layer whose `actions` map the property to NSNull().
  timer-outside-scheduler
      Timer.scheduledTimer in App/ or Services/: decisions taken from time run on the
      injectable clock (Scheduler), or no test can reach them. UI animation timers are exempt.
  wall-clock-in-decision
      Date() in a file whose decisions run on the clock (store, tab sleep, live folders).
  wait-until-exit
      Process.waitUntilExit() in the app or PestoCore: it looks for the child's end on a run-loop timer and returned about
      70 ms after it, every call, which a live folder's plugin paid on each refresh (7 Dec 2026). Use PestoCore's
      ProcessExit, made before run(), which returns as the child ends.
  noescape-block-in-c-type
      A @convention(c) function type (a method called through unsafeBitCast) whose @convention(block) parameter isn't
      @escaping. Objective-C keeps such handlers past the call, and a non-escaping block it kept traps: "closure argument
      passed as @noescape to Objective-C has escaped" (WebKitBrowser's script without a click, 7 Dec 2026).
  raw-observation-tracking
      withObservationTracking reached directly. The closure must read properties of an
      @Observable class; a struct copied out before it (or a plain class) is never tracked and
      the view silently stops updating. New sites go through PestoCore's observeChanges(of:apply:),
      where that is reviewed once.
  importer-without-fixture
      An importer (enum …Importer) without a checked-in profile under Tests/Fixtures/<Name>:
      parsers are tested against files in the source browser's format, not dictionaries.
  browser-logo-without-png
      A browser in the import list (Services/Import/BrowserSources.swift) without resources/browsers/<id>.png.
      A browser that isn't on this Mac shows that logo, dimmed, or else a globe: Phi and Crest did (7 Dec 2026).
      Safari is always on the Mac, and the bookmarks file shows the HTML file icon.
  core-platform-import
      Packages/PestoCore importing AppKit, Cocoa, SwiftUI, UIKit or PestoEngine. The core is models and
      decisions that build and test without a window or Chromium (bug-51); what needs one stays in
      the app, with the pure part in PestoCore (Shortcut over KeyChord, FaviconCache over FaviconKey).
  legacy-notifications-in-app
      NSUserNotificationCenter or NSUserNotification anywhere in Sources/Pesto. macOS keeps an app on one kind of
      notification client and remembers it: once 0.1.65-0.1.67 had used UNUserNotificationCenter, it refused every
      NSUserNotificationCenter banner from Pesto for good ("You can't mix modern clients with legacy clients", GitHub
      bug-1310). Notify Me and Chromium's page banners (PestoModernNotifications) both go through UNUserNotificationCenter;
      Pesto's own notices through SystemPageWatchNotificationCenter.
  page-capture-one-at-a-time
      Page.captureScreenshot sent straight to a page (sendDevToolsMethod) anywhere but Services/PageCapture.swift.
      Chromium takes a clipped or full-page capture by emulating a size on the live page, and a capture started inside
      another kept that size as the page's own and put it back last: MCP's full-page page_screenshot with the tab's
      thumbnail inside it left the page small in its corner (bug-1180). Use browser.captureScreenshot(params:),
      which waits for the page's earlier captures.
  perf-no-network
      Networking (URLSession, CFNetwork, Network.framework, sockets) under either Perf folder: the
      performance recorder never sends anything anywhere (bug-91); the export is the user's to share.
  sidebar-responsive-scrolling
      A plain NSScrollView() under UI/Sidebar. AppKit's responsive scrolling takes a gesture's
      events off the window's scroll monitor once it starts over such a view, so a space or
      Library swipe begun there never arrives, or loses its end and stays between two pages (the
      Library's Downloads list, 9 Nov 2026). Use SidebarListScrollView, which opts out.
  swiftpm-bin-guess
      A shell script spelling SwiftPM's bin folder (<scratch>/<arch>-apple-macosx/<config>) instead of
      asking `swift build … --show-bin-path`. With --arch, as build.sh builds, Xcode 27's SwiftPM puts
      products in <scratch>/out/Products/<Config>, and a checkout that built before keeps its old
      <arch>-apple-macosx folder: build.sh packaged an 11-day-old Pesto from it (6 Dec 2026, after bug-1264).
  local-type-in-long-function
      A type declared inside a function body (struct, class, enum, actor, protocol, typealias) more than
      LONG_FUNCTION lines long. The compiler can't skip such a body when it emits the module, which every
      build does, even for one changed line: a typealias in AppDelegate.handleInternalURL (4,238 lines)
      cost each build about 4 s (6 Dec 2026). Declare the type outside the function, or spell its name out.
  observable-long-body
      An @Observable class whose body is more than OBSERVABLE_BODY lines. The macro's expansion reads the whole body,
      and every compile job of a file that looks up one of the class's members expands it again: SidebarStore's
      4,000-line body cost each such job about 10 G instructions, a second (6 Dec 2026). Keep stored properties and
      initializers in the body and move methods and computed properties into an extension in the same file, which
      sees its private members just the same.
  perf-boundary
      The performance recorder stays removable (bug-91, docs/performance.md): outside its two folders
      only the files in PERF_CALLERS reach it, and inside Sources/Pesto/Perf only PerfEngine.swift sees
      Chromium (PestoEngine), so the facade and recorder compile in the test harnesses.
"""
import collections
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCES = os.path.join(ROOT, "Sources", "Pesto")
CORE = os.path.join(ROOT, "Packages", "PestoCore", "Sources")
BASELINE = os.path.join(ROOT, "Tests", "lint-baseline.txt")

LAYER_SET = re.compile(r"\b(?!layer\b)(\w*[Ll]ayer)\.(backgroundColor|borderColor|colors|opacity|shadowColor|fillColor|strokeColor)\s*=")
FUNC_START = re.compile(r"^\s*(?:@\w+\s+)*(?:(?:private|fileprivate|internal|public|override|static|final|class|nonisolated|convenience|required|@objc)\s+)*(func\s|init[(?!])")
CORE_IMPORT = re.compile(r"^\s*(?:@\w+\s+)*import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?(AppKit|Cocoa|SwiftUI|UIKit|PestoEngine)\b")
PERF_DIRS = ("Perf/",)
PERF_CORE = os.path.join("Packages", "PestoCore", "Sources", "PestoCore", "Perf") + os.sep
PERF_CALLERS = {"App/main.swift", "App/AppDelegate.swift",
                "Services/BrowserManager.swift", "Services/Persistence.swift",
                "Services/HitchMonitor.swift", "Services/Diagnostics.swift", "Services/ExtensionActions.swift",
                "UI/Settings/SettingsBlocks.swift"}
PERF_NAME = re.compile(r"\b(?:Perf(?:[A-Z]\w*)?|PerformancePane)\b")
LEGACY_NOTIFICATIONS = re.compile(r"\bNSUserNotification\w*\b")
NETWORK = re.compile(r"\bURLSession\b|\bCFNetwork\b|\bNWConnection\b|\bNWPathMonitor\b|^\s*import\s+Network\b|\bCFSocket\w*|\bCFStream\w*|\bsocket\(")
CLOCK_FILES = {"Services/SidebarStore.swift", "Services/BrowserManager.swift", "Services/LiveFolderManager.swift",
               "Services/SidebarIntegrity.swift", "App/AppComposition.swift"}


LONG_FUNCTION = 200
OBSERVABLE_BODY = 300
OBSERVABLE = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*@Observable\b")
OBSERVABLE_TYPE = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:private|fileprivate|internal|public|final)\s+)*(?:class|struct)\s+\w")
LOCAL_FUNC = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:private|fileprivate|internal|public|override|static|final|class|"
                        r"nonisolated|convenience|required|mutating)\s+)*(?:func\s|init[(?!<]|deinit\b)")
LOCAL_TYPE = re.compile(r"^\s*(?:(?:private|fileprivate|final|indirect)\s+)*(?:struct|class|enum|actor|typealias|protocol)\s+\w")


def brace_delta(line, state):
    """{ minus } outside string literals and // comments; state["multi"] carries an open \"\"\" string across lines."""
    n, i = 0, 0
    while i < len(line):
        if state["multi"]:
            j = line.find('"""', i)
            if j < 0:
                return n
            state["multi"], i = False, j + 3
            continue
        if line.startswith('"""', i):
            state["multi"], i = True, i + 3
            continue
        c = line[i]
        if c == '"':
            j = i + 1
            while j < len(line) and line[j] != '"':
                j += 2 if line[j] == "\\" else 1
            i = j + 1
            continue
        if line.startswith("//", i):
            return n
        n += (c == "{") - (c == "}")
        i += 1
    return n


def long_functions_with_local_types(lines, limit=LONG_FUNCTION):
    """(first line, length) of each function body longer than `limit` lines that declares a type inside it."""
    out = []
    for i, line in enumerate(lines):
        if not LOCAL_FUNC.match(line):
            continue
        state, depth, opened, has_type, j = {"multi": False}, 0, False, False, i
        while j < len(lines):
            if j > i and depth >= 1 and LOCAL_TYPE.match(lines[j]):
                has_type = True
            depth += brace_delta(lines[j], state)
            opened = opened or depth > 0
            if (opened and depth <= 0) or (not opened and j > i + 5):  # the end, or a requirement with no body
                break
            j += 1
        if opened and has_type and j - i + 1 > limit:
            out.append((i + 1, j - i + 1))
    return out


def observable_long_bodies(lines, limit=OBSERVABLE_BODY):
    """(line of the type, body length) of each @Observable class or struct whose body is longer than `limit` lines."""
    out = []
    for i, line in enumerate(lines):
        if not OBSERVABLE.match(code(line)):
            continue
        j = i
        while j < len(lines) and j < i + 3 and not OBSERVABLE_TYPE.match(code(lines[j])):
            j += 1
        if j >= len(lines) or not OBSERVABLE_TYPE.match(code(lines[j])):
            continue
        state, depth, opened, k = {"multi": False}, 0, False, j
        while k < len(lines):
            depth += brace_delta(lines[k], state)
            opened = opened or depth > 0
            if opened and depth <= 0:
                break
            k += 1
        if k - j - 1 > limit:
            out.append((j + 1, k - j - 1))
    return out


def waits_until_exit(line):
    """Process.waitUntilExit() called on this line, outside a comment (wait-until-exit)."""
    return ".waitUntilExit()" in code(line)


NOESCAPE_BLOCK = re.compile(r"@convention\(c\).*?(?<!@escaping )@convention\(block\)")


def noescape_block_in_c_type(line):
    """A @convention(c) type on this line with a block parameter that isn't @escaping (noescape-block-in-c-type)."""
    return bool(NOESCAPE_BLOCK.search(code(line)))


def swift_files():
    for dirpath, _, names in os.walk(SOURCES):
        for n in sorted(names):
            if n.endswith(".swift"):
                full = os.path.join(dirpath, n)
                yield os.path.relpath(full, SOURCES), full


def code(line):
    """The line without a trailing // comment (good enough: no rule matches inside strings)."""
    return line.split("//", 1)[0]


def findings():
    out = collections.Counter()
    where = collections.defaultdict(list)

    def hit(rule, rel, lineno):
        out[(rule, rel)] += 1
        where[(rule, rel)].append(lineno)

    for rel, full in swift_files():
        with open(full, encoding="utf-8") as f:
            lines = f.readlines()
        depth, in_init = 0, False
        top = rel.split("/", 1)[0]
        # Layers with the animation turned off for good: fillLayer.actions = ["backgroundColor": NSNull(), …]
        quiet = {(name, prop) for name, body in re.findall(r"\b(\w+)\.actions\s*=\s*\[([^\]]*)\]", "".join(lines))
                 for prop in re.findall(r'"(\w+)"\s*:\s*NSNull\(\)', body)}
        for start, _ in long_functions_with_local_types(lines):
            hit("local-type-in-long-function", rel, start)
        for start, _ in observable_long_bodies(lines):
            hit("observable-long-body", rel, start)
        for i, raw in enumerate(lines, 1):
            line = code(raw)
            m = FUNC_START.match(line)
            if m:
                depth, in_init = 0, m.group(1).startswith("init")
            depth += line.count("CATransaction.begin()") - line.count("CATransaction.commit()")
            for m in LAYER_SET.finditer(line):
                if depth <= 0 and not in_init and "setDisableActions" not in line and (m.group(1), m.group(2)) not in quiet:
                    hit("layer-colour-outside-transaction", rel, i)
            if "Timer.scheduledTimer" in line and top in ("App", "Services") and rel != "Services/Scheduler.swift":
                hit("timer-outside-scheduler", rel, i)
            if rel in CLOCK_FILES and re.search(r"\bDate\(\)", line):
                hit("wall-clock-in-decision", rel, i)
            if "withObservationTracking" in line:
                hit("raw-observation-tracking", rel, i)
            if waits_until_exit(raw):
                hit("wait-until-exit", rel, i)
            if noescape_block_in_c_type(raw):
                hit("noescape-block-in-c-type", rel, i)
            if LEGACY_NOTIFICATIONS.search(line):
                hit("legacy-notifications-in-app", rel, i)
            if 'sendDevToolsMethod("Page.captureScreenshot"' in line and rel != "Services/PageCapture.swift":
                hit("page-capture-one-at-a-time", rel, i)
            if rel.startswith(PERF_DIRS):
                if NETWORK.search(line):
                    hit("perf-no-network", rel, i)
                if CORE_IMPORT.match(line) and re.search(r"\bPestoEngine\b", line) and rel != "Perf/PerfEngine.swift":
                    hit("perf-boundary", rel, i)
            elif rel not in PERF_CALLERS and PERF_NAME.search(line):
                hit("perf-boundary", rel, i)
            if rel.startswith("UI/Sidebar/") and re.search(r"\bNSScrollView\(\)", line):
                hit("sidebar-responsive-scrolling", rel, i)
            for name in re.findall(r"\benum (\w+)Importer\b", line):
                # ExtensionImporter reads any Chromium profile, so its fixtures are the browsers' own.
                if name != "Extension" and not os.path.isdir(os.path.join(ROOT, "Tests", "Fixtures", name)):
                    hit("importer-without-fixture", f"{rel}:{name}", i)
            if rel == "Services/Import/BrowserSources.swift":
                for browser in re.findall(r'\b(?:ImportSource\(id: |chromium\()"([\w-]+)"', line):
                    if browser not in ("safari", "bookmarks-file") and \
                            not os.path.isfile(os.path.join(ROOT, "resources", "browsers", f"{browser}.png")):
                        hit("browser-logo-without-png", f"{rel}:{browser}", i)
    for dirpath, _, names in os.walk(CORE):
        for n in sorted(names):
            if n.endswith(".swift"):
                full = os.path.join(dirpath, n)
                with open(full, encoding="utf-8") as f:
                    core_lines = f.readlines()
                for start, _ in long_functions_with_local_types(core_lines):
                    hit("local-type-in-long-function", os.path.relpath(full, ROOT), start)
                for start, _ in observable_long_bodies(core_lines):
                    hit("observable-long-body", os.path.relpath(full, ROOT), start)
                for i, line in enumerate(core_lines, 1):
                    if CORE_IMPORT.match(code(line)):
                        hit("core-platform-import", os.path.relpath(full, ROOT), i)
                    if waits_until_exit(line):
                        hit("wait-until-exit", os.path.relpath(full, ROOT), i)
                    if os.path.relpath(full, ROOT).startswith(PERF_CORE) and NETWORK.search(code(line)):
                        hit("perf-no-network", os.path.relpath(full, ROOT), i)
    for folder in ("scripts", "Tests", "Tests/harnesses"):
        for n in sorted(os.listdir(os.path.join(ROOT, folder))):
            if n.endswith(".sh"):
                rel = os.path.join(folder, n)
                with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
                    for i, line in enumerate(f, 1):
                        if not line.lstrip().startswith("#") and re.search(r"-apple-macosx/", line):
                            hit("swiftpm-bin-guess", rel, i)
    return out, where


def load_baseline():
    base = collections.Counter()
    if os.path.exists(BASELINE):
        with open(BASELINE, encoding="utf-8") as f:
            for line in f:
                if line.strip() and not line.startswith("#"):
                    rule, rel, n = line.rstrip("\n").split("\t")
                    base[(rule, rel)] = int(n)
    return base


def main():
    found, where = findings()
    if "--update-baseline" in sys.argv:
        with open(BASELINE, "w", encoding="utf-8") as f:
            f.write("# scripts/lint.py findings in code older than the rule. Only ever lower these.\n")
            for (rule, rel), n in sorted(found.items()):
                f.write(f"{rule}\t{rel}\t{n}\n")
        print(f"Baseline: {sum(found.values())} findings in {len(found)} files")
        return 0
    base = load_baseline()
    failed = False
    for key, n in sorted(found.items()):
        if n > base.get(key, 0):
            failed = True
            rule, rel = key
            lines = ", ".join(map(str, where[key]))
            path = rel.split(":")[0]
            print(f"{path if path.startswith(('Packages/', 'resources/', 'scripts/', 'Tests/')) else 'Sources/Pesto/' + path}: {rule}: {n} (baseline {base.get(key, 0)}), lines {lines}")
    lower = [(k, base[k], found.get(k, 0)) for k in sorted(base) if found.get(k, 0) < base[k]]
    for (rule, rel), was, now in lower:
        print(f"note: {rel}: {rule} down from {was} to {now}; run scripts/lint.py --update-baseline")
    if failed:
        print("lint: new findings (see the rule descriptions at the top of scripts/lint.py)")
        return 1
    print(f"lint: clean ({sum(found.values())} grandfathered findings)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
