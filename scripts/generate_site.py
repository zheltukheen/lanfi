#!/usr/bin/env python3
"""Generate the site's changelog page, sitemap and robots file.

    python3 scripts/generate_site.py

`CHANGELOG.md` is the source: its newest released sections become
`site/changelog/index.html` and `site/changelog/index.md`, and the page list
below becomes `site/sitemap.xml` and `site/robots.txt`. Everything this writes
is checked in, so the site stays a set of static files that GitHub Pages can
serve; `scripts/site_audit.py` verifies the result.
"""

from __future__ import annotations

import html
import re
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
CHANGELOG = ROOT / "CHANGELOG.md"

ORIGIN = "https://zheltukheen.github.io/lanfi"

# Every published page, relative to the site root. `site/download/` is not
# here: it is a `noindex` redirect whose canonical URL is the DMG download.
PAGES = ("", "ru/", "compare/", "changelog/")

# How many released versions the page carries. The rest stays in CHANGELOG.md.
RELEASES_ON_PAGE = 12

MONTHS = (
    "January",
    "February",
    "March",
    "April",
    "May",
    "June",
    "July",
    "August",
    "September",
    "October",
    "November",
    "December",
)


@dataclass
class Section:
    title: str
    entries: list[str] = field(default_factory=list)


@dataclass
class Release:
    version: str
    date: str
    sections: list[Section] = field(default_factory=list)


def parse_changelog(text: str) -> list[Release]:
    """Read `## x.y.z — date` sections, their `### headings` and `- entries`."""
    releases: list[Release] = []
    release: Release | None = None
    section: Section | None = None

    for raw in text.splitlines():
        line = raw.rstrip()
        if line.startswith("## "):
            title = line[3:].strip()
            match = re.match(r"^(\d+\.\d+\.\d+)\s+—\s+(\d{4}-\d{2}-\d{2})$", title)
            release = Release(match.group(1), match.group(2)) if match else None
            section = None
            if release is not None:
                releases.append(release)
            continue
        if release is None:
            continue
        if line.startswith("### "):
            section = Section(line[4:].strip())
            release.sections.append(section)
            continue
        if section is None:
            continue
        if line.startswith("- ") and not raw.startswith("  "):
            section.entries.append(line[2:].strip())
        elif raw.startswith("  ") and line and section.entries:
            section.entries[-1] = f"{section.entries[-1]} {line.strip()}"

    return releases


def inline(text: str) -> str:
    """Escape and keep the two inline forms the changelog uses."""
    out = html.escape(text, quote=False)
    out = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", out)
    out = re.sub(r"`([^`]+)`", r"<code>\1</code>", out)
    return out


def format_date(day: str) -> str:
    year, month, day_of_month = (int(part) for part in day.split("-"))
    return f"{day_of_month} {MONTHS[month - 1]} {year}"


def version_anchor(version: str) -> str:
    return f"v{re.sub(r'[^0-9]+', '-', version).strip('-')}"


def render_page(title: str, description: str, body: str, json_ld: str) -> str:
    canonical = f"{ORIGIN}/changelog/"
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{html.escape(title)}</title>
  <meta name="description" content="{html.escape(description)}">
  <link rel="canonical" href="{canonical}">
  <link rel="alternate" type="text/markdown" href="index.md" title="Markdown">
  <link rel="alternate" hreflang="en" href="{canonical}">
  <link rel="alternate" hreflang="x-default" href="{canonical}">

  <meta property="og:title" content="{html.escape(title)}">
  <meta property="og:description" content="{html.escape(description)}">
  <meta property="og:url" content="{canonical}">
  <meta property="og:site_name" content="LanFi">
  <meta property="og:locale" content="en_US">
  <meta property="og:type" content="website">
  <meta property="og:image" content="{ORIGIN}/assets/lanfi-toolkit-ping.webp">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:title" content="{html.escape(title)}">
  <meta name="twitter:description" content="{html.escape(description)}">
  <meta name="twitter:image" content="{ORIGIN}/assets/lanfi-toolkit-ping.webp">
  <meta name="theme-color" content="#ffffff">
  <link rel="icon" href="../assets/favicon-32.png" sizes="32x32" type="image/png">
  <link rel="apple-touch-icon" href="../assets/apple-touch-icon.png" sizes="180x180">
  <link rel="preload" href="../assets/fonts/inter-cyrillic.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="preload" href="../assets/fonts/inter-latin.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="stylesheet" href="../styles.css">
  <script type="application/ld+json">
  {json_ld}
  </script>
