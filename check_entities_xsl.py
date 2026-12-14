#!/usr/bin/env python3
"""Sync entity-related assets from schnitzler-chronik-static.

Pulls the XSL partials as well as the companion CSS/JS files described in the
upstream README ``xslt/export/README-entities-layout.md`` and writes each file
to its project-specific destination. Existing files are only touched when the
upstream content changed."""

import hashlib
import sys
from pathlib import Path
from urllib.request import urlopen
from xml.etree import ElementTree as ET

REMOTE_BASE = (
    "https://raw.githubusercontent.com/arthur-schnitzler/"
    "schnitzler-chronik-static/refs/heads/main/xslt/export/"
)
REPO_ROOT = Path(__file__).parent

# (remote filename, local destination directory)
ASSETS = (
    ("entities.xsl", REPO_ROOT / "xslt" / "partials"),
    ("entities-setup.xsl", REPO_ROOT / "xslt" / "partials"),
    ("relations.json", REPO_ROOT / "xslt" / "partials"),
    ("entities.css", REPO_ROOT / "html" / "css"),
    ("entity-tabs.js", REPO_ROOT / "html" / "js"),
)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def is_well_formed_xml(data: bytes) -> tuple[bool, str]:
    try:
        ET.fromstring(data)
    except ET.ParseError as exc:
        return False, str(exc)
    return True, ""


def sync(filename: str, dest_dir: Path) -> int:
    remote_url = REMOTE_BASE + filename
    local_path = dest_dir / filename

    with urlopen(remote_url) as response:
        remote_bytes = response.read()

    if filename.endswith((".xsl", ".xml")):
        ok, err = is_well_formed_xml(remote_bytes)
        if not ok:
            print(
                f"WARNUNG: Upstream {remote_url} ist kein wohlgeformtes XML "
                f"({err}) – {local_path} bleibt unverändert, Build läuft mit "
                f"lokalem Stand weiter.",
                file=sys.stderr,
            )
            return 0

    if local_path.exists():
        local_bytes = local_path.read_bytes()
        if sha256(local_bytes) == sha256(remote_bytes):
            print(f"{local_path} ist aktuell.")
            return 0
        print(f"{local_path} weicht vom Upstream ab – wird aktualisiert.")
    else:
        print(f"{local_path} fehlt – wird angelegt.")
        local_path.parent.mkdir(parents=True, exist_ok=True)

    local_path.write_bytes(remote_bytes)
    print(f"{local_path} wurde vom Upstream aktualisiert.")
    return 0


URI_LISTE = REPO_ROOT / "xslt" / "list-of-relevant-uris.xml"
URI_ERGAENZUNGEN = REPO_ROOT / "xslt" / "list-of-relevant-uris-ergaenzungen.xml"
URI_KOPF = """
Erzeugt von check_entities_xsl.py, nicht von Hand bearbeiten.
Quelle: schnitzler-chronik-static/xslt/export/list-of-relevant-uris.xml,
ergänzt um xslt/list-of-relevant-uris-ergaenzungen.xml (dort stehen die Regeln).
* If URIs are links to pdfs etc. an URL can be added.
* The Attribute @ana="multiple" denotes if several Uris for the same item shall be displayed
"""


def relative_luminanz(farbe: str) -> float | None:
    """WCAG-Luminanz einer Farbe #rgb oder #rrggbb; None, wenn ungültig."""
    hexwert = farbe.strip().lstrip("#")
    if len(hexwert) == 3:
        hexwert = "".join(c * 2 for c in hexwert)
    if len(hexwert) != 6:
        return None
    try:
        kanaele = [int(hexwert[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    except ValueError:
        return None
    r, g, b = (c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in kanaele)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def setze_kind(item: ET.Element, neu: ET.Element) -> None:
    alt = item.find(neu.tag)
    if alt is None:
        item.append(neu)
    else:
        alt.text = neu.text
        alt.attrib = dict(neu.attrib)


def sync_uri_liste() -> int:
    """list-of-relevant-uris.xml von upstream holen und mit den Projektergänzungen zusammenführen."""
    remote_url = REMOTE_BASE + "list-of-relevant-uris.xml"
    with urlopen(remote_url) as response:
        remote_bytes = response.read()
    ok, err = is_well_formed_xml(remote_bytes)
    if not ok:
        print(
            f"WARNUNG: Upstream {remote_url} ist kein wohlgeformtes XML ({err}) – "
            f"{URI_LISTE} bleibt unverändert, Build läuft mit lokalem Stand weiter.",
            file=sys.stderr,
        )
        return 0

    liste = ET.fromstring(remote_bytes)
    items = {}
    for item in list(liste.iter("item")):
        abbr = (item.findtext("abbr") or "").strip()
        if abbr in items:
            print(f"Upstream: {abbr} doppelt, zweiter Eintrag entfällt.")
            liste.remove(item)
        else:
            items[abbr] = item

    for ergaenzung in ET.parse(URI_ERGAENZUNGEN).getroot().iter("item"):
        abbr = (ergaenzung.findtext("abbr") or "").strip()
        item = items.get(abbr)
        if item is None:
            item = ET.SubElement(liste, "item")
            items[abbr] = item
        elif ergaenzung.find("caption") is not None:
            print(f"Hinweis: {abbr} steht inzwischen upstream, die Ergänzung kann weg.")
        item.attrib.update(ergaenzung.attrib)
        for kind in ergaenzung:
            setze_kind(item, kind)

    for abbr, item in items.items():
        item.attrib.setdefault("group", "projekt")
        farbe = item.findtext("color")
        if farbe is None or item.find("textcolor") is not None:
            continue
        luminanz = relative_luminanz(farbe)
        if luminanz is None:
            print(f"WARNUNG: {abbr} hat eine ungültige Farbe {farbe!r}.", file=sys.stderr)
        elif 1.05 / (luminanz + 0.05) < 4.5:
            ET.SubElement(item, "textcolor").text = "#000000"

    liste.insert(0, ET.Comment(URI_KOPF))
    ET.indent(liste, space="    ")
    neu = (
        b'<?xml version="1.0" encoding="UTF-8"?>\n'
        + ET.tostring(liste, encoding="unicode").encode("utf-8")
        + b"\n"
    )
    if URI_LISTE.exists() and URI_LISTE.read_bytes() == neu:
        print(f"{URI_LISTE} ist aktuell.")
    else:
        URI_LISTE.write_bytes(neu)
        print(f"{URI_LISTE} wurde aus Upstream und Ergänzungen neu geschrieben.")
    return 0


def main() -> int:
    exit_code = 0
    for filename, dest_dir in ASSETS:
        exit_code |= sync(filename, dest_dir)
    exit_code |= sync_uri_liste()
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
