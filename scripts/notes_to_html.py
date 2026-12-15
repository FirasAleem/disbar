#!/usr/bin/env python3
"""Converts a release-notes Markdown file (headings, bullets, paragraphs, **bold**, `code`)
into the small HTML page Sparkle shows in its update window."""
import html, re, sys

def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", text)
    text = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r'<a href="\2">\1</a>', text)
    return text

out, in_list = [], False
for raw in open(sys.argv[1], encoding="utf-8").read().splitlines():
    line = raw.strip()
    if line.startswith(("- ", "* ")):
        if not in_list:
            out.append("<ul>"); in_list = True
        out.append(f"<li>{inline(line[2:])}</li>")
        continue
    if in_list:
        out.append("</ul>"); in_list = False
    if not line:
        continue
    m = re.match(r"(#{1,6})\s+(.*)", line)
    if m:
        level = min(len(m.group(1)) + 1, 6)  # "## What's new" renders as a modest <h3>
        out.append(f"<h{level}>{inline(m.group(2))}</h{level}>")
    else:
        out.append(f"<p>{inline(line)}</p>")
if in_list:
    out.append("</ul>")

style = """<style>
:root { color-scheme: light dark; }
body { font: 13px -apple-system, system-ui, sans-serif; margin: 12px 14px; line-height: 1.45; }
h2, h3 { font-size: 14px; margin: 0 0 8px; }
ul { padding-left: 18px; margin: 0 0 10px; }
li { margin-bottom: 6px; }
p { margin: 0 0 10px; }
code { font: 12px ui-monospace, Menlo, monospace; }
a { color: -apple-system-control-accent; }
</style>"""
print(style + "\n" + "\n".join(out))
