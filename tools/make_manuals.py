#!/usr/bin/env python3
"""docs/manual_en.md and docs/manual_gr.md -> docs/manual_en.pdf, manual_gr.pdf

    python3 tools/make_manuals.py            (make docs)

Each manual is turned into an HTML page (python-markdown, tables, a style sheet
for A4) in build/manual/, then printed to PDF by a headless Chrome or Edge
(the Windows one under WSL, or chromium / google-chrome on Linux). The
screenshots in docs/img come from tools/manual_shots.py.
"""
import html
import os
import re
import shutil
import subprocess
import sys
import tempfile

import markdown

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, "docs")
OUT = os.path.join(ROOT, "build", "manual")
LANGS = {"en": "en", "gr": "el"}

CSS = """
@page { size: A4; margin: 16mm 16mm 18mm 16mm; }
html { font-size: 10.5pt; }
body { font-family: "Segoe UI", "Noto Sans", "DejaVu Sans", Arial, sans-serif;
       color: #1d1d24; line-height: 1.45; margin: 0; }
h1 { font-size: 30pt; margin: 30mm 0 2mm; text-align: center; color: #b0107a;
     letter-spacing: 0.04em; }
h1 + p { text-align: center; font-size: 13pt; margin: 0 0 10mm; }
h2 { font-size: 17pt; color: #b0107a; border-bottom: 2px solid #f0c000;
     padding-bottom: 2px; margin: 9mm 0 3mm; break-after: avoid; }
h3 { font-size: 12.5pt; color: #1a3aa0; margin: 6mm 0 2mm; break-after: avoid; }
p, li { margin: 0 0 2.2mm; }
ul, ol { padding-left: 6mm; margin: 0 0 3mm; }
a { color: #1a3aa0; text-decoration: none; }
code, pre { font-family: Consolas, "DejaVu Sans Mono", monospace; }
pre { background: #10142a; color: #f8e030; padding: 3mm 5mm; border-radius: 2mm;
      font-size: 11pt; }
table { border-collapse: collapse; margin: 2mm 0 4mm; width: 100%;
        break-inside: avoid; font-size: 9.5pt; }
th { background: #1a3aa0; color: white; text-align: left; padding: 1.4mm 2mm; }
td { border-bottom: 1px solid #d8d8e4; padding: 1.2mm 2mm; vertical-align: top; }
tr:nth-child(even) td { background: #f4f4fa; }
figure { margin: 3mm 0 5mm; text-align: center; break-inside: avoid; }
figure img { width: 64%; image-rendering: pixelated; border: 1px solid #222;
             box-shadow: 0 1mm 3mm rgba(0,0,0,0.25); }
figcaption { font-size: 9pt; color: #555; margin-top: 1.5mm; font-style: italic; }
.cover figure img { width: 92%; }
.cover p:last-child { text-align: center; margin-top: 8mm; font-style: italic; }
.pb { break-after: page; }
p:has(+ table), p:has(+ figure), h3:has(+ table) { break-after: avoid; }
"""


def slug(text):
    """GitHub's heading anchors: lower case, punctuation dropped, spaces to -."""
    text = re.sub(r"<[^>]+>", "", html.unescape(text)).strip().lower()
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", "-")


def to_html(md_text, lang):
    body = markdown.markdown(md_text, extensions=["tables", "fenced_code"])
    # headings get GitHub-style ids, so the contents links work in the PDF too
    body = re.sub(r"<h([23])>(.*?)</h\1>",
                  lambda m: f'<h{m[1]} id="{slug(m[2])}">{m[2]}</h{m[1]}>', body)
    # a picture on its own line becomes a figure, its alt text the caption
    body = re.sub(r'<p><img alt="([^"]*)" src="img/([^"]+)" ?/?></p>',
                  lambda m: f'<figure><img src="{IMG_URL}/{m[2]}" alt="{m[1]}">'
                            f'<figcaption>{m[1]}</figcaption></figure>', body)
    # everything up to the first page break is the cover
    head, sep, rest = body.partition('<div class="pb"></div>')
    if sep:
        body = f'<div class="cover">{head}</div>{sep}{rest}'
    return (f'<!doctype html><html lang="{LANGS[lang]}"><head><meta charset="utf-8">'
            f"<title>Arcade Tycoon: Ufadiko</title><style>{CSS}</style></head>"
            f"<body>{body}</body></html>")


def win_path(path):
    return subprocess.run(["wslpath", "-w", path], capture_output=True, text=True,
                          check=True).stdout.strip()


def find_browser():
    """(command, windows?) for a Chromium-type browser that can print to PDF."""
    for exe in ("/mnt/c/Program Files/Google/Chrome/Application/chrome.exe",
                "/mnt/c/Program Files (x86)/Google/Chrome/Application/chrome.exe",
                "/mnt/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"):
        if os.path.exists(exe):
            return exe, True
    for exe in ("chromium", "chromium-browser", "google-chrome"):
        if shutil.which(exe):
            return shutil.which(exe), False
    sys.exit("no Chrome / Chromium / Edge found to print the PDFs")


def print_pdf(browser, windows, html_path, pdf_path):
    if windows:
        url = file_url(html_path)
        profile = tempfile.mkdtemp(dir=OUT, prefix="profile-")
        args = [browser, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                f"--user-data-dir={win_path(profile)}",
                f"--print-to-pdf={win_path(pdf_path)}", url]
    else:
        profile = tempfile.mkdtemp(prefix="ufadiko-pdf-")
        args = [browser, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                f"--user-data-dir={profile}", f"--print-to-pdf={pdf_path}",
                "file://" + html_path]
    if os.path.exists(pdf_path):
        os.remove(pdf_path)
    subprocess.run(args, capture_output=True, timeout=180)
    shutil.rmtree(profile, ignore_errors=True)
    if not os.path.exists(pdf_path):
        sys.exit(f"printing {os.path.basename(pdf_path)} failed")


IMG_URL = ""


def file_url(path):
    """\\\\wsl.localhost\\Ubuntu\\... -> file://wsl.localhost/Ubuntu/..."""
    return "file:" + win_path(path).replace("\\", "/")


def main():
    global IMG_URL
    os.makedirs(OUT, exist_ok=True)
    browser, windows = find_browser()
    if windows:
        IMG_URL = file_url(os.path.join(DOCS, "img"))
    else:
        IMG_URL = "file://" + os.path.join(DOCS, "img")
    for lang in LANGS:
        src = os.path.join(DOCS, f"manual_{lang}.md")
        page = os.path.join(OUT, f"manual_{lang}.html")
        with open(src, encoding="utf-8") as f, open(page, "w", encoding="utf-8") as out:
            out.write(to_html(f.read(), lang))
        pdf = os.path.join(DOCS, f"manual_{lang}.pdf")
        print_pdf(browser, windows, page, pdf)
        print(f"  {os.path.relpath(pdf, ROOT)}  ({os.path.getsize(pdf) // 1024} KB)")


if __name__ == "__main__":
    main()
