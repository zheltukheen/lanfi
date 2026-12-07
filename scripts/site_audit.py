#!/usr/bin/env python3
"""Check what the published site promises a crawler.

    python3 scripts/site_audit.py

Every page under `site/` that is not `noindex` must carry exactly one canonical
URL, at least one JSON-LD block that parses as JSON, and a markdown alternate
that exists on disk. The sitemap must list each of those pages and nothing that
is not a file, and `robots.txt` must point at the sitemap. No analytics script
is allowed: the app promises no telemetry, and the site keeps the same rule.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
ORIGIN = "https://zheltukheen.github.io/lanfi"

CANONICAL = re.compile(r'<link\s+rel="canonical"\s+href="([^"]+)"')
MARKDOWN = re.compile(r'<link\s+rel="alternate"\s+type="text/markdown"\s+href="([^"]+)"')
JSON_LD = re.compile(r'<script type="application/ld\+json">(.*?)</script>', re.DOTALL)
NOINDEX = re.compile(r'<meta name="robots" content="noindex">')
ANALYTICS = ("googletagmanager", "google-analytics", "plausible.io", "posthog", "umami")

problems: list[str] = []


def fail(message: str) -> None:
    problems.append(message)


def page_url(path: Path) -> str:
    relative = path.parent.relative_to(SITE).as_posix()
    return f"{ORIGIN}/" if relative == "." else f"{ORIGIN}/{relative}/"


def audit_page(path: Path) -> bool:
    """Check one page; return True when it should appear in the sitemap."""
    text = path.read_text(encoding="utf-8")
    name = path.relative_to(SITE).as_posix()
    noindex = bool(NOINDEX.search(text))

    canonicals = CANONICAL.findall(text)
    if len(canonicals) != 1:
        fail(f"{name}: {len(canonicals)} canonical links, expected 1")
    elif not noindex and canonicals[0] != page_url(path):
        fail(f"{name}: canonical is {canonicals[0]}, expected {page_url(path)}")

    # A noindex redirect has no content of its own to describe or mirror.
    if noindex:
        return False

    blocks = JSON_LD.findall(text)
    if not blocks:
        fail(f"{name}: no JSON-LD block")
    for raw in blocks:
        try:
            data = json.loads(raw)
        except json.JSONDecodeError as error:
            fail(f"{name}: JSON-LD does not parse ({error})")
            continue
        if data.get("@context") != "https://schema.org":
            fail(f"{name}: JSON-LD without the schema.org context")
        if "@type" not in data and "@graph" not in data:
            fail(f"{name}: JSON-LD without @type or @graph")

    alternates = MARKDOWN.findall(text)
    if len(alternates) != 1:
        fail(f"{name}: {len(alternates)} markdown alternates, expected 1")
    else:
        target = (path.parent / alternates[0]).resolve()
        if not target.is_file():
            fail(f"{name}: markdown alternate {alternates[0]} does not exist")

    lowered = text.lower()
    for marker in ANALYTICS:
        if marker in lowered:
            fail(f"{name}: analytics script {marker}")

    return True


def audit_sitemap(pages: set[str]) -> None:
    sitemap = SITE / "sitemap.xml"
    if not sitemap.is_file():
        fail("sitemap.xml is missing")
        return
    locations = re.findall(r"<loc>([^<]+)</loc>", sitemap.read_text(encoding="utf-8"))
    if not locations:
        fail("sitemap.xml lists no URLs")
    listed: set[str] = set()
    for location in locations:
        if not location.startswith(f"{ORIGIN}/"):
            fail(f"sitemap: {location} is outside {ORIGIN}")
            continue
        relative = location[len(f"{ORIGIN}/") :]
        target = SITE / relative / "index.html" if relative else SITE / "index.html"
        if not target.is_file():
            fail(f"sitemap: {location} has no index.html")
        if location in listed:
            fail(f"sitemap: {location} is listed twice")
        listed.add(location)

    for page in sorted(pages - listed):
        fail(f"sitemap: {page} is published but not listed")


def audit_robots() -> None:
    robots = SITE / "robots.txt"
    if not robots.is_file():
        fail("robots.txt is missing")
        return
    if f"Sitemap: {ORIGIN}/sitemap.xml" not in robots.read_text(encoding="utf-8"):
        fail("robots.txt does not point at the sitemap")


def main() -> int:
    pages = {page_url(path) for path in sorted(SITE.rglob("index.html")) if audit_page(path)}
    audit_sitemap(pages)
    audit_robots()

    if problems:
        print("site audit failed:")
        for problem in problems:
            print(f"  - {problem}")
        return 1

    print(f"site audit: {len(pages)} pages, canonical and JSON-LD present, alternates on disk")
    return 0


if __name__ == "__main__":
    sys.exit(main())
