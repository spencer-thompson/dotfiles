# Hyprland Lua Config

This directory is the Lua-based Hyprland config for these dotfiles. Hyprland starts from `hyprland.lua`, and the Lua
files here are the source of truth.

## Load Order

`hyprland.lua` is the entrypoint:

1. Apply one central `hl.config({ ... })` call for tracked compositor options.
2. Register the shared `ydotoold-virtual-device` keyboard settings.
3. Load shared environment, animation, and startup behavior.
4. Register the custom equal-column layout.
5. Load the hostname-specific device profile with `require("device")`.
6. Load shared binds, laptop lid behavior, gestures, and rules:

```lua
require("modules.env")
require("modules.looks")
require("modules.exec")
require("modules.layouts")
local device = require("device")
require("modules.looks").setup(device)
require("modules.binds")
require("modules.lid").setup(device)
require("modules.gestures")
require("modules.rules").setup(device)
```

The intent is that `hyprland.lua` owns tracked config values, while modules register behavior through the dedicated
Hyprland Lua APIs. The generated `~/.config/hypr/noctalia.lua` theme is loaded with `pcall` when present so it can
override the fallback tracked colors without breaking clean checkouts.

## Central Config

Keep tracked compositor options in the single `hl.config({ ... })` call in `hyprland.lua`.

That includes:

- `input`
- `general`
- `dwindle`
- `master`
- `scrolling`
- `misc`
- `cursor`
- `render`
- `binds`
- `decoration`
- `animations`
- fallback color values, including glow color

Avoid adding new tracked `hl.config()` calls in modules unless there is a deliberate reason. The generated
`~/.config/hypr/noctalia.lua` file, device profile overrides, and runtime effects toggles are intentional exceptions.

## Modules

`modules/env.lua`
: Applies environment variables with `hl.env(...)`.

`modules/programs.lua`
: Defines shared app command names used by binds and device startup entries.

`modules/looks.lua`
: Registers animation curves and animation rules with `hl.curve(...)` and
`hl.animation(...)`.

`modules/exec.lua`
: Launches an asynchronous session bootstrap through `hl.on("hyprland.start", ...)`.
  The child process imports the session environment, starts the session target, then
  launches shared startup apps. Shutdown queues the target stop without blocking Hyprland.

`modules/layouts.lua`
: Registers the `equal_columns` tiled layout. It uses up to five columns, keeps
the center column full-height when side columns overflow, and owns the layout
rotation and column-width controls.

`modules/binds.lua`
: Registers shared keybinds through `hl.bind(...)`. Binds have short `desc`
labels so Hyprland can expose readable descriptions.

`modules/lid.lua`
: Owns lid and clamshell behavior on profiles that define `laptop_monitor`.

`modules/monitors.lua`
: Shared monitor selector matching (`desc:` prefix or output name) and enabled-state checks used by lid handling and
  workspace routing.

`modules/workspace_routing.lua`
: Routes profile-managed workspaces to the first connected preferred monitor when monitors appear, disappear, or the
  config reloads, and when those workspaces are created later. Workspaces not listed by the profile keep their workspace
  rules and follow Hyprland's normal monitor migration behavior.

`modules/gestures.lua`
: Registers touch gestures with `hl.gesture(...)`.

`plugins/brightness-scroll/`
: Builds and loads an ABI-matched Hyprland plugin that turns Super + two-finger vertical motion into live 1% Noctalia
  brightness updates on every display. Unmodified two-finger scrolling remains available to applications.

`modules/rules.lua`
: Registers shared layer, window, and workspace rules. It receives the loaded
device profile so monitor-specific rules can use `device.main_monitor` and
`device.secondary_monitor` when they exist.

## Equal-Column Layout

The `equal_columns` Lua layout gives one through five tiled windows equal, full-height columns. Additional windows stack
in the side columns while the third column remains full-height.

- The second tiled window opens to the right of the first. Through five windows, later windows open immediately left of
  a focused window in the left half and immediately right in the right half.
