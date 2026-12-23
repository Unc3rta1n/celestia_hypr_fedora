#!/usr/bin/env python3
"""Render a Telegram Desktop theme from the applied Caelestia palette."""

import json
import re
import sys
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZipInfo

from PIL import Image

STATE = Path.home() / ".local/state/caelestia"
SCHEME = STATE / "scheme.json"
PALETTE = STATE / "telegram.tdesktop-palette"

# Material 3 role -> Telegram Desktop color keys.
ROLES = {
    # Telegram's default input fields use windowBg inside dialogs.
    "surface": "windowBg dialogsBg titleBg titleBgActive sideBarBg boxBg boxSearchBg lightButtonBg",
    "surfaceContainerLow": (
        "topBarBg historyComposeAreaBg historyComposeButtonBg historyPinnedBg historyReplyBg mainMenuBg mediaPlayerBg"
    ),
    "surfaceContainer": "menuBg emojiPanBg emojiPanCategories emojiPanHeaderBg msgInBg notificationBg",
    "surfaceContainerHigh": (
        "windowBgOver menuBgOver dialogsBgOver filterInputInactiveBg searchedBarBg tooltipBg lightButtonBgOver "
        "historyUnreadBarBg windowShadowFgFallback titleButtonBgOver"
    ),
    "surfaceContainerHighest": (
        "windowBgRipple menuBgRipple dialogsRippleBg filterInputActiveBg historyComposeButtonBgOver "
        "historyComposeButtonBgRipple msgInBgSelected msgServiceBgSelected sideBarBgRipple lightButtonBgRipple "
        "titleButtonBgActiveOver"
    ),
    "onSurface": (
        "windowFg windowFgOver windowBoldFg windowBoldFgOver titleFgActive boxTextFg boxTitleFg "
        "dialogsNameFg dialogsNameFgOver dialogsArchiveFg dialogsArchiveFgOver "
        "historyTextInFg historyTextInFgSelected historyComposeAreaFg tooltipFg toastFg"
    ),
    "onSurfaceVariant": (
        "windowSubTextFg windowSubTextFgOver menuIconFg menuIconFgOver menuSubmenuArrowFg titleFg "
        "dialogsDateFg dialogsDateFgOver dialogsMenuIconFg dialogsMenuIconFgOver "
        "historyComposeIconFg historyComposeIconFgOver historyComposeAreaFgService searchedBarFg emojiPanHeaderFg "
        "msgInDateFg msgInDateFgSelected mediaInFg mediaInFgSelected sideBarTextFg sideBarIconFg "
        "dialogsSendingIconFg historySendingInIconFg titleButtonFg "
        "titleButtonFgOver emojiIconFg boxTitleAdditionalFg profileStatusFgOver smallCloseIconFg smallCloseIconFgOver "
        "scrollBarBgOver historyScrollBarBgOver mediaPlayerDisabledFg"
    ),
    "outline": (
        "placeholderFg placeholderFgActive checkboxFg scrollBarBg historyScrollBarBg menuFgDisabled "
        "msgWaveformInInactive msgWaveformInInactiveSelected"
    ),
    "outlineVariant": "menuSeparatorFg inputBorderFg sliderBgInactive historyUnreadBarBorder tooltipBorderFg",
    "primary": (
        "windowBgActive windowActiveTextFg activeButtonBg activeButtonBgOver activeButtonBgRipple activeLineFg "
        "lightButtonFg lightButtonFgOver filterInputBorderFg dialogsVerifiedIconBg dialogsUnreadBg dialogsSentIconFg "
        "dialogsTextFgService dialogsTextFgServiceOver historySendIconFg historySendIconFgOver historyLinkInFg "
        "historyLinkInFgSelected msgInServiceFg msgInServiceFgSelected msgInReplyBarColor msgInReplyBarSelColor "
        "mediaPlayerActiveFg sideBarBadgeBg historyUnreadBarFg dialogsSentIconFgOver dialogsMentionIconFg "
        "emojiSubIconFgActive mainMenuCloudBg searchedTextCurrentMatchBg msgInMonoFg msgInMonoFgSelected "
        "msgFileInBgOver msgFileInBgSelected msgFileOutBg msgFileOutBgSelected msgWaveformInActiveSelected"
    ),
    "onPrimary": (
        "windowFgActive activeButtonFg activeButtonFgOver activeButtonSecondaryFg activeButtonSecondaryFgOver "
        "dialogsVerifiedIconFg dialogsUnreadFg sideBarBadgeFg mainMenuCloudFg searchedTextCurrentMatchFg "
        "historyFileInIconFg historyFileInIconFgSelected historyFileOutIconFg historyFileOutIconFgSelected"
    ),
    "secondary": "dialogsUnreadBgMuted sideBarBadgeBgMuted",
    "primaryContainer": "dialogsBgActive mainMenuCoverBg msgOutBg sideBarBgActive",
    "onPrimaryContainer": (
        "dialogsNameFgActive dialogsChatIconFgActive dialogsDateFgActive dialogsTextFgActive dialogsTextFgServiceActive "
        "dialogsSentIconFgActive dialogsDraftFgActive dialogsSendingIconFgActive dialogsOnlineBadgeFgActive "
        "historyTextOutFg historyLinkOutFg historyOutIconFg historySendingOutIconFg msgOutServiceFg msgOutDateFg "
        "msgOutReplyBarColor mediaOutFg sideBarTextFgActive sideBarIconFgActive msgOutMonoFg msgFileThumbLinkOutFg "
        "msgWaveformOutActive"
    ),
    "secondaryContainer": "msgServiceBg msgOutBgSelected searchedTextMatchBg dialogsRippleBgActive",
    "onSecondaryContainer": (
        "msgServiceFg historyTextOutFgSelected historyLinkOutFgSelected historyOutIconFgSelected "
        "msgOutServiceFgSelected msgOutDateFgSelected msgOutReplyBarSelColor mediaOutFgSelected "
        "msgOutMonoFgSelected msgFileThumbLinkOutFgSelected msgWaveformOutActiveSelected searchedTextMatchFg"
    ),
    "error": "attentionButtonFg activeLineFgError boxTextFgError dialogsDraftFg dialogsScamFg",
    "errorContainer": "attentionButtonBgOver attentionButtonBgRipple titleButtonCloseBgOver",
    "onErrorContainer": "attentionButtonFgOver titleButtonCloseFgOver",
    "success": "boxTextFgGood callArrowFg",
    "shadow": "windowShadowFg",
}