</head>
<body>
  <div class="site-canvas">
    <main id="content">
      <section class="page-head">
        <div class="container">
          <nav class="crumbs" aria-label="Breadcrumb"><a href="../">LanFi</a><span aria-hidden="true">/</span><span>Changelog</span></nav>
          <h1 class="page-title">Changelog</h1>
          <p class="page-lede">{html.escape(description)}</p>
        </div>
      </section>

      <section class="page-body">
        <div class="container">
          <div class="prose">
{body}
          </div>
        </div>
      </section>
    </main>

    <footer class="footer">
      <div class="footer-inner">
        <div class="footer-main">
          <div class="footer-group">
            <h2 class="footer-heading">LanFi</h2>
            <a class="footer-link" href="../">Home</a>
            <a class="footer-link" href="../ru/" hreflang="ru">Русская версия</a>
            <a class="footer-link" href="../compare/">Comparison</a>
          </div>
          <div class="footer-group">
            <h2 class="footer-heading">Project</h2>
            <a class="footer-link" href="https://github.com/zheltukheen/lanfi">GitHub</a>
            <a class="footer-link" href="https://github.com/zheltukheen/lanfi/releases/latest">Releases</a>
            <a class="footer-link" href="https://github.com/zheltukheen/lanfi/issues">Issues</a>
          </div>
          <div class="footer-group">
            <h2 class="footer-heading">Documents</h2>
            <a class="footer-link" href="https://github.com/zheltukheen/lanfi/blob/main/CHANGELOG.md">Full changelog</a>
            <a class="footer-link" href="https://github.com/zheltukheen/lanfi/blob/main/PRIVACY.md">Privacy</a>
            <a class="footer-link" href="https://github.com/zheltukheen/lanfi/blob/main/LICENSE">License</a>
          </div>
          <div class="footer-group footer-group--author">
            <img class="footer-wordmark" src="../assets/lanfi-icon.png" alt="" width="43" height="43" loading="lazy" decoding="async" aria-hidden="true">
            <a class="footer-link" href="https://github.com/zheltukheen">Author</a>
          </div>
        </div>
        <div class="footer-legal">
          <p><span>LanFi</span> — 2025–2026, zheltukheen and project contributors.</p>
          <p>Apple, Mac and macOS are trademarks of Apple Inc. Wi‑Fi, WPA2 and WPA3 are trademarks of their respective owners. LanFi is an independent project and is not affiliated with Apple or the Wi‑Fi Alliance.</p>
        </div>
      </div>
    </footer>
  </div>
</body>
</html>
"""


def render_changelog_body(releases: list[Release]) -> str:
    parts: list[str] = []
    for release in releases:
        parts.append(f'          <article class="release" id="{version_anchor(release.version)}">')
        parts.append(f"            <h2>{inline(release.version)}</h2>")
        parts.append(f'            <p class="release-date">{format_date(release.date)}</p>')
        for section in release.sections:
            if not section.entries:
                continue
            parts.append(f"            <h3>{inline(section.title)}</h3>")
            parts.append("            <ul>")
            for entry in section.entries:
                parts.append(f"              <li>{inline(entry)}</li>")
            parts.append("            </ul>")
        parts.append("          </article>")
    return "\n".join(parts)


def render_changelog_markdown(releases: list[Release]) -> str:
    lines = [
        "# LanFi changelog",
        "",
        f"The {len(releases)} most recent releases, newest first. The full history is in",
        "[CHANGELOG.md](https://github.com/zheltukheen/lanfi/blob/main/CHANGELOG.md).",
        "",
    ]
    for release in releases:
        lines.extend([f"## {release.version} — {release.date}", ""])
        for section in release.sections:
            if not section.entries:
                continue
            lines.extend([f"### {section.title}", ""])
            lines.extend(f"- {entry}" for entry in section.entries)
            lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def write_sitemap(path: Path) -> None:
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
    ]
    lines.extend(f"  <url><loc>{ORIGIN}/{page}</loc></url>" for page in PAGES)
    lines.extend(["</urlset>", ""])
    path.write_text("\n".join(lines), encoding="utf-8")


def write_robots(path: Path) -> None:
    path.write_text(
        "User-agent: *\n"
        "Allow: /\n"
        "\n"
        f"Sitemap: {ORIGIN}/sitemap.xml\n",
        encoding="utf-8",
    )


def main() -> None:
    releases = parse_changelog(CHANGELOG.read_text(encoding="utf-8"))
    shown = releases[:RELEASES_ON_PAGE]
    if not shown:
        raise SystemExit("no released sections found in CHANGELOG.md")

    description = (
        f"Every released build of LanFi, newest first: features, fixes and the "
        f"behaviour changes that affect what you see. The {len(shown)} most recent "
        "releases are here; the full history lives in the repository."
    )
    json_ld = """{
    "@context": "https://schema.org",
    "@type": "BreadcrumbList",
    "itemListElement": [
      { "@type": "ListItem", "position": 1, "name": "LanFi", "item": "%s/" },
      { "@type": "ListItem", "position": 2, "name": "Changelog", "item": "%s/changelog/" }
    ]
  }""" % (ORIGIN, ORIGIN)

    if not shown[0].sections:
        raise SystemExit(f"release {shown[0].version} has no sections")

    page = render_page(
        "Changelog — LanFi",
        description,
        render_changelog_body(shown),
        json_ld,
    )
    (SITE / "changelog").mkdir(parents=True, exist_ok=True)
    (SITE / "changelog" / "index.html").write_text(page, encoding="utf-8")
    (SITE / "changelog" / "index.md").write_text(
        render_changelog_markdown(shown), encoding="utf-8"
    )
    write_sitemap(SITE / "sitemap.xml")
    write_robots(SITE / "robots.txt")

    print(
        f"site: changelog with {len(shown)} releases "
        f"({shown[0].version} … {shown[-1].version}), "
        f"sitemap with {len(PAGES)} pages, robots.txt"
    )


if __name__ == "__main__":
    main()
