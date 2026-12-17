#!/usr/bin/env bash

set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

ensure_real_dir() {
	local rel="$1"
	local target="$HOME/$rel"
	local source="$PWD/$rel"

	if [[ -L "$target" ]]; then
		local link_target
		link_target="$(readlink -f -- "$target")"
		if [[ "$link_target" != "$source" ]]; then
			printf 'Refusing to replace %s; it points to %s, not %s\n' \
				"$target" "$link_target" "$source" >&2
			exit 1
		fi
		unlink -- "$target"
	fi

	mkdir -p -- "$target"
}

ensure_real_dir ".agents"
ensure_real_dir ".gemini"
ensure_real_dir ".gemini/antigravity-cli"
ensure_real_dir ".local/bin"

exec stow --restow --target="$HOME" .
