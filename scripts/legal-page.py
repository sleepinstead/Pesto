#!/usr/bin/env python3
"""Turns one of the project's legal documents into the page Pesto Help links to.
  scripts/legal-page.py PRIVACY.md out/PRIVACY.html
Reads the Markdown those documents use: headings, paragraphs, lists, tables, bold, code and links."""
import html
import re
import sys

STYLE = """:root{color-scheme:light dark;font:16px/1.55 -apple-system,BlinkMacSystemFont,sans-serif}
body{max-width:46rem;margin:8vh auto;padding:0 2rem 20vh}h1{font-size:2.25rem;letter-spacing:-.04em}
h2{margin:2em 0 .4em;font-size:1.25rem}a{color:inherit;text-underline-offset:4px}
code{background:#8882;padding:.15em .4em;border-radius:.3em}
table{border-collapse:collapse;font-size:.9rem}td,th{text-align:left;vertical-align:top;padding:.5em .8em .5em 0;border-bottom:1px solid #8884}"""
PAGES = {"PRIVACY.md": "PRIVACY.html", "TERMS.md": "TERMS.html", "THIRD_PARTY_NOTICES.md": "THIRD_PARTY_NOTICES.html", "LICENSE": "LICENSE"}


def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*([^*]+)\*\*", r"<b>\1</b>", text)
    text = re.sub(r"&lt;(https://[^&]+)&gt;", r'<a href="\1">\1</a>', text)

    def link(m):
        target = PAGES.get(m[2], m[2])
        return f'<a href="{target}">{m[1]}</a>' if target in PAGES.values() or target.startswith("https://") else m[1]
    return re.sub(r"\[([^\]]+)\]\(([^)]+)\)", link, text)


def page(markdown):
    out, title = [], ""
    for block in re.split(r"\n\s*\n", markdown.strip()):
        lines = block.split("\n")
        if m := re.match(r"(#+) (.*)", block):
            title = title or m[2]
            out.append(f"<h{len(m[1])}>{inline(m[2])}</h{len(m[1])}>")
        elif lines[0].startswith("|"):
            rows = [[inline(c.strip()) for c in line.strip("|").split("|")] for line in lines if not re.match(r"\|[-| ]+\|$", line)]
            cells = lambda row, tag: "<tr>" + "".join(f"<{tag}>{c}</{tag}>" for c in row) + "</tr>"
            out.append("<table>" + cells(rows[0], "th") + "".join(cells(r, "td") for r in rows[1:]) + "</table>")
        elif lines[0].startswith("- "):
            items = re.split(r"\n- ", block[2:])
            out.append("<ul>" + "".join(f"<li>{inline(' '.join(i.split()))}</li>" for i in items) + "</ul>")
        else:
            out.append(f"<p>{inline(' '.join(lines))}</p>")
    csp = "default-src 'none'; style-src 'unsafe-inline'"
    return (f'<!doctype html>\n<html lang="en"><meta charset="utf-8">\n<meta http-equiv="Content-Security-Policy" content="{csp}">\n'
            f"<title>{html.escape(title)}</title>\n<style>{STYLE}</style>\n" + "\n".join(out) + "\n</html>\n")


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as source, open(sys.argv[2], "w", encoding="utf-8") as target:
        target.write(page(source.read()))
