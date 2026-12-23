"""Regression tests for the local Telegram Desktop theme generator."""

import json
import os
import runpy
import subprocess
import sys
from io import BytesIO
from pathlib import Path
from zipfile import ZipFile

import pytest
from PIL import Image

SCRIPT = Path(__file__).resolve().parents[1] / "hypr-lua/scripts/caelestia-telegram-theme.py"


@pytest.fixture
def state_dir(tmp_path: Path) -> Path:
    state = tmp_path / ".local/state/caelestia"
    state.mkdir(parents=True)
    return state


def test_lib_scheme_without_shadow_uses_black() -> None:
    theme = runpy.run_path(str(SCRIPT))
    colours = dict.fromkeys(theme["ROLES"], "ffffff")
    del colours["shadow"]

    palette = theme["render_palette"](colours)

    assert b"windowShadowFg: #000000;" in palette
    assert b"msgInShadow: #00000028;" in palette
    assert "shadow" not in colours


def test_updates_the_same_file_only_when_colours_change(tmp_path: Path, state_dir: Path) -> None:
    scheme = state_dir / "scheme.json"
    palette = state_dir / "telegram.tdesktop-palette"
    roles = runpy.run_path(str(SCRIPT))["ROLES"]
    colours = dict.fromkeys(roles, "ffffff")
    colours.update(
        surface="15161A",
        surfaceContainerHigh="272A32",
        outlineVariant="444956",
        primary="BAC5FF",
        secondary="C3BED9",
        primaryContainer="334074",
        onPrimaryContainer="3B487C",
    )
    scheme.write_text(json.dumps({"colours": colours}), encoding="utf-8")
    environment = {**os.environ, "HOME": str(tmp_path)}

    subprocess.run([sys.executable, SCRIPT], env=environment, check=True)
    with ZipFile(palette) as archive:
        original = archive.read("colors.tdesktop-theme")
        assert b"windowBg: #15161a;" in original
        assert b"boxBg: #15161a;" in original
        assert b"boxSearchBg: #15161a;" in original
        assert b"lightButtonBg: #15161a;" in original
        assert b"windowBgActive: #bac5ff;" in original
        assert b"msgOutBg: #334074;" in original
        assert b"historyTextOutFg: #ffffff;" in original
        assert b"dialogsUnreadBgMuted: #c3bed9;" in original
        assert b"stickerPreviewBg: #15161ab0;" in original
        assert b"historyUnreadBarBg: #272a32;" in original
        assert b"historyUnreadBarBorder: #444956;" in original
        assert b"historyUnreadBarFg: #bac5ff;" in original
        with Image.open(BytesIO(archive.read("background.jpg"))) as background:
            assert background.format == "JPEG"
            assert background.getpixel((0, 0)) == (0x15, 0x16, 0x1A)

    palette.touch()
    original_mtime = palette.stat().st_mtime_ns
    subprocess.run([sys.executable, SCRIPT], env=environment, check=True)
    assert palette.stat().st_mtime_ns == original_mtime

    colours["surface"] = "f7f8ff"
    scheme.write_text(json.dumps({"colours": colours}), encoding="utf-8")
    subprocess.run([sys.executable, SCRIPT], env=environment, check=True)
    with ZipFile(palette) as archive:
        assert b"windowBg: #f7f8ff;" in archive.read("colors.tdesktop-theme")


def test_invalid_scheme_keeps_the_previous_palette(tmp_path: Path, state_dir: Path) -> None:
    (state_dir / "scheme.json").write_text('{"colours": {"surface": "invalid"}}', encoding="utf-8")
    palette = state_dir / "telegram.tdesktop-palette"
    palette.write_text("windowBg: #15161a;\n", encoding="ascii")

    result = subprocess.run(
        [sys.executable, SCRIPT],
        env={**os.environ, "HOME": str(tmp_path)},
        capture_output=True,
        text=True,
        check=False,
    )

    assert result.returncode != 0
    assert "missing or invalid surface color" in result.stderr
    assert palette.read_text(encoding="ascii") == "windowBg: #15161a;\n"


@pytest.mark.parametrize(
    ("surface", "hover", "on_surface", "on_surface_variant"),
    [
        ("141311", "2b2a28", "e6e2de", "cdc6ba"),
        ("f9f9fa", "e7e8e9", "191c1d", "40484b"),
    ],
    ids=["dark", "light"],
)
def test_archive_preview_distinguishes_unread_names(
    surface: str, hover: str, on_surface: str, on_surface_variant: str,
) -> None:
    theme = runpy.run_path(str(SCRIPT))
    colours = dict.fromkeys(theme["ROLES"], "ffffff")
    colours.update(
        surface=surface,
        surfaceContainerHigh=hover,
        onSurface=on_surface,
        onSurfaceVariant=on_surface_variant,
    )
    palette = theme["render_palette"](colours).decode("ascii")
    entries = dict(line.removesuffix(";").split(": #") for line in palette.splitlines()[1:])
    luminance = theme["relative_luminance"]

    for suffix in ("", "Over"):
        background = luminance(entries[f"dialogsBg{suffix}"])
        read = luminance(entries[f"dialogsTextFg{suffix}"])
        unread = luminance(entries[f"dialogsArchiveFg{suffix}"])

        assert entries[f"dialogsArchiveFg{suffix}"] == on_surface
        assert min(background, unread) < read < max(background, unread)
        assert theme["contrast_ratio"](read, background) >= 4.5
        assert theme["contrast_ratio"](unread, read) >= 2.0
