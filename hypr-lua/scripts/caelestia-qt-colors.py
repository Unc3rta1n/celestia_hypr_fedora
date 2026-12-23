#!/usr/bin/env python3
"""Generate qt5ct/qt6ct and Kvantum colours from the current Caelestia scheme."""

import argparse
import configparser
import json
import logging
import re
from pathlib import Path

HOME = Path.home()
SCHEME = HOME / ".local/state/caelestia/scheme.json"
CONFIG = HOME / ".config"
THEMES = {
    "dark": ("catppuccin-mocha-blue", (
        "1e1e2e", "181825", "313244", "45475a", "89b4fa", "cdd6f4",
        "585b70", "f38ba8", "cba6f7", "f5e0dc",
    )),
    "light": ("catppuccin-latte-blue", (
        "eff1f5", "e6e9ef", "ccd0da", "bcc0cc", "1e66f5", "4c4f69",
        "acb0be", "d20f39", "8839ef", "dc8a78",
    )),
}
ROLES = (
    "onSurface", "surfaceContainerHigh", "surfaceBright", "surfaceContainerHighest",
    "surfaceContainerLowest", "outline", "onSurface", "onSurface", "onSurface",
    "surfaceContainerLowest", "surface", "shadow", "primary", "onPrimary",
    "primary", "tertiary", "surfaceContainer", "surfaceContainerHigh", "onSurface",
    "onSurfaceVariant", "primary",
)


def write(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(content)
    tmp.replace(path)


def palette(colours: dict[str, str]) -> str:
    # caelestia-lib omits the constant black shadow present in older palettes.
    colours = {"shadow": "000000", **colours}
    active = ["#ff" + colours[name] for name in ROLES]
    disabled = active.copy()
    for index in (0, 6, 7, 8, 18, 19):
        disabled[index] = "#ff" + colours["outline"]
    values = ", ".join(active)
    return ("[ColorScheme]\n" + f"active_colors={values}\ninactive_colors={values}\n"
            + f"disabled_colors={', '.join(disabled)}\n")


def update_ini(path: Path, section: str, values: dict[str, str]) -> None:
    config = configparser.RawConfigParser(interpolation=None)
    config.optionxform = str
    config.read(path)
    if not config.has_section(section):
        config.add_section(section)
    for key, value in values.items():
        config.set(section, key, value)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    with tmp.open("w") as stream:
        config.write(stream, space_around_delimiters=False)
    tmp.replace(path)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--activate", action="store_true", help="select the generated Qt and Kvantum themes")
    args = parser.parse_args()
    pending = SCHEME.with_name("activate-qt.pending")
    if args.activate:
        pending.parent.mkdir(parents=True, exist_ok=True)
        pending.touch()
    if not SCHEME.is_file():
        logging.warning("Waiting for Caelestia to generate its first scheme")
        return
    activate = pending.exists()
    scheme = json.loads(SCHEME.read_text())
    colours = scheme["colours"]
    source_name, source_colours = THEMES[scheme["mode"]]
    keys = ("surface", "surfaceContainerLowest", "surfaceContainerHigh", "surfaceContainerHighest",
            "primary", "onSurface", "outline", "error", "tertiary", "secondary")
    replacements = dict(zip(source_colours, (colours[key] for key in keys), strict=True))
    source = CONFIG / "Kvantum" / source_name
    destination = CONFIG / "Kvantum/Caelestia"
    extensions = ("svg", "kvconfig")
    has_template = all((source / f"{source_name}.{ext}").is_file() for ext in extensions)
    if not has_template:
        logging.warning("Kvantum template missing in %s, generating Qt palettes only", source)
    for extension in extensions if has_template else ():
        data = (source / f"{source_name}.{extension}").read_text()
        data = re.sub(r"#[0-9a-fA-F]{6}\b", lambda m: "#" + replacements.get(m.group()[1:].lower(), m.group()[1:]), data)
        if extension == "kvconfig":
            data = re.sub(r"(?m)^highlight\.text\.color=.*$", f"highlight.text.color=#{colours['onPrimary']}", data)
        write(destination / f"Caelestia.{extension}", data)
    for toolkit in ("qt5ct", "qt6ct"):
        path = CONFIG / toolkit / "colors/Caelestia.conf"
        write(path, palette(colours))
        if activate:
            update_ini(CONFIG / toolkit / f"{toolkit}.conf", "Appearance", {
                "color_scheme_path": str(path), "custom_palette": "true",
                **({"style": "kvantum"} if has_template else {}),
            })
    if activate and has_template:
        update_ini(CONFIG / "Kvantum/kvantum.kvconfig", "General", {"theme": "Caelestia"})
    if activate:
        pending.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
