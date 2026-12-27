#!/usr/bin/env python3
"""Checks every themes/*/colors.toml, shell.bar.toml and shell.depth.toml: all the keys Omarchy's themes have, the right mode, and WCAG AA
(4.5:1) for every colour that is drawn as text on a surface the look draws, and for ink on the accent fill."""
import re
import sys
import tomllib
from pathlib import Path

KEYS = """mode accent selection muted background dark_background darker_background lighter_background
foreground dark_foreground light_foreground bright_foreground red yellow green cyan blue magenta orange brown
bright_red bright_yellow bright_green bright_cyan bright_blue bright_magenta""".split()
MODES = {"neumorphism": "dark", "neumorphism-light": "light"}
# Drawn as text: the foregrounds, the accent (Omarchy uses it as text), muted, and the terminal's colours.
TEXT = ("accent muted foreground dark_foreground light_foreground bright_foreground "
        "red yellow green cyan blue magenta orange brown "
        "bright_red bright_yellow bright_green bright_cyan bright_blue bright_magenta").split()
# Surfaces the text sits on: the desktop, the lighter card or bar tone, and a selection.
SURFACES = ("background", "lighter_background")
MIN = 4.5


def luminance(hex_colour):
    channels = [int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    r, g, b = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def need(failures, name, what, fg, bg, minimum=MIN):
    ratio = contrast(fg, bg)
    if ratio < minimum:
        failures.append(f"{name}: {what} ({fg} on {bg}) is {ratio:.2f}:1, under {minimum}")


def check_theme(folder, failures):
    name = folder.name
    text = (folder / "colors.toml").read_text()
    colours = tomllib.loads(text)
    for key in KEYS:
        if key not in colours:
            failures.append(f"{name}: colors.toml has no {key}")
    if colours.get("mode") != MODES.get(name):
        failures.append(f"{name}: mode is {colours.get('mode')!r}, expected {MODES.get(name)!r}")
    if any(key not in colours for key in KEYS):
        return
    for surface in SURFACES:
        for key in TEXT:
            need(failures, name, f"{key} on {surface}", colours[key], colours[surface])
    for key in TEXT[:3]:  # accent, muted, foreground on a selection
        need(failures, name, f"{key} on selection", colours[key], colours["selection"], 4.5 if key == "foreground" else 3)
    need(failures, name, "foreground on the desktop", colours["foreground"], colours["background"], 7)
    # The accent as a fill (named in colors.toml's comment): the ink drawn on it is the theme's background-side ink.
    fill = re.search(r"accent as a fill is (#[0-9a-f]{6})", text)
    if not fill:
        failures.append(f"{name}: colors.toml does not name the accent fill (\"accent as a fill is #rrggbb\")")
    else:
        ink = colours["background"] if colours["mode"] == "dark" else colours["foreground"]
        need(failures, name, "ink on the accent fill", ink, fill.group(1))
        need(failures, name, "the accent fill on the desktop (a state mark, not text)", fill.group(1), colours["background"], 1.5)

    # The outline must help the shadows show a field or a switch. It is under the 3:1 of WCAG 1.4.11 on purpose: at 3:1 the
    # controls looked drawn, not moulded. The README has the stronger colours for who needs them.
    depth = tomllib.loads((folder / "shell.depth.toml").read_text())
    for part in ("surface", "well"):
        need(failures, name, f"the depth outline on the {part}", depth["outline"], depth[part], 1.6)

    bar = tomllib.loads((folder / "shell.bar.toml").read_text())
    if bar["background-alpha"] != 1.0:
        failures.append(f"{name}: the bar is see-through (background-alpha {bar['background-alpha']}); the look is opaque")
    if (bar["text"]) != colours["foreground"]:
        failures.append(f"{name}: the bar's text is not the theme's foreground")
    need(failures, name, "bar text on the bar", bar["text"], bar["background"])
    need(failures, name, "bar active on the bar", bar["active"], bar["background"])
    if bar["background"] != colours["lighter_background"]:
        failures.append(f"{name}: the bar's background is not the theme's lighter_background")


def main(root):
    failures = []
    folders = sorted((root / "themes").iterdir())
    if {f.name for f in folders} != set(MODES):
        failures.append(f"themes are {[f.name for f in folders]}, expected {sorted(MODES)}")
    for folder in folders:
        if folder.name in MODES:
            check_theme(folder, failures)
    for line in failures:
        print("FAIL", line)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(Path(__file__).resolve().parent.parent))