TRANSLUCENT_ROLES = (
    ("surface", "b0", "stickerPreviewBg"),
    ("surfaceContainer", "e5", "toastBg"),
    ("primary", "4c", "msgSelectOverlay"),
    ("primary", "7f", "msgStickerOverlay"),
    ("onPrimaryContainer", "80", "msgWaveformOutInactive"),
    ("onSecondaryContainer", "80", "msgWaveformOutInactiveSelected"),
    ("shadow", "28", "msgInShadow msgInShadowSelected msgOutShadow msgOutShadowSelected"),
)

TEXT_BACKGROUNDS = {
    "activeButtonFg": ("activeButtonBg",),
    "activeButtonFgOver": ("activeButtonBgOver",),
    "attentionButtonFgOver": ("attentionButtonBgOver",),
    "boxTextFg": ("boxBg",),
    "dialogsNameFg": ("dialogsBg",),
    "dialogsArchiveFg": ("dialogsBg",),
    "dialogsArchiveFgOver": ("dialogsBgOver",),
    "dialogsNameFgActive": ("dialogsBgActive",),
    "dialogsTextFgActive": ("dialogsBgActive",),
    "dialogsTextFgServiceActive": ("dialogsBgActive",),
    "dialogsUnreadFg": ("dialogsUnreadBg", "dialogsUnreadBgMuted"),
    "sideBarBadgeFg": ("sideBarBadgeBg", "sideBarBadgeBgMuted"),
    "sideBarTextFgActive": ("sideBarBgActive",),
    "historyTextInFg": ("msgInBg",),
    "historyTextInFgSelected": ("msgInBgSelected",),
    "historyTextOutFg": ("msgOutBg",),
    "historyTextOutFgSelected": ("msgOutBgSelected",),
    "historyLinkInFg": ("msgInBg",),
    "historyLinkInFgSelected": ("msgInBgSelected",),
    "historyLinkOutFg": ("msgOutBg",),
    "historyLinkOutFgSelected": ("msgOutBgSelected",),
    "msgInMonoFg": ("msgInBg",),
    "msgInMonoFgSelected": ("msgInBgSelected",),
    "msgOutMonoFg": ("msgOutBg",),
    "msgOutMonoFgSelected": ("msgOutBgSelected",),
    "historyUnreadBarFg": ("historyUnreadBarBg",),
    "searchedTextMatchFg": ("searchedTextMatchBg",),
    "searchedTextCurrentMatchFg": ("searchedTextCurrentMatchBg",),
}


