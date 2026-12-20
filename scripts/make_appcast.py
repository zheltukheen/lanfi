#!/usr/bin/env python3
"""Generate a Sparkle 2 appcast for a single LanFi release."""

from __future__ import annotations

import argparse
import datetime as dt
import html
import pathlib
import re
import xml.etree.ElementTree as ET

HEADING = re.compile(r"^(#{1,6})\s+(.+?)\s*#*\s*$")
LIST_ITEM = re.compile(r"^(\s*)([-*+]|\d+[.)])\s+(.*)$")
RAW_HTML_LINE = re.compile(r"^</?(?:details|summary|div|p|hr|br)\b", re.IGNORECASE)
AUTOLINK = re.compile(r"<((?:https?://|mailto:)[^>\s]+)>")
HTML_TAG = re.compile(r"</?[A-Za-z][A-Za-z0-9-]*(?:\s[^>]*)?/?>")
MARKDOWN_LINK = re.compile(r"\[([^\]]+)\]\(([^)\s]+)\)")

RELEASE_NOTES_CSS = """
html { color-scheme: light dark; }
body {
  margin: 14px 16px;
  line-height: 1.45;
  word-wrap: break-word;
}
h1 { font-size: 1.35em; margin: 0 0 0.55em; }
h2 { font-size: 1.2em; margin: 1.05em 0 0.45em; }
h3 {
  font-size: 0.85em;
  font-weight: 600;
  letter-spacing: 0.06em;
  text-transform: uppercase;
  opacity: 0.68;
  margin: 1.25em 0 0.35em;
}
p { margin: 0.45em 0 0.75em; }
ul, ol { margin: 0.35em 0 0.8em; padding-left: 1.35em; }
li { margin: 0.32em 0; }
li > p { margin: 0.25em 0; }
strong { font-weight: 600; }
code {
  font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
  font-size: 0.9em;
  padding: 0.1em 0.32em;
  border-radius: 4px;
  background: rgba(127, 127, 127, 0.16);
}
pre {
  padding: 0.7em 0.85em;
  border-radius: 6px;
  overflow-x: auto;
  background: rgba(127, 127, 127, 0.14);
}
pre code { padding: 0; background: none; }
details { margin: 0.55em 0; }
summary { cursor: default; margin: 0.35em 0; }
hr { border: 0; border-top: 1px solid rgba(127, 127, 127, 0.3); margin: 1em 0; }
""".strip()


def _inline(text: str) -> str:
    """Render inline markdown and keep the small HTML subset used in notes."""
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        char = text[i]
        if char == "`":
            end = text.find("`", i + 1)
            if end != -1:
                out.append(f"<code>{html.escape(text[i + 1 : end], quote=False)}</code>")
                i = end + 1
                continue
        if text.startswith("**", i):
            end = text.find("**", i + 2)
            if end != -1:
                out.append(f"<strong>{_inline(text[i + 2 : end])}</strong>")
                i = end + 2
                continue
        if text.startswith("__", i):
            end = text.find("__", i + 2)
            if end != -1:
                out.append(f"<strong>{_inline(text[i + 2 : end])}</strong>")
                i = end + 2
                continue
        if char == "*" and i + 1 < n and not text[i + 1].isspace():
            end = text.find("*", i + 1)
            if end != -1 and not text[end - 1].isspace():
                out.append(f"<em>{_inline(text[i + 1 : end])}</em>")
                i = end + 1
                continue
        if char == "[":
            match = MARKDOWN_LINK.match(text, i)
            if match:
                label = _inline(match.group(1))
                url = html.escape(match.group(2), quote=True)
                out.append(f'<a href="{url}">{label}</a>')
                i = match.end()
                continue
        if char == "<":
            match = AUTOLINK.match(text, i)
            if match:
                url = match.group(1)
                out.append(
                    f'<a href="{html.escape(url, quote=True)}">{html.escape(url, quote=False)}</a>'
                )
                i = match.end()
                continue
            match = HTML_TAG.match(text, i)
            if match:
                out.append(match.group(0))
                i = match.end()
                continue
        if char == "&":
            out.append("&amp;")
        elif char == "<":
            out.append("&lt;")
        elif char == ">":
            out.append("&gt;")
        else:
            out.append(char)
        i += 1
    return "".join(out)


def _is_block_start(line: str) -> bool:
    stripped = line.strip()
    return (
        not stripped
        or bool(HEADING.match(stripped))
        or bool(LIST_ITEM.match(line))
        or bool(RAW_HTML_LINE.match(stripped))
        or stripped.startswith("```")
        or bool(re.fullmatch(r"(-{3,}|\*{3,}|_{3,})", stripped))
    )


