#!/usr/bin/env bash
# Same standalone overview as Super+A. Never launch another shell from a gesture.
exec qs ipc -c overview call overview toggle
