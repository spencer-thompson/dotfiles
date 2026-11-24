#!/usr/bin/env bash
set -euo pipefail

sleep 5
updates=$(checkupdates) || exit 0
count=$(printf '%s\n' "$updates" | grep -c .)
if ((count > 0)); then
	notify-send -a Updates -i updates-notifier "System Updates" "$count"
fi