def _convert_list(lines: list[str], start: int) -> tuple[str, int]:
    first = LIST_ITEM.match(lines[start])
    assert first is not None
    base_indent = len(first.group(1))
    ordered = first.group(2)[0].isdigit()
    items: list[str] = []
    i = start
    while i < len(lines):
        line = lines[i]
        if not line.strip():
            look = i
            while look < len(lines) and not lines[look].strip():
                look += 1
            if look < len(lines):
                next_match = LIST_ITEM.match(lines[look])
                if next_match and len(next_match.group(1)) == base_indent:
                    if next_match.group(2)[0].isdigit() == ordered:
                        i = look
                        continue
                    break
                if len(lines[look]) - len(lines[look].lstrip()) > base_indent:
                    i = look
                    continue
            break
        match = LIST_ITEM.match(line)
        if match and len(match.group(1)) == base_indent:
            if match.group(2)[0].isdigit() != ordered:
                break
            items.append(match.group(3).strip())
            i += 1
            continue
        if len(line) - len(line.lstrip()) > base_indent:
            items[-1] = f"{items[-1]} {line.strip()}"
            i += 1
            continue
        if not _is_block_start(line) and items:
            items[-1] = f"{items[-1]} {line.strip()}"
            i += 1
            continue
        break
    tag = "ol" if ordered else "ul"
    body = "\n".join(f"<li>{_inline(item)}</li>" for item in items)
    return f"<{tag}>\n{body}\n</{tag}>", i


def markdown_to_html(markdown: str) -> str:
    """Convert the CHANGELOG markdown notes into styled HTML for Sparkle."""
    lines = markdown.splitlines()
    blocks: list[str] = []
    i = 0
    while i < len(lines):
        line = lines[i]
        stripped = line.strip()
        if not stripped:
            i += 1
            continue
        heading = HEADING.match(stripped)
        if heading:
            level = len(heading.group(1))
            blocks.append(f"<h{level}>{_inline(heading.group(2))}</h{level}>")
            i += 1
            continue
        if stripped.startswith("```"):
            language = stripped[3:].strip()
            code: list[str] = []
            i += 1
            while i < len(lines) and not lines[i].strip().startswith("```"):
                code.append(lines[i])
                i += 1
            if i < len(lines):
                i += 1
            klass = f' class="language-{html.escape(language, quote=True)}"' if language else ""
            blocks.append(f"<pre><code{klass}>{html.escape(chr(10).join(code), quote=False)}</code></pre>")
            continue
        if re.fullmatch(r"(-{3,}|\*{3,}|_{3,})", stripped):
            blocks.append("<hr>")
            i += 1
            continue
        if RAW_HTML_LINE.match(stripped):
            blocks.append(stripped)
            i += 1
            continue
        if LIST_ITEM.match(line):
            block, i = _convert_list(lines, i)
            blocks.append(block)
            continue
        paragraph: list[str] = []
        while i < len(lines):
            candidate = lines[i]
            if not candidate.strip() or _is_block_start(candidate):
                break
            paragraph.append(candidate.strip())
            i += 1
        blocks.append(f"<p>{_inline(' '.join(paragraph))}</p>")

    return (
        "<!DOCTYPE html>\n"
        "<html>\n<head>\n"
        '<meta charset="utf-8">\n'
        f"<style>\n{RELEASE_NOTES_CSS}\n</style>\n"
        "</head>\n<body>\n"
        + "\n".join(blocks)
        + "\n</body>\n</html>"
    )


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--url", required=True, help="Download URL for the zip")
    parser.add_argument("--signature", required=True, help="Sparkle EdDSA signature")
    parser.add_argument("--length", required=True, help="Archive size in bytes")
    parser.add_argument("--notes", default="release_notes.md")
    parser.add_argument("--output", default="appcast.xml")
    parser.add_argument("--minimum-system", default="13.0")
    args = parser.parse_args()

    notes = pathlib.Path(args.notes).read_text(encoding="utf-8") if pathlib.Path(args.notes).exists() else ""
    description = markdown_to_html(notes) if notes.strip() else ""

    ET.register_namespace("sparkle", "http://www.andymatuschak.org/xml-namespaces/sparkle")
    rss = ET.Element(
        "rss",
        {
            "version": "2.0",
            "xmlns:dc": "http://purl.org/dc/elements/1.1/",
        },
    )
    channel = ET.SubElement(rss, "channel")
    ET.SubElement(channel, "title").text = "LanFi"
    ET.SubElement(channel, "link").text = "https://github.com/zheltukheen/lanfi"
    ET.SubElement(channel, "description").text = "Native macOS Wi-Fi analyzer updates"
    ET.SubElement(channel, "language").text = "en"

    item = ET.SubElement(channel, "item")
    ET.SubElement(item, "title").text = f"LanFi {args.version}"
    ET.SubElement(item, "pubDate").text = dt.datetime.now(dt.timezone.utc).strftime(
        "%a, %d %b %Y %H:%M:%S +0000"
    )
    ET.SubElement(item, "{http://www.andymatuschak.org/xml-namespaces/sparkle}version").text = args.build
    ET.SubElement(item, "{http://www.andymatuschak.org/xml-namespaces/sparkle}shortVersionString").text = args.version
    ET.SubElement(
        item, "{http://www.andymatuschak.org/xml-namespaces/sparkle}minimumSystemVersion"
    ).text = args.minimum_system
    ET.SubElement(item, "description").text = description
    ET.SubElement(
        item,
        "enclosure",
        {
            "url": args.url,
            "length": args.length,
            "{http://www.andymatuschak.org/xml-namespaces/sparkle}edSignature": args.signature,
            "type": "application/octet-stream",
        },
    )

    ET.indent(rss, space="  ")
    pathlib.Path(args.output).write_bytes(ET.tostring(rss, encoding="utf-8", xml_declaration=True))
    print(f"Wrote {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
