#!/usr/bin/env python3
"""Builds the journal entries on index.html from journal.txt.

build-photos.sh runs this for you; you normally never run it by hand.

 * journal.txt holds the title / date / text for each photo, in page order.
 * Any photo in this folder that isn't in journal.txt yet gets a stub entry added
   to the bottom of journal.txt automatically, so it shows up on the page.
 * Everything between the ENTRIES:START and ENTRIES:END markers in index.html is
   regenerated every time. Edit journal.txt, not that part of index.html.
"""
import html
import os
import re
import subprocess
import sys
import time
from urllib.parse import quote

os.chdir(os.path.dirname(os.path.abspath(__file__)))

JOURNAL = "journal.txt"
PAGE = "index.html"
START = "<!-- ENTRIES:START -->"
END = "<!-- ENTRIES:END -->"
MONTHS = ["January", "February", "March", "April", "May", "June", "July",
          "August", "September", "October", "November", "December"]

JOURNAL_HEADER = """# Journal entries, shown on the page in this order (top = first).
#
# Drop a new photo in this folder and run build-photos.sh: a stub entry is added
# at the bottom of this file and appears on the page. Then fill it in here.
#
# Format:
#   == filename.jpg
#   title: Shown at the top of the card
#   date: 2026-10          (or 2026-10-27)
#   alt: Short description of the photo for screen readers (optional)
#
#   The entry text. A blank line starts a new paragraph.
#   You can use HTML here, like <a href="...">a link</a>.
"""


def run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, check=True).stdout.strip()
    except Exception:
        return ""


def photo_files():
    return sorted(f for f in os.listdir(".")
                  if os.path.isfile(f) and f.lower().endswith((".jpg", ".jpeg")))


_exif_cache = {}


def photo_date(f):
    """Returns ("YYYY-MM", sortable timestamp) from the photo's EXIF, else file time."""
    if f in _exif_cache:
        return _exif_cache[f]
    raw = run(["identify", "-format", "%[EXIF:DateTimeOriginal]", f])
    m = re.match(r"(\d{4}):(\d{2}):(\d{2})\s+(\d{2}):(\d{2}):(\d{2})", raw)
    if m:
        y, mo, d, hh, mm, ss = m.groups()
        result = (f"{y}-{mo}", f"{y}-{mo}-{d} {hh}:{mm}:{ss}")
    else:
        t = time.localtime(os.path.getmtime(f))
        result = (time.strftime("%Y-%m", t), time.strftime("%Y-%m-%d %H:%M:%S", t))
    _exif_cache[f] = result
    return result


def dims(path):
    out = run(["identify", "-format", "%w %h", path])
    try:
        w, h = (int(x) for x in out.split())
        return w, h
    except ValueError:
        return None


def pretty_date(d):
    m = re.match(r"^(\d{4})-(\d{2})(?:-(\d{2}))?$", d)
    if not m:
        return d
    year, month, day = m.group(1), int(m.group(2)), m.group(3)
    name = MONTHS[month - 1] if 1 <= month <= 12 else m.group(2)
    return f"{name} {int(day)}, {year}" if day else f"{name} {year}"


def parse(text):
    entries = []
    parts = re.split(r"(?m)^==[ \t]+", text)
    for part in parts[1:]:          # parts[0] is just the comments at the top
        lines = part.split("\n")
        fname = lines[0].strip()
        meta = {}
        i = 1
        while i < len(lines) and lines[i].strip():
            m = re.match(r"(\w+)\s*:\s*(.*)$", lines[i])
            if m:
                meta[m.group(1).lower()] = m.group(2).strip()
            i += 1
        body = "\n".join(lines[i:]).strip()
        paras = [p.strip() for p in re.split(r"\n\s*\n", body) if p.strip()]
        entries.append({
            "file": fname,
            "title": meta.get("title", ""),
            "date": meta.get("date", ""),
            "alt": meta.get("alt", ""),
            "paras": paras,
        })
    return entries


def card(e):
    f = e["file"]
    stem = os.path.splitext(f)[0]
    thumb = "thumbs/" + stem + ".jpg"
    title = e["title"] or "Untitled"
    alt = e["alt"] or title
    size = dims(thumb)
    portrait = bool(size and size[1] > size[0])
    wh = f' width="{size[0]}" height="{size[1]}"' if size else ""
    cls = "entry portrait" if portrait else "entry"

    date_html = ""
    if e["date"]:
        valid = re.match(r"^\d{4}-\d{2}(-\d{2})?$", e["date"])
        attr = f' datetime="{e["date"]}"' if valid else ""
        date_html = f'        <time{attr}>{html.escape(pretty_date(e["date"]))}</time>\n'

    paras = "".join(f"        <p>{p}</p>\n" for p in e["paras"])   # body is raw HTML on purpose

    return (
        f'    <article class="{cls}">\n'
        f'      <figure>\n'
        f'        <a class="photo" href="signed/{quote(f)}" aria-label="View full-size: {html.escape(title)}">\n'
        f'          <img src="{quote(thumb)}"{wh} alt="{html.escape(alt)}" loading="lazy">\n'
        f'        </a>\n'
        f'      </figure>\n'
        f'      <div class="card">\n'
        f'        <h2>{html.escape(title)}</h2>\n'
        f'{date_html}'
        f'{paras}'
        f'      </div>\n'
        f'    </article>'
    )


def main():
    photos = photo_files()

    if os.path.exists(JOURNAL):
        with open(JOURNAL, encoding="utf-8") as fh:
            text = fh.read().replace("\r\n", "\n")
    else:
        text = JOURNAL_HEADER

    entries = parse(text)
    known = {e["file"] for e in entries}
    new = sorted((f for f in photos if f not in known), key=lambda f: photo_date(f)[1])

    if new:
        add = ""
        for f in new:
            add += f"\n== {f}\ntitle: Untitled\ndate: {photo_date(f)[0]}\nalt:\n\n"
        text = text.rstrip("\n") + "\n" + add
        with open(JOURNAL, "w", encoding="utf-8") as fh:
            fh.write(text)
        entries = parse(text)

    present = set(photos)
    cards = []
    for e in entries:
        if e["file"] not in present:
            print(f"  skipping {e['file']} (not in this folder)")
            continue
        cards.append(card(e))

    with open(PAGE, encoding="utf-8") as fh:
        page = fh.read()
    if START not in page or END not in page:
        sys.exit(f"Couldn't find the {START} / {END} markers in {PAGE}.")

    head, rest = page.split(START, 1)
    _, tail = rest.split(END, 1)
    page = head + START + "\n\n" + "\n\n".join(cards) + "\n\n    " + END + tail

    with open(PAGE + ".tmp", "w", encoding="utf-8") as fh:
        fh.write(page)
    os.replace(PAGE + ".tmp", PAGE)

    print(f"journal: {len(cards)} entries on the page")
    for f in new:
        print(f"  NEW: {f} added to journal.txt. Open it and fill in the title and text.")


main()
