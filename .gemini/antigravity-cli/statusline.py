#!/usr/bin/env python3
"""Lualine-inspired Braille telemetry status line for Antigravity CLI (agy).

Reads session JSON from stdin and emits a single ANSI-styled line tailored for
standard 16-color terminal palettes (adapting cleanly to Ghostty/Kitty themes).
"""

from __future__ import annotations

import hashlib
import json
import math
import os
import re
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

# Standard 16-color ANSI codes (automatically inherit terminal theme)
RESET = "\033[0m"
BOLD = "\033[1m"
DIM = "\033[2m"

FG_BLACK = "\033[30m"
FG_RED = "\033[31m"
FG_GREEN = "\033[32m"
FG_YELLOW = "\033[33m"
FG_BLUE = "\033[34m"
FG_MAGENTA = "\033[35m"
FG_CYAN = "\033[36m"
FG_WHITE = "\033[37m"

FG_GRAY = "\033[90m"
FG_BRED = "\033[91m"
FG_BGREEN = "\033[92m"
FG_BYELLOW = "\033[93m"
FG_BBLUE = "\033[94m"
FG_BMAGENTA = "\033[95m"
FG_BCYAN = "\033[96m"
FG_BWHITE = "\033[97m"

BG_RED = "\033[41m"
BG_GREEN = "\033[42m"
BG_YELLOW = "\033[43m"
BG_BLUE = "\033[44m"
BG_MAGENTA = "\033[45m"
BG_CYAN = "\033[46m"

DIM_GRAY = f"{DIM}{FG_GRAY}"

ANSI_RE = re.compile(r"\033\[[0-9;]*m")

# Braille 2x4 dot matrix bitmasks: DOTS[row][col], row 0=top .. 3=bottom
DOTS: tuple[tuple[int, int], ...] = (
    (0x01, 0x08),
    (0x02, 0x10),
    (0x04, 0x20),
    (0x40, 0x80),
)

SPINNER_FRAMES = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
ACTIVE_STATES = {"working", "tool_use", "reviewing", "initializing"}
EFFORT_SUFFIX_RE = re.compile(r"\s*\((?:minimal|low|medium|high|max)\)\s*$", re.IGNORECASE)

SPARK_CELLS = 4  # 8 rolling turns (2 turns per Braille cell)
CACHE_ICON = "󱐋"  # nf-md-lightning_bolt (U+F140B); alt: "󰃨" nf-md-cached (U+F00E8)


def visible_len(text: str) -> int:
    return len(ANSI_RE.sub("", text))


def fmt_tokens(count: float) -> str:
    n = max(0.0, float(count))
    if n >= 1_000_000:
        val = n / 1_000_000
        return f"{val:.0f}M" if val >= 10 or abs(val - round(val)) < 0.05 else f"{val:.1f}M"
    if n >= 1_000:
        val = n / 1_000
        return f"{val:.0f}k" if val >= 100 or abs(val - round(val)) < 0.05 else f"{val:.1f}k"
    return f"{round(n)}"


def fmt_cost(cost: dict[str, Any] | None, show_subagent: bool = True) -> str:
    if not cost or cost.get("total_usd") is None:
        return ""
    total = float(cost.get("total_usd") or 0.0)
    sub = float(cost.get("subagent_usd") or 0.0)
    prefix = "~" if cost.get("estimated") else ""

    if total >= 10.0:
        amount = f"${total:.1f}"
    elif total >= 0.01 or total == 0.0:
        amount = f"${total:.2f}"
    else:
        amount = f"${total:.3f}"

    if total >= 2.50:
        color = f"{BOLD}{FG_BRED}"
    elif total >= 0.50:
        color = FG_BYELLOW
    else:
        color = FG_WHITE

    out = f"{color}{prefix}{amount}{RESET}"
    if show_subagent and sub >= 0.01:
        out += f"{DIM_GRAY}(+{sub:.2f}){RESET}"
    return out


