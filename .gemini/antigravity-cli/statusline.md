# Antigravity CLI Status Line

Reference for [statusline.py](statusline.py), a single-line, 16-color ANSI telemetry bar for `agy` (configured via
`statusLine.command` in `~/.gemini/antigravity-cli/settings.json`). Uses standard 16-color terminal codes so it adapts
automatically to Ghostty/Kitty themes.

## Layout

```text
[Mode] [!] G4 Neon ▆ High │ ⣤⣤⣴⣿⡿⠄ 42% 420k/1M │ ⣀▄▆█⠋ 󱐋 87% +3.9k │ $0.64(+0.12) │ plan 2sub       ~/d/.g/antigravity-cli
```

Sections appear left-to-right, separated by `│`, with the working directory right-aligned.

## Sections

### 1. Mode badge & alert

- **Vim mode** (when active):
  - `NORMAL` (`NOR`) — cyan
  - `INSERT` (`INS`) — green
  - `VISUAL` (`VIS`) / `V-LINE` (`V-L`) — magenta
  - Other modes — blue
- **Fallback** (no vim mode): `AGY` (cyan), or `ERR` (red when `agent_state` is `error`).
- **Trailing alert** right after the badge:
  - Yellow `●` — tool confirmation pending
  - Red `!` — agent in `error` state

### 2. Model & reasoning effort

Shows the abbreviated model name in bold white (`Gemini 4 Neon` → `G4 Neon`, `Claude Opus 4.6` → `Opus 4.6`) followed
by a rising block effort meter:

| Glyph | Color | Effort |
| --- | --- | --- |
| `▁` | Gray | `minimal` |
| `▂` | Gray | `low` |
| `▄` | Cyan | `medium` |
| `▆` | Bright magenta | `high` |
| `█` | Bright red | `max` |

### 3. Braille context bar

A high-resolution `(2 × bar_cells) × 4` dot bar (scaling from 8 to 20 cells based on terminal width) showing both
context usage and the token breakdown of the latest turn, left to right:

- **3-row bed:** cached input reads (`cache_read_input_tokens`). Tints with total context fill so high usage reads at
  a glance even at ~99% cache hit:
  - `< 65%`: cyan
  - `65%–84%`: yellow
  - `≥ 85%`: red
- **Bold bright yellow diagonal weave:** cache writes (`cache_creation_input_tokens`).
- **Full 4-row column:** fresh tokens (`input_tokens + output_tokens`), in the matching bright shade:
  - `< 65%`: bright green
  - `65%–84%`: bright yellow
  - `≥ 85%`: bright red
- **Live activity wave & scanner:** while active (`working`, `tool_use`, `reviewing`, `initializing`), the fill edge
  breathes and a scanner dot sweeps across the remaining track (bright cyan, or bright magenta during `tool_use`, with
  cell-color priority over the fresh tip on odd column counts).
- **200k landmark:** on context windows larger than 200k, a 2-dot gray tick marks the 200k column while unfilled; once
  crossed, a razor-thin 1-column top-row notch stays visible in the cached bed without bleeding color across adjacent
  columns.
- **Dim baseline dots:** unused capacity.

Followed by the **fill percentage** (white → bright yellow at `≥ 65%` or `exceeds_200k` → bright red at `≥ 85%`) and
`used/window` token counts in dim gray.

### 4. Usage sparkline, live pulse & cache badge

Hidden on a fresh idle session before the first turn.

- **Sparkline (4 Braille cells):** rolling **8-turn** history of uncached/new tokens per turn
  (`input + cache_write + output`, 2 turns per cell), log-scaled (`log1p(n / 2k)`) to the window peak so normal chat
  turns, heavy tool reads, and cache-bust spikes all stay distinct. Each cell takes the color of its highest-priority
  cache event (`bust` > `write` > `surge` > `hit`).
- **Live pulse:** 4 Hz Braille spinner (`⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏`) while active (magenta for `tool_use`, yellow for `reviewing`,
  cyan otherwise), or dim `·` when idle.
- **Cache badge (`󱐋`, `nf-md-lightning_bolt`):**
  - **Bold bright red `󱐋 !-XX%` (bust):** previous turn had `≥ 5k` cache reads and reads dropped below 65% of previous
    or cache ratio fell by more than 25 percentage points.
  - **Bold bright yellow `󱐋 +Nk` (write):** cache creation `≥ 2k` tokens or `≥ 5%` of turn input.
  - **Bright cyan `󱐋 ↑XX%` (surge):** cache reads `≥ 5k` and jumped from 0, `> 1.5×` previous, or `+25` percentage
    points.
  - **Cyan `󱐋 XX%` (hit):** steady cache hit ratio (`cache_read / total_input`).
- **Turn fresh tokens (`+Nk`):** uncached/new tokens processed in the latest turn (`input + cache_write + output`).

### 5. Session cost

Total USD spend (prefixed with `~` when estimated), colored by threshold:

- `< $0.50` — white
- `$0.50–$2.49` — bright yellow
- `≥ $2.50` — bold bright red

When subagent spend is `≥ $0.01`, appends `(+0.XX)` in dim gray.

### 6. Conditional state cues

Shown only when active:

- **Cycle mode:** `plan` (cyan), `auto` (bright yellow), `edits` (`accept-edits`, green)
- **Running subagents:** `<N>sub` (bright cyan)
- **Background tasks:** `<N>bg` (yellow)

### 7. Working directory (right-aligned)

Replaces `$HOME` with `~`, dims parent path segments, and bolds the basename in blue. Abbreviates parent directories
fish-style (1 char, or 2 chars for dotfiles like `.config` → `.c`) when space is tight, then truncates with a leading
`…` if needed.

## Responsive tiers & state

- **No-wrap tiers:** as terminal width shrinks, the renderer steps through 6 tiers—dropping `used/window` and `+Nk`
  first, then shortening the mode badge and subagent cost, then hiding the sparkline/cues, then the working directory,
  and finally cost.
- **History persistence:** rolling 8-turn telemetry is stored atomically per conversation in
  `/tmp/agy-statusline-<uid>/<conversation_id>.json`. A token-count fingerprint prevents duplicate samples across
  repeated redraws within the same turn.
