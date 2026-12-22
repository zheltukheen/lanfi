#!/usr/bin/env python3
"""Report localization coverage for LanFi.

Checks:

1. Does every locale have the same keys as `en`?  A key that exists only in
   `en` is a visible English string in that language.
2. Which UI literals in the Swift sources never made it into `en` at all?  Those
   fall back to their English text in every language, so they are the real
   translation backlog.
3. Does any locale define a key twice?  `.strings` parsing keeps the last
   entry and drops the earlier ones silently, so a translator who edits the
   first copy saves a change that is then overwritten at runtime.

4. Do translated format strings preserve argument positions and types?
   Reordered placeholders must carry explicit positions.

Usage:
    python3 scripts/localization_audit.py            # summary
    python3 scripts/localization_audit.py --list     # every missing key
    python3 scripts/localization_audit.py --strict   # exit 1 on gaps, duplicates or format errors
"""

from __future__ import annotations

import argparse
import glob
import io
import re
import sys

LOCALES = ["en", "de", "fr", "ru", "zh-Hans", "es", "ja"]
ROOT = "Resources"
ENTRY = re.compile(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";\s*$')

# Literals that reach SwiftUI's localization machinery. Interpolated literals
# are skipped: their runtime key is built from the format, not the source text.
UI_LITERAL = [
    re.compile(
        r'(?:Text|Button|Label|Toggle|TextField|Picker|AppButton|AppIconButton'
        r'|ToolbarIconButton|Link|Stepper|NavigationLink|Menu|TextEditor)\(\s*'
        r'"((?:[^"\\]|\\.)*)"'
    ),
    re.compile(r'localized:\s*\n?\s*"((?:[^"\\]|\\.)*)"'),
    re.compile(r'(?:\.help|accessibilityLabel)\(\s*"((?:[^"\\]|\\.)*)"'),
    re.compile(r'(?:title|message|subtitle|placeholder):\s*\n?\s*"((?:[^"\\]|\\.)*)"'),
    # Project components that take a `LocalizedStringKey`. `SectionLabel` used
    # to be called as `SectionLabel(text: "…")`, which resolved to the
    # `String` initializer and rendered verbatim in every language, so those
    # headers never showed up here either; the call sites now pass the key
    # directly and this pattern keeps them covered.
    re.compile(r'SectionLabel\(\s*"((?:[^"\\]|\\.)*)"'),
    # AppKit dialogs and table headers take a plain `String`, so a literal here
    # is never localized: `alert.informativeText = "..."` renders in English in
    # every language. Only `String(localized:)` reaches the catalogue.
    re.compile(r'(?:messageText|informativeText)\s*=\s*"((?:[^"\\]|\\.)*)"'),
    re.compile(r'addButton\(withTitle:\s*"((?:[^"\\]|\\.)*)"'),
    re.compile(r'(?:\.title|\.message)\s*=\s*"((?:[^"\\]|\\.)*)"'),
    re.compile(r'textCell:\s*"((?:[^"\\]|\\.)*)"'),
]
# Source files that are not UI copy and must not count as debt:
#   * test fixtures assert against literals, they never reach a screen;
#   * `Views/HelpView.swift` carries its own two hand-written help sets
#     (English for every non-Russian locale, Russian for `ru`) because the
#     topics are long prose. That is a documented exception in
#     docs/LOCALIZATION.md, so its literals are reported there, not here.
# `label:` is how `StatTile`, `DetailRow` and the icon toolbar buttons take
# their caption. Both components used to type it `String`, so their captions
# rendered verbatim and were invisible here as well; the call sites now pass a
# `LocalizedStringKey` and this pattern keeps them covered. Only view files are
# scanned, because services use `label:` for Bonjour types and preference
# suites, which are identifiers rather than copy.
LABEL_LITERAL = re.compile(r'label:\s*\n?\s*"((?:[^"\\]|\\.)*)"')

SKIP_FILES = (
    "Views/HelpView.swift",
    # The snapshot harness takes its own `label:`/argument pairs (`map`,
    # `survey`, `settings page`); they name a scene, not a screen.
    "Views/Toolkit/ToolkitSnapshot.swift",
)

SKIP_PREFIXES = ("http://", "https://", "x-apple.")

# Sample values and units that appear as literals in previews and fields
# (`AA:BB:CC:DD:EE:FF`, `1.1.1.1`, `-70 dBm`, `192.168.1.20`) are data, not UI
# copy, so they are not translation debt.
SKIP_SHAPES = (
    re.compile(r"^[-+]?\d"),
    re.compile(r"^[0-9A-Fa-f]{2}([:-][0-9A-Fa-f]{2})+$"),
    re.compile(r"^\d{1,3}(\.\d{1,3}){3}$"),
    re.compile(r"^[^\w\u0400-\u04FF\u4e00-\u9fff]+$"),
)


# Foundation formats used in the catalogue. Skip %% and menu bar template tokens.
FORMAT = re.compile(r"%(?:(\d+)\$)?(?:\.\d+)?(lld|ld|d|f|@)")


def arguments(value: str) -> list[tuple[int, str]]:
    matches = FORMAT.findall(value.replace("%%", ""))
    return sorted(
        (int(position) if position else index, kind)
        for index, (position, kind) in enumerate(matches, 1)
    )


def load(locale: str) -> tuple[dict[str, str], list[tuple[str, list[int]]]]:
    """Return the locale's entries and the keys it defines more than once."""
    path = f"{ROOT}/{locale}.lproj/Localizable.strings"
    entries: dict[str, str] = {}
    seen: dict[str, list[int]] = {}
    for number, line in enumerate(io.open(path, encoding="utf-8"), 1):
        match = ENTRY.match(line.strip())
        if match:
            key = match.group(1)
            entries[key] = match.group(2)
            seen.setdefault(key, []).append(number)
    duplicates = sorted(
        (key, numbers) for key, numbers in seen.items() if len(numbers) > 1
    )
    return entries, duplicates


def source_literals() -> set[str]:
    files = [
        path
        for path in glob.glob("**/*.swift", recursive=True)
        if "/.build/" not in path
        and not path.startswith("build/")
        and "Tests" not in path.split("/")
        and not path.endswith(SKIP_FILES)
    ]
    literals: set[str] = set()
    for path in files:
        text = io.open(path, encoding="utf-8").read()
        for pattern in UI_LITERAL:
            literals.update(pattern.findall(text))
        if path.startswith("Views/"):
            literals.update(LABEL_LITERAL.findall(text))
    return {
        value
        for value in literals
        if value
        and "\\(" not in value
        and not value.startswith(SKIP_PREFIXES)
        and not any(shape.match(value) for shape in SKIP_SHAPES)
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--list", action="store_true", help="print every missing key")
    parser.add_argument("--strict", action="store_true", help="exit 1 on any gap")
    args = parser.parse_args()

    loaded = {locale: load(locale) for locale in LOCALES}
    candidates = {locale: entries for locale, (entries, _) in loaded.items()}
    english = set(candidates["en"])
    literals = source_literals()
    untranslated = sorted(literals - english)

    problems = 0
    print(f"{'locale':8} {'keys':>6} {'missing vs en':>14}")
    for locale in LOCALES:
        keys = set(candidates[locale])
        missing = sorted(english - keys)
        problems += len(missing)
        print(f"{locale:8} {len(keys):6} {len(missing):14}")
        if args.list:
            for key in missing:
                print(f"    - {key}")
    print(f"\nUI literals with no catalogue entry: {len(untranslated)}")
    if args.list:
        for key in untranslated:
            print(f"    - {key}")

    # `plutil` accepts a repeated key and every reader keeps the last one, so a
    # duplicate is not a parse error: it is a dead entry that still looks live
    # to whoever edits it first.
    print("\nDuplicate keys (the last entry wins; the earlier ones are dead):")
    duplicated = 0
    for locale in LOCALES:
        duplicates = loaded[locale][1]
        duplicated += len(duplicates)
        print(f"{locale:8} {len(duplicates):6}")
        if args.list:
            for key, numbers in duplicates:
                lines = ", ".join(str(number) for number in numbers)
                print(f"    - {key}: lines {lines}")
    problems += duplicated

    print("\nFormat argument mismatches:")
    for locale, entries in candidates.items():
        invalid = sorted(key for key, value in entries.items() if arguments(key) != arguments(value))
        problems += len(invalid)
        print(f"{locale:8} {len(invalid):6}")
        if args.list:
            for key in invalid:
                print(f"    - {key}")

    if args.strict and (problems or untranslated):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