def state_file_path(conversation_id: str) -> Path:
    uid = os.getuid() if hasattr(os, "getuid") else 0
    base = Path(tempfile.gettempdir()) / f"agy-statusline-{uid}"
    key = re.sub(r"[^a-zA-Z0-9_-]", "", conversation_id)[:48]
    if not key:
        key = hashlib.sha1(os.getcwd().encode()).hexdigest()[:12]
    return base / f"{key}.json"


def load_and_update_history(
    conversation_id: str,
    ctx: dict[str, Any],
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Persist rolling 8-turn telemetry and detect dramatic cache shifts."""
    cur = ctx.get("current_usage") or {}
    cur_in = int(cur.get("input_tokens") or 0)
    cur_out = int(cur.get("output_tokens") or 0)
    cur_cr = int(cur.get("cache_read_input_tokens") or 0)
    cur_cw = int(cur.get("cache_creation_input_tokens") or 0)
    cur_total_in = cur_in + cur_cr + cur_cw
    cur_total = cur_total_in + cur_out
    cur_fresh = cur_in + cur_cw + cur_out
    cache_ratio = (cur_cr / cur_total_in) if cur_total_in > 0 else 0.0

    fingerprint = [
        int(ctx.get("total_input_tokens") or 0),
        int(ctx.get("total_output_tokens") or 0),
        cur_in,
        cur_out,
        cur_cr,
        cur_cw,
    ]

    path = state_file_path(conversation_id)
    saved: dict[str, Any] = {}
    try:
        if path.exists():
            saved = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        saved = {}

    turns: list[dict[str, Any]] = list(saved.get("turns") or [])
    last_fp = saved.get("last_fp")
    last_event: dict[str, Any] = dict(saved.get("last_event") or {"kind": "none"})

    if cur_total > 0 and fingerprint != last_fp:
        prev = turns[-1] if turns else None
        event = classify_cache_event(prev, cur_cr, cur_cw, cur_total_in, cache_ratio)
        turns.append(
            {
                "total": cur_total,
                "fresh": cur_fresh,
                "cr": cur_cr,
                "cw": cur_cw,
                "ratio": round(cache_ratio, 4),
                "event": event["kind"],
            }
        )
        turns = turns[-(SPARK_CELLS * 2) :]
        last_event = event
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
            fd, tmp_name = tempfile.mkstemp(dir=path.parent, suffix=".tmp")
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                json.dump({"last_fp": fingerprint, "turns": turns, "last_event": last_event}, fh)
            os.replace(tmp_name, path)
        except OSError:
            pass
    elif cur_total > 0 and last_event.get("kind") == "none":
        last_event = classify_cache_event(None, cur_cr, cur_cw, cur_total_in, cache_ratio)

    return turns, last_event


def classify_cache_event(
    prev: dict[str, Any] | None,
    cur_cr: int,
    cur_cw: int,
    cur_total_in: int,
    cache_ratio: float,
) -> dict[str, Any]:
    """Identify cache bust, creation, surge, or steady hit."""
    if prev:
        prev_cr = int(prev.get("cr") or 0)
        prev_ratio = float(prev.get("ratio") or 0.0)
        if prev_cr >= 5_000 and (cur_cr < prev_cr * 0.65 or cache_ratio < prev_ratio - 0.25):
            drop_pct = round((cur_cr - prev_cr) / prev_cr * 100) if prev_cr else -100
            return {"kind": "bust", "drop_pct": drop_pct, "cw": cur_cw, "ratio": cache_ratio}

    if cur_cw > 0 and (cur_cw >= 2_000 or (cur_total_in > 0 and cur_cw / cur_total_in >= 0.05)):
        return {"kind": "write", "cw": cur_cw, "ratio": cache_ratio}

    if prev:
        prev_cr = int(prev.get("cr") or 0)
        prev_ratio = float(prev.get("ratio") or 0.0)
        if cur_cr >= 5_000 and (prev_cr == 0 or cur_cr > prev_cr * 1.5 or cache_ratio > prev_ratio + 0.25):
            return {"kind": "surge", "ratio": cache_ratio}

    if cur_cr > 0:
        return {"kind": "hit", "ratio": cache_ratio}
    return {"kind": "none", "ratio": 0.0}


def render_vim_badge(data: dict[str, Any], short_label: bool) -> str:
    vim = data.get("vim")
    if isinstance(vim, dict) and vim.get("mode"):
        mode = str(vim["mode"]).upper()
        styles = {
            "NORMAL": (f"{BOLD}{FG_BLACK}{BG_CYAN}", "NOR"),
            "INSERT": (f"{BOLD}{FG_BLACK}{BG_GREEN}", "INS"),
            "VISUAL": (f"{BOLD}{FG_BLACK}{BG_MAGENTA}", "VIS"),
            "VISUAL LINE": (f"{BOLD}{FG_BLACK}{BG_MAGENTA}", "V-L"),
        }
        style, short = styles.get(mode, (f"{BOLD}{FG_BLACK}{BG_BLUE}", mode[:3]))
        label = "V-LINE" if mode == "VISUAL LINE" else mode
        text = short if short_label else label
        return f"{style} {text} {RESET}"

    state = str(data.get("agent_state") or "idle").lower()
    if state == "error":
        return f"{BOLD}{FG_BLACK}{BG_RED} ERR {RESET}"
    return f"{BOLD}{FG_BLACK}{BG_CYAN} AGY {RESET}"


def shorten_model_name(name: str, compact: bool = False) -> str:
    """Abbreviate verbose model family prefixes cleanly (e.g. 'Gemini 4 Neon' -> 'G4 Neon')."""
    parts = name.split()
    if len(parts) >= 2:
        head = parts[0].lower()
        if head == "gemini":
            # "Gemini 4 Neon" -> "G4 Neon", "Gemini 3.1 Pro" -> "G3.1 Pro"
            name = f"G{parts[1]} {' '.join(parts[2:])}".strip()
        elif head in {"claude", "openai"}:
            # "Claude Opus 4.6" -> "Opus 4.6"
            name = " ".join(parts[1:])
        elif compact and head == "anthropic":
            name = " ".join(parts[1:])
    return name


def render_model(model: dict[str, Any] | None, short_name: bool) -> str:
    if not model:
        return f"{DIM_GRAY}—{RESET}"

    raw_name = str(model.get("display_name") or model.get("id") or "")
    raw_effort = str(model.get("effort") or "").strip()
    effort_key = raw_effort.lower()
    if raw_effort:
        name = re.sub(rf"\s*\(\s*{re.escape(raw_effort)}\s*\)\s*$", "", raw_name, flags=re.IGNORECASE).strip()
    else:
        name = EFFORT_SUFFIX_RE.sub("", raw_name).strip()

    name = shorten_model_name(name, compact=short_name)

    effort_meta = {
        "minimal": ("▁", FG_GRAY),
        "low": ("▂", FG_GRAY),
        "medium": ("▄", FG_CYAN),
        "high": ("▆", FG_BMAGENTA),
        "max": ("█", FG_BRED),
    }
    if raw_effort:
        glyph, color = effort_meta.get(effort_key, ("▄", FG_WHITE))
        return f"{BOLD}{FG_WHITE}{name}{RESET} {color}{glyph} {raw_effort}{RESET}"
    return f"{BOLD}{FG_WHITE}{name}{RESET}"


def render_state_cues(data: dict[str, Any]) -> str:
    """Zero-noise conditional cues for cycle mode, running subagents, and tasks."""
    parts: list[str] = []

    cycle = str(data.get("cycle_mode") or "").lower()
    cycle_styles = {
        "plan": (FG_CYAN, "plan"),
        "auto": (FG_BYELLOW, "auto"),
        "accept-edits": (FG_GREEN, "edits"),
    }
    if cycle in cycle_styles:
        color, label = cycle_styles[cycle]
        parts.append(f"{color}{label}{RESET}")

    subagents = data.get("subagents")
    if isinstance(subagents, list):
        running = sum(1 for s in subagents if isinstance(s, dict) and s.get("status") == "running")
        if running > 0:
            parts.append(f"{FG_BCYAN}{running}sub{RESET}")

    tasks = int(data.get("task_count") or 0)
    if tasks > 0:
        parts.append(f"{FG_YELLOW}{tasks}bg{RESET}")

    return " ".join(parts)


def render_braille_context_bar(
    ctx: dict[str, Any],
    exceeds_200k: bool,
    agent_state: str,
    tick: int,
    bar_cells: int,
    show_ratio: bool,
) -> str:
    """Dynamic (2*bar_cells)x4 Braille bar encoding context fill, cache composition, and pulse."""
    window_size = int(ctx.get("context_window_size") or 0)
    used_pct = max(0.0, min(100.0, float(ctx.get("used_percentage") or 0.0)))
    cur = ctx.get("current_usage") or {}
    cur_cr = int(cur.get("cache_read_input_tokens") or 0)
    cur_cw = int(cur.get("cache_creation_input_tokens") or 0)
    cur_fresh = int(cur.get("input_tokens") or 0) + int(cur.get("output_tokens") or 0)

    total_cols = bar_cells * 2
    filled_cols = round(used_pct / 100.0 * total_cols)
    if used_pct > 0 and filled_cols == 0:
        filled_cols = 1
    filled_cols = min(total_cols, filled_cols)

    # Split filled columns into [cache_read | cache_write | fresh]
    turn_sum = cur_cr + cur_cw + cur_fresh
    if filled_cols > 0 and turn_sum > 0:
        cr_cols = round(filled_cols * (cur_cr / turn_sum))
        cw_cols = round(filled_cols * (cur_cw / turn_sum))
        if cur_cw >= 1_000 and cw_cols == 0 and filled_cols >= 2:
            cw_cols = 1
        if cr_cols + cw_cols > filled_cols:
            overflow = (cr_cols + cw_cols) - filled_cols
            cr_cols = max(0, cr_cols - overflow)
        fresh_cols = max(0, filled_cols - cr_cols - cw_cols)
        if fresh_cols == 0 and cur_fresh > 0 and filled_cols >= 3 and cr_cols > 1:
            cr_cols -= 1
            fresh_cols = 1
    else:
        cr_cols = 0
        cw_cols = 0
        fresh_cols = filled_cols

    # Subtle 200k threshold landmark column on windows larger than 200k
    mark_200k = -1
    if window_size > 200_000:
        mark_200k = max(1, min(total_cols - 1, round(200_000 / window_size * total_cols)))

    active = agent_state in ACTIVE_STATES
    if used_pct >= 85:
        fresh_color = FG_BRED
        read_color = FG_RED
    elif used_pct >= 65:
        fresh_color = FG_BYELLOW
        read_color = FG_YELLOW
    else:
        fresh_color = FG_BGREEN
        read_color = FG_CYAN

    # Animated scanner dot traveling across unfilled track when agent is working
    unfilled_count = total_cols - filled_cols
    scanner_col = -1
    if active and unfilled_count > 1:
        scanner_col = filled_cols + (tick % unfilled_count)

    # Zone priority for cell coloring (let tool_use magenta wave win over odd-column fresh tip)
    wave_prio = 6 if agent_state == "tool_use" else 4
    zone_priority = {"write": 7, "wave": wave_prio, "fresh": 5, "read": 2, "mark": 1, "track": 0}
    zone_colors = {
        "write": f"{BOLD}{FG_BYELLOW}",
        "fresh": fresh_color,
        "wave": FG_BCYAN if agent_state != "tool_use" else FG_BMAGENTA,
        "read": read_color,
        "mark": FG_GRAY,
        "track": DIM_GRAY,
    }

    col_rows: list[tuple[list[int], str]] = []
    for col in range(total_cols):
        if col < cr_cols:
            # Calm 3-row solid bed for cached tokens; 1-column top notch marks 200k without color bleed
            if col == mark_200k:
                col_rows.append(([0, 1, 2, 3], "read"))
            else:
                col_rows.append(([1, 2, 3], "read"))
        elif col < cr_cols + cw_cols:
            # Diagonal weave texture for cache creation (alternating rows per col)
            rows = [0, 2] if (col % 2 == 0) else [1, 3]
            col_rows.append((rows, "write"))
        elif col < filled_cols:
            # Full 4-row column for fresh active tokens (tips breathe when active)
            if active and col == filled_cols - 1:
                wave_h = (2, 3, 4, 3)[tick % 4]
                col_rows.append((list(range(4 - wave_h, 4)), "fresh"))
            else:
                col_rows.append(([0, 1, 2, 3], "fresh"))
        elif active and col == filled_cols:
            # Animated breathing frontier column just ahead of fill
            wave_h = (1, 2, 3, 2, 1, 0)[tick % 6]
            rows = list(range(4 - wave_h, 4)) if wave_h else [3]
            col_rows.append((rows, "wave"))
        elif active and col == scanner_col:
            # Traveling oscilloscope spark across remaining capacity
            spark_row = (1, 2, 1, 0)[(tick + col) % 4]
            col_rows.append(([spark_row, 3], "wave"))
        elif col == mark_200k:
            # Subtle 200k landmark tick rising off the baseline track
            col_rows.append(([2, 3], "mark"))
        else:
            # Quiet airy single-dot-per-cell track (left column bottom dot only)
            col_rows.append(([3] if col % 2 == 0 else [], "track"))

    bar_parts: list[str] = []
    prev_color = ""
    for cell in range(bar_cells):
        c0 = cell * 2
        c1 = c0 + 1
        rows0, z0 = col_rows[c0]
        rows1, z1 = col_rows[c1]

        mask = 0
        for r in rows0:
            mask |= DOTS[r][0]
        for r in rows1:
            mask |= DOTS[r][1]

        dominant = z0 if zone_priority[z0] >= zone_priority[z1] else z1
        color = zone_colors[dominant]
        if color != prev_color:
            bar_parts.append(f"{RESET}{color}")
            prev_color = color
        bar_parts.append(chr(0x2800 | mask))
    bar_parts.append(RESET)

    pct_color = FG_BRED if used_pct >= 85 else (FG_BYELLOW if exceeds_200k or used_pct >= 65 else FG_WHITE)
    pct_str = f"{pct_color}{used_pct:.0f}%{RESET}" if used_pct >= 10 else f"{pct_color}{used_pct:.1f}%{RESET}"

    if show_ratio and window_size > 0:
        used_tok = window_size * (used_pct / 100.0)
        ratio_str = f" {DIM_GRAY}{fmt_tokens(used_tok)}/{fmt_tokens(window_size)}{RESET}"
    else:
        ratio_str = ""

    return f"{''.join(bar_parts)} {pct_str}{ratio_str}"


def sample_fresh_tokens(sample: dict[str, Any]) -> int:
    """Uncached/new tokens processed in a turn (backwards-compatible with older cache files)."""
    if sample.get("fresh") is not None:
        return max(0, int(sample["fresh"]))
    return max(0, int(sample.get("total") or 0) - int(sample.get("cr") or 0))


def render_usage_and_cache_pulse(
    turns: list[dict[str, Any]],
    last_event: dict[str, Any],
    ctx: dict[str, Any],
    agent_state: str,
    tick: int,
    show_spark: bool,
    show_delta: bool,
) -> str:
    """4-cell Braille 8-turn fresh-token sparkline + fixed-width live pulse + cache badge."""
    active = agent_state in ACTIVE_STATES
    kind = last_event.get("kind", "none")

    # Hide completely on a fresh idle session before Turn 1
    if not turns and not active and kind == "none":
        return ""

    pulse_color = FG_BMAGENTA if agent_state == "tool_use" else (FG_BYELLOW if agent_state == "reviewing" else FG_BCYAN)
    pulse_glyph = (
        f"{pulse_color}{SPINNER_FRAMES[tick % len(SPINNER_FRAMES)]}{RESET}" if active else f"{DIM_GRAY}·{RESET}"
    )

    # First turn currently in flight (no history yet): show just the live spinner
    if not turns and kind == "none":
        return pulse_glyph

    spark = ""
    if show_spark:
        max_cols = SPARK_CELLS * 2
        padded: list[dict[str, Any] | None] = [None] * max(0, max_cols - len(turns)) + turns[-max_cols:]
        peak = max((sample_fresh_tokens(t) for t in turns), default=1) or 1
        peak_log = math.log1p(peak / 2_000.0) or 1.0

        event_color = {
            "bust": f"{BOLD}{FG_BRED}",
            "write": f"{BOLD}{FG_BYELLOW}",
            "surge": FG_BCYAN,
            "hit": FG_CYAN,
            "none": FG_WHITE,
        }
        event_prio = {"bust": 4, "write": 3, "surge": 2, "hit": 1, "none": 0}

        spark_parts: list[str] = []
        prev_color = ""
        for cell in range(SPARK_CELLS):
            t0 = padded[cell * 2]
            t1 = padded[cell * 2 + 1]

            mask = 0
            best_ev = "none"
            has_data = False
            for col_idx, sample in ((0, t0), (1, t1)):
                if sample is None:
                    # Single faint baseline dot only when the entire cell is empty
                    if t0 is None and t1 is None and col_idx == 0:
                        mask |= DOTS[3][0]
                else:
                    has_data = True
                    val = sample_fresh_tokens(sample)
                    ratio = math.log1p(val / 2_000.0) / peak_log
                    height = max(1, min(4, round(ratio * 4)))
                    for r in range(4 - height, 4):
                        mask |= DOTS[r][col_idx]
                    ev = str(sample.get("event") or "none")
                    if event_prio.get(ev, 0) >= event_prio.get(best_ev, 0):
                        best_ev = ev

            color = event_color[best_ev] if has_data else DIM_GRAY
            if color != prev_color:
                spark_parts.append(f"{RESET}{color}")
                prev_color = color
            spark_parts.append(chr(0x2800 | mask))

        spark_parts.append(RESET)
        spark = "".join(spark_parts) + pulse_glyph
    elif active:
        spark = pulse_glyph

    # Compact cache readout (trailing space after icon lets Ghostty/Kitty render full-size Nerd Font glyph)
    ratio_pct = round(float(last_event.get("ratio") or 0.0) * 100)
    if kind == "bust":
        drop = int(last_event.get("drop_pct") or 0)
        badge = f"{BOLD}{FG_BRED}{CACHE_ICON} !{drop}%{RESET}"
    elif kind == "write":
        cw = int(last_event.get("cw") or 0)
        badge = f"{BOLD}{FG_BYELLOW}{CACHE_ICON} +{fmt_tokens(cw)}{RESET}"
    elif kind == "surge":
        badge = f"{FG_BCYAN}{CACHE_ICON} ↑{ratio_pct}%{RESET}"
    elif kind == "hit":
        badge = f"{FG_CYAN}{CACHE_ICON} {ratio_pct}%{RESET}"
    else:
        badge = ""

    cur = ctx.get("current_usage") or {}
    cur_fresh = (
        int(cur.get("input_tokens") or 0)
        + int(cur.get("cache_creation_input_tokens") or 0)
        + int(cur.get("output_tokens") or 0)
    )
    turn_str = f"{DIM_GRAY}+{fmt_tokens(cur_fresh)}{RESET}" if (cur_fresh > 0 and show_delta) else ""

    pieces = [p for p in (spark, badge, turn_str) if p]
    return " ".join(pieces)


def shorten_cwd(raw_path: str, max_len: int) -> str:
    if not raw_path:
        return ""
    home = str(Path.home())
    display = "~" + raw_path[len(home) :] if raw_path == home or raw_path.startswith(home + "/") else raw_path

    if len(display) <= max_len:
        return display

    # Fish-style: abbreviate parent segments to 1 char (keep ~ and basename)
    parts = display.split("/")
    if len(parts) > 2:
        shortened = [parts[0]]
        for seg in parts[1:-1]:
            if seg.startswith(".") and len(seg) > 1:
                shortened.append(seg[:2])
            elif seg:
                shortened.append(seg[0])
            else:
                shortened.append("")
        shortened.append(parts[-1])
        display = "/".join(shortened)

    if len(display) <= max_len:
        return display
    if max_len <= 2:
        return display[-max_len:]
    return "…" + display[-(max_len - 1) :]


def render_cwd(raw_path: str, max_len: int) -> str:
    path = shorten_cwd(raw_path, max_len)
    if not path:
        return ""
    if "/" in path:
        parent, base = path.rsplit("/", 1)
        return f"{DIM_GRAY}{parent}/{RESET}{BOLD}{FG_BLUE}{base}{RESET}"
    return f"{BOLD}{FG_BLUE}{path}{RESET}"


def base_bar_cells(width: int) -> int:
    if width >= 170:
        return 20
    if width >= 145:
        return 16
    if width >= 115:
        return 12
    if width >= 90:
        return 10
    return 8


def render_statusline(data: dict[str, Any]) -> str:
    width = max(40, int(data.get("terminal_width") or 100) - 2)
    tick = int(time.time() * 4)

    agent_state = str(data.get("agent_state") or "idle").lower()
    ctx = data.get("context_window") or {}
    exceeds_200k = bool(data.get("exceeds_200k_tokens"))
    conv_id = str(data.get("conversation_id") or data.get("session_id") or "")

    turns, last_event = load_and_update_history(conv_id, ctx)
    cues_seg = render_state_cues(data)
    ws = data.get("workspace") or {}
    raw_cwd = str(ws.get("current_dir") or data.get("cwd") or "")

    sep = f" {DIM_GRAY}│{RESET} "
    initial_bar = base_bar_cells(width)

    # Progressive responsive tiers: guaranteed to fit cleanly without line wrapping
    tiers = [
        # (short_vim, short_model, bar_cells, show_ratio, show_spark, show_delta, show_cost, show_sub, show_cues, min_cwd)
        (False, False, initial_bar, True, True, True, True, True, True, 14),
        (False, True, min(initial_bar, 12), False, True, False, True, True, True, 12),
        (True, True, min(initial_bar, 10), False, True, False, True, False, True, 10),
        (True, True, 8, False, False, False, True, False, False, 8),
        (True, True, 6, False, False, False, True, False, False, 0),
        (True, True, 6, False, False, False, False, False, False, 0),
    ]

    best_left = ""
    for (
        short_vim,
        short_model,
        bar_cells,
        show_ratio,
        show_spark,
        show_delta,
        show_cost,
        show_sub,
        show_cues,
        min_cwd,
    ) in tiers:
        vim_seg = render_vim_badge(data, short_label=short_vim)
        if data.get("tool_confirmation_pending"):
            vim_seg += f" {BOLD}{FG_BYELLOW}●{RESET}"
        elif agent_state == "error":
            vim_seg += f" {BOLD}{FG_BRED}!{RESET}"

        model_seg = render_model(data.get("model"), short_name=short_model)
        bar_seg = render_braille_context_bar(
            ctx,
            exceeds_200k,
            agent_state,
            tick,
            bar_cells=bar_cells,
            show_ratio=show_ratio,
        )
        pulse_seg = render_usage_and_cache_pulse(
            turns,
            last_event,
            ctx,
            agent_state,
            tick,
            show_spark=show_spark,
            show_delta=show_delta,
        )
        cost_seg = fmt_cost(data.get("cost"), show_subagent=show_sub) if show_cost else ""

        middle = [s for s in (model_seg, bar_seg, pulse_seg, cost_seg) if s]
        if show_cues and cues_seg:
            middle.append(cues_seg)

        left = vim_seg + " " + sep.join(middle)
        left_w = visible_len(left)
        best_left = left

        if min_cwd > 0 and raw_cwd:
            avail_for_cwd = width - left_w - 2
            if avail_for_cwd >= min_cwd:
                right = render_cwd(raw_cwd, max_len=min(44, avail_for_cwd))
                gap = max(1, width - left_w - visible_len(right))
                return f"{left}{' ' * gap}{right}"
        elif left_w <= width:
            return left

    return best_left


def main() -> None:
    try:
        raw = sys.stdin.read()
        data = json.loads(raw) if raw.strip() else {}
        if not isinstance(data, dict):
            data = {}
    except ValueError:
        data = {}

    sys.stdout.write(render_statusline(data) + "\n")


if __name__ == "__main__":
    main()