- Overflow uses the shorter column on the focused side and stacks below. A centered focus breaks left.
- `SUPER + Tab` cycles floating windows when a floating window is focused, or rolls tiled occupants right while keeping
  focus in the same physical slot. `CTRL + SUPER + Tab` rolls tiled occupants left, and `SUPER + SHIFT + Tab` switches
  focus to the nearest visible window on the opposite (tiled vs floating) layer. Three-finger swipe left/right also
  rolls occupants in both directions.
- `mfact` adjusts the center column when one exists; with an even number of columns, it adjusts the focused window's
  column smoothly from its current width ratio. `SUPER + Backslash` (`mfact reset`) snaps all columns back to equal
  widths.

## Window Behavior and Desktop Theme

Main work windows use the tiled layout. Generic modal dialogs float and center at their natural dimensions with
background dimming. Named floating utilities use clamped monitor-relative presets (computed from logical monitor
dimensions on `window.open`, so they scale cleanly across laptop, ultrawide, and rotated vertical displays):

| Preset / Window | Width | Height | Clamped Bounds (px) |
| --- | ---: | ---: | --- |
| Keyring prompts, GPG pinentry (`prompt`) | 28% | 32% | `520–720 × 340–480` |
| 1Password Quick Access (`quick_access`) | 38% | 48% | `760–1040 × 520–720` |
| Settings, Seahorse, Firefox utilities (`utility`) | 40% | 70% | `880–1280 × 680–1050` |
| File choosers, `termfilechooser` (`file_chooser`) | 55% | 70% | `1040–1500 × 720–1080` |
| 1Password main vault (`vault`) | 60% | 78% | `1180–1650 × 800–1200` |
| Image viewer `imv` (`viewer`) | 65% | 75% | `1100–1920 × 720–1280` |
| Screenshot editor (`canvas`) | 70% | 80% | `1280–2400 × 800–1500` |
| Spotify scratchpad (`spotify`) | 70% | 70% | `1200–2200 × 760–1400` |
| Browser Picture-in-Picture (`pip`, pinned bottom-right) | 25% | 16:9 | `480–720` wide |

Secret prompts (`1Password`, keyring prompts, GPG pinentry, Seahorse) and Noctalia notifications set `no_screen_share`.
Baseline rules suppress maximize requests globally and prevent invisible XWayland drag surfaces from stealing focus.
Browser PiP windows stay pinned in the bottom-right corner, and Zoom/Slack popouts float on the active workspace without
stealing focus. Named scratchpads and the Operator retain their specialized behavior. Kitty and Ghostty inherit the
shared corner style; XWayland windows inherit the Noctalia border colors. Size and placement rules apply when a window
opens.

Noctalia generates GTK, Qt, Hyprland, and Kitty palettes. The GTK and Qt settings in these dotfiles select those
palettes and Berkeley Mono Variable. Fontconfig also maps generic families and the older `Berkeley Mono` name to
Berkeley Mono Variable, retaining glyph fallbacks. Qt 5 needs `qt5ct`; Qt 6 needs `qt6ct`, which also accepts the
`qt5ct` platform-theme key. Generated palette files remain machine-local.

GNOME interface fonts are stored in dconf. To match these files on another machine:

```sh
gsettings set org.gnome.desktop.interface font-name 'Berkeley Mono Variable 11'
gsettings set org.gnome.desktop.interface document-font-name 'Berkeley Mono Variable 11'
gsettings set org.gnome.desktop.interface monospace-font-name 'Berkeley Mono Variable 11'
gsettings set org.gnome.desktop.wm.preferences titlebar-font 'Berkeley Mono Variable Bold 11'
gsettings set org.gnome.desktop.interface font-antialiasing 'grayscale'
gsettings set org.gnome.desktop.interface font-hinting 'slight'
```

The user D-Bus Secret Service entry routes activation to the existing GNOME Keyring systemd service, avoiding a
second daemon. Login unlocking also requires `pam_gnome_keyring.so` in the machine's PAM login configuration and
a `login` keyring encrypted with the login password; Stow does not configure PAM or move keyrings.

## Light Effects Mode

