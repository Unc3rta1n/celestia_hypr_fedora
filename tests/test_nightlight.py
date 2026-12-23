"""Chelyabinsk schedule regression cases, without a running compositor."""

import runpy
from datetime import UTC, datetime, timedelta
from pathlib import Path

schedule = runpy.run_path(str(Path(__file__).parents[1] / "hypr-lua/scripts/nightlight-schedule"))
noon = datetime(2026, 12, 22, 7, tzinfo=UTC)
rise, sunset = schedule["sun_times"](noon, 55.1644, 61.4368)
target = schedule["target"]


def test_solar_day_is_today() -> None:
    assert rise.date() == sunset.date() == noon.date()
    assert abs(rise - noon.replace(hour=4, minute=19)) < timedelta(minutes=5)
    assert abs(sunset - noon.replace(hour=11, minute=26)) < timedelta(minutes=5)
    assert target(noon, rise, sunset) is None
    assert target(noon.replace(hour=18), rise, sunset) == 4500


def test_twilight() -> None:
    assert target(rise, rise, sunset) == 4500
    assert target(rise + timedelta(minutes=15), rise, sunset) == 5500
    assert target(rise + timedelta(minutes=30), rise, sunset) is None
    assert target(sunset - timedelta(minutes=30), rise, sunset) is None
    assert target(sunset - timedelta(minutes=15), rise, sunset) == 5500
    assert target(sunset, rise, sunset) == 4500


def test_override_expires_even_after_sleep() -> None:
    next_event = schedule["next_event"]
    assert next_event(noon, 55.1644, 61.4368) == sunset
    tomorrow = next_event(sunset, 55.1644, 61.4368)
    assert tomorrow.date() == noon.date() + timedelta(days=1)
    assert tomorrow.hour == 4


def test_manual_off_survives_restart_until_enabled(tmp_path: Path) -> None:
    disabled = tmp_path / "hypr/nightlight-disabled"
    toggle = schedule["manual_toggle"]
    desired = schedule["desired"]
    coords = (55.1644, 61.4368)
    toggle(4500, sunset, *coords, disabled)
    for when in (rise + timedelta(days=1, minutes=5), sunset + timedelta(days=1, hours=2)):
        assert desired(when, *coords, None, disabled) is None

    day = noon + timedelta(days=2)
    until = toggle(None, day, *coords, disabled)
    assert desired(day, *coords, until, disabled) == 4500
    assert desired(day + timedelta(days=1), *coords, until, disabled) is None
    assert desired(day + timedelta(days=1, hours=10), *coords, None, disabled) == 4500
