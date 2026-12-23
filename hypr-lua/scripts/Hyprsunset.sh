#!/usr/bin/env bash
# Shared entry point for Super+N and the Caelestia night light tile.
exec "$(dirname "$0")/nightlight-schedule" "${1:?expected toggle, status or init}"