def relative_luminance(colour: str) -> float:
    red, green, blue = (channel / 255 for channel in bytes.fromhex(colour))
    linear = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (red, green, blue))
    return sum(weight * c for weight, c in zip((0.2126, 0.7152, 0.0722), linear, strict=True))


def contrast_ratio(first: float, second: float) -> float:
    return (max(first, second) + 0.05) / (min(first, second) + 0.05)


def readable_text(colour: str, backgrounds: tuple[str, ...]) -> str:
    luminances = tuple(relative_luminance(background) for background in backgrounds)

    def minimum_contrast(candidate: str) -> float:
        foreground = relative_luminance(candidate)
        return min(contrast_ratio(foreground, bg) for bg in luminances)

    if minimum_contrast(colour) >= 4.5:
        return colour
    return max((colour, "000000", "ffffff"), key=minimum_contrast)


def muted_preview_text(foreground: str, background: str) -> str:
    background_luminance = relative_luminance(background)
    channels = tuple(zip(bytes.fromhex(background), bytes.fromhex(foreground), strict=True))
    # Find the closest blend to the background with 5:1 contrast.
    low, high = 0, 255
    muted = foreground
    while high - low > 1:
        weight = (low + high) // 2
        candidate = bytes(round(bg + (fg - bg) * weight / 255) for bg, fg in channels).hex()
        if contrast_ratio(relative_luminance(candidate), background_luminance) >= 5:
            high, muted = weight, candidate
        else:
            low = weight
    return muted


def render_palette(colours: dict[str, str]) -> bytes:
    # caelestia-lib omits the constant black shadow present in older palettes.
    colours = {"shadow": "000000", **colours}
    palette = {}
    for role, keys in ROLES.items():
        colour = colours.get(role)
        if not isinstance(colour, str) or not re.fullmatch(r"[0-9a-fA-F]{6}", colour):
            msg = f"missing or invalid {role} color"
            raise ValueError(msg)
        palette.update(dict.fromkeys(keys.split(), colour.lower()))

    for role, opacity, keys in TRANSLUCENT_ROLES:
        palette.update(dict.fromkeys(keys.split(), colours[role].lower() + opacity))

    for key, backgrounds in TEXT_BACKGROUNDS.items():
        palette[key] = readable_text(palette[key], tuple(palette[bg] for bg in backgrounds))

    # Media viewer menus use Telegram's fixed dark group-call menu backgrounds.
    palette["mediaviewMenuFg"] = readable_text(colours["onSurface"], ("292d33", "343940"))

    # Telegram draws read archive names with the shared chat preview colour.
    for suffix in ("", "Over"):
        palette[f"dialogsTextFg{suffix}"] = muted_preview_text(
            palette[f"dialogsArchiveFg{suffix}"], palette[f"dialogsBg{suffix}"],
        )

    lines = ["// Generated from the applied Caelestia palette."]
    lines.extend(f"{key}: #{colour};" for key, colour in palette.items())
    return ("\n".join(lines) + "\n").encode("ascii")


def solid_background(colour: str) -> bytes:
    result = BytesIO()
    with Image.new("RGB", (128, 128), f"#{colour}") as image:
        image.save(result, "JPEG", quality=95, keep_rgb=True)
    return result.getvalue()


def render_theme(colours: dict[str, str]) -> bytes:
    palette = render_palette(colours)
    result = BytesIO()
    # Telegram detects the archive by its contents. The .tdesktop-palette suffix is for loadcolors.
    with ZipFile(result, "w") as archive:
        archive.writestr(ZipInfo("colors.tdesktop-theme"), palette)
        archive.writestr(ZipInfo("background.jpg"), solid_background(colours["surface"]))
    return result.getvalue()


def write_theme(content: bytes, destination: Path) -> None:
    if destination.is_file() and destination.read_bytes() == content:
        return

    with TemporaryDirectory(dir=destination.parent, prefix=".telegram-palette-") as directory:
        staged = Path(directory) / destination.name
        staged.write_bytes(content)
        staged.replace(destination)


def main() -> None:
    try:
        scheme = json.loads(SCHEME.read_text(encoding="utf-8"))
        if not isinstance(scheme, dict) or not isinstance(scheme.get("colours"), dict):
            msg = "expected a colours object"
            raise ValueError(msg)
        write_theme(render_theme(scheme["colours"]), PALETTE)
    except (OSError, ValueError) as error:
        sys.exit(f"Cannot update Telegram theme from {SCHEME}: {error}")


if __name__ == "__main__":
    main()