`Super+Ctrl+G` toggles light effects mode: border and glow gradients stop rotating, and wobble is disabled.
Static border/glow colors, blur, shadows, and ordinary window/workspace animations remain unchanged. It does not
change Do Not Disturb. Toggling while game mode is active selects the effects to restore after game mode ends.

All devices start in light effects mode and use standard Kawase blur by default. Set `light_effects = false` in a
device profile to opt back into rotating angle loops and wobble at startup. Reloading the config restores the device
default; the light effects toggle does not change the blur variant.

## Steam Gaming

`Super+G` (or `Super+0`) focuses workspace 10, launching Steam when it is created empty. Steam and game windows route
to workspace 10 without switching focus. Steam game windows matching `^steam_app_[0-9]+$` open fullscreen and are
marked as `game` content; `render.direct_scanout` is currently `0` (disabled) in `hyprland.lua`.

While workspace 10 is visible and occupied on any monitor, performance mode disables animations, blur, motion
blur, shadows, glow, wobble, and rounding. Leaving or emptying the workspace restores the settings captured when
automation enabled the mode. `Super+Shift+G` remains the manual toggle and can suppress automation for the current
Steam session.
Game mode temporarily enables Do Not Disturb and restores the prior setting on exit, including after a config reload.
Turning DND off yourself during a game is respected. The snapshot lives in the compositor session's runtime directory.

## Summonable Tools and Zoom

- `Super+M`: show/hide Spotify in its own floating scratchpad. The first use launches `spotify-launcher` if the
  workspace is empty. Hiding it keeps Spotify running.
- `Super+Escape`: show/hide the general scratchpad (`Super+Shift+Escape` moves the focused window to it).
- `Ctrl+Super+wheel up/down`: zoom the desktop in/out in 10% steps, between 1x and 3x.
  Scrolling back down to 1x restores the normal view; no separate reset key is needed.

## Capture Shortcuts

- `Super+O`: select a region, recognize text with Tesseract, and copy it. Canceling leaves the clipboard alone.
- `Super+F9`: start/stop Noctalia's 30-second replay buffer. It captures the monitor focused when recording starts,
  with desktop audio, at 60 fps using hardware HEVC encoding. The recorder bar widget shows its status.
- `Super+F10`: save the active buffer to `~/videos/Recordings`. Start the buffer before the moment you want to save.

Replay is opt-in each session and buffers in RAM. It requires `gpu-screen-recorder` and Noctalia's official
`noctalia/screen_recorder` plugin. Shared recording settings live in `../noctalia/recording.toml`.

## Device Profiles

Device selection is handled by `device/init.lua`.

It reads the hostname from:

```text
/proc/sys/kernel/hostname
```

Then it tries to load:

```lua
require("device.<hostname>")
```

If no matching file exists, it falls back to:

```lua
require("device.default")
```

Profiles are data tables. They should not directly call `hl.monitor`, `hl.device`, `hl.workspace_rule`, or `hl.on`. The
loader applies the data.

Supported profile fields:

- `main_monitor`
- `config` (device-specific compositor overrides)
- `light_effects` (default state of the light effects toggle)
- `secondary_monitor`
- `laptop_monitor`
- `monitors`
- `devices`
- `workspaces`
- `window_rules`
- `layer_rules`
- `workspace_routing`
- `startup`
- `binds`

`workspace_routing` accepts ordered `monitors` and a list of `workspaces`. Managed workspaces follow the first connected
preferred monitor. Without one, Hyprland leaves them on the remaining or focused monitor. This complements explicit
workspace rules instead of replacing them; for example, a laptop profile can keep workspace 1 on its internal panel
while routing workspaces 2 through 10 to an external display.

## Lid And Clamshell Behavior

Laptop profiles opt in by defining `laptop_monitor`. While Hyprland is running, `modules/lid.lua` takes logind's
low-level lid-switch inhibitor so only this config handles lid events; logind's normal fallback behavior remains intact
outside Hyprland.

- Closing with an active external display enables clamshell mode and removes the internal panel from the layout.
- A mirrored external display is made standalone before the internal panel is removed.
- Closing without an external display locks and suspends the laptop.
- Disconnecting the last external display while the lid is closed locks and suspends the laptop.
- Opening the lid reapplies the active device profile's monitor rules.

