#!/usr/bin/env bash
set -euo pipefail

sleep 5
weather=$(curl -fsS --max-time 10 'https://wttr.in/?format=%l:\n+%c+%t%20|+%f' | cut -d ":" -f 1-2) || exit 0
if [[ -n "$weather" ]]; then
	notify-send -a Weather -i weather "Today's Weather" "$weather"
fi