Example:

```lua
local laptop_monitor = "desc:Samsung Display Corp. 0x4165"
local external_monitor = "desc:CSF HDMI"

return {
    main_monitor = external_monitor,
    secondary_monitor = external_monitor,
    laptop_monitor = laptop_monitor,

    monitors = {
        {
            output = laptop_monitor,
            mode = "3840x2400@60",
            position = "0x0",
            scale = 1.5,
        },
        {
            output = external_monitor,
            mode = "preferred",
            position = "auto",
            scale = 1,
        },
    },

    devices = {
        {
            name = "elan0683:00-04f3:320b-touchpad",
            sensitivity = 0.5,
            scroll_factor = 1.0,
        },
    },

    workspaces = {
        {
            workspace = "name:laptop",
            monitor = laptop_monitor,
            default = true,
        },
    },

    startup = {
        {
            command = "firefox",
            rules = { workspace = "1 silent" },
        },
    },

    binds = {
        {
            keys = "SUPER + grave",
            dispatcher = hl.dsp.focus({ workspace = "name:laptop" }),
            desc = "Laptop workspace",
        },
    },
}
```

## Monitor Selectors

Prefer `desc:` monitor selectors when the monitor description is known. They are more stable than output names like
`eDP-1`, `HDMI-A-1`, or `DP-1`.

Get monitor descriptions with:

```sh
hyprctl -j monitors all
```

Then use the `description` field:

```lua
local laptop_monitor = "desc:Samsung Display Corp. 0x4165"
```

The current `outrival` profile uses real `desc:` selectors for its laptop panel and external displays. Other device
profiles may still use port names until their monitor descriptions are captured while connected.

On `outrival`, dynamic display placement is driven by `workspace_routing` (preferring work DisplayPort, then work HDMI,
then the home display, falling back to the laptop panel) rather than freezing `main_monitor` at config load time. Its
workspace placement deliberately follows the lid and monitor state:

- Without an external display, all workspaces stay on the laptop panel.
- With an external display and the lid open, workspace 1 stays on the laptop panel while workspaces 2 through 10 route
  to the preferred external display.
- Closing the lid with an external display disables the laptop panel, so workspace 1 migrates to the external display
  and all workspaces are external.
- Reopening the lid restores the laptop panel and workspace 1; workspaces 2 through 10 remain external.

## Adding A New Device

- Check the hostname:

```sh
cat /proc/sys/kernel/hostname
```

- Create `device/<hostname>.lua`.

- Start with `device/default.lua` or an existing profile.

- Add monitor descriptions from:

```sh
hyprctl -j monitors all
```

- Validate and reload:

```sh
luac -p hyprland.lua modules/*.lua device/*.lua
lua-language-server --check=. --checklevel=Error --check_format=pretty --logpath=/tmp/hypr-lua-language-server
hyprctl reload
hyprctl configerrors
```

## Noctalia Colors

`~/.config/hypr/noctalia.lua` is generated by Noctalia's enabled Hyprland template. `hyprland.lua` attempts to load it
with `pcall(require, "noctalia")` after the tracked config is applied.

When present, the generated theme overrides the fallback border and group colors. Noctalia rewrites it when the theme
changes. When absent, Hyprland keeps the tracked fallback colors.

## Validation

Useful checks after editing:

```sh
lua tests/binds.lua
lua tests/binds.lua full
lua tests/exec.lua
lua tests/gestures.lua
lua tests/layouts.lua
lua tests/lid.lua
lua tests/rules.lua
lua tests/workspace_routing.lua
python3 tests/game-dnd.py
luac -p hyprland.lua modules/*.lua device/*.lua
lua-language-server --check=. --checklevel=Warning --check_format=pretty --logpath=/tmp/hypr-lua-language-server
bash plugins/brightness-scroll/load.sh --build-only
hyprctl reload
hyprctl configerrors
```

`hyprctl configerrors` should print nothing when the config is clean.
