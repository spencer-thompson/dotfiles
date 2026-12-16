local mod = "SUPER"
local programs = require("modules.programs")
local layouts = require("modules.layouts")
local looks = require("modules.looks")
local monitors = require("modules.monitors")

local function bind(keys, dispatcher, desc, opts)
	if type(desc) == "table" and opts == nil then
		opts = desc
		desc = nil
	end

	opts = opts or {}

	if desc and opts.desc == nil and opts.description == nil then
		opts.desc = desc
	end

	hl.bind(keys, dispatcher, opts)
end

local function exec(cmd)
	return hl.dsp.exec_cmd(cmd)
end

local function adjust_zoom(delta)
	return function()
		local current = hl.get_config("cursor.zoom_factor")
		-- Round wheel steps so zooming back out reaches exactly 1x.
		local zoom = math.floor((current + delta) * 100 + 0.5) / 100
		hl.config({ cursor = { zoom_factor = math.max(1, math.min(3, zoom)) } })
	end
end

local function move_to_workspace(workspace)
	return hl.dsp.window.move({ workspace = workspace, follow = false })
end

local function float_and_center()
	local window = hl.get_active_window()

	if not window then
		return
	end

	if not window.floating then
		hl.dispatch(hl.dsp.window.float({ action = "enable", window = window }))

		local monitor = window.monitor
		if monitor then
			local rotated = type(monitor.transform) == "number" and (monitor.transform % 2 == 1)
			local logical_width = (rotated and monitor.height or monitor.width) / monitor.scale
			local logical_height = (rotated and monitor.width or monitor.height) / monitor.scale
			local target_width = math.min(math.floor(logical_width * 0.9), math.max(960, math.floor(logical_width * 0.3)))
			local target_height = math.floor(logical_height * 0.8)
			hl.dispatch(hl.dsp.window.resize({
				x = target_width,
				y = target_height,
				window = window,
			}))
		end
	end

	hl.dispatch(hl.dsp.window.center({ window = window }))
end

local function tile_window(window)
	layouts.prepare_spatial_tile(window)
	hl.dispatch(hl.dsp.window.float({ action = "disable", window = window }))
end

local function tile_active_window()
	local window = hl.get_active_window()

	if window and window.floating then
		tile_window(window)
	end
end

local function toggle_floating()
	local window = hl.get_active_window()

	if not window then
		return
	end

	if window.floating then
		tile_window(window)
	else
		hl.dispatch(hl.dsp.window.float({ action = "enable", window = window }))
	end
end

local function cycle_floating_or_roll()
	local window = hl.get_active_window()

	if not window then
		return
	end

	if window.floating then
		hl.dispatch(hl.dsp.window.cycle_next({ floating = true }))
	else
		hl.dispatch(hl.dsp.layout("rollnext"))
	end
end

local function squared_distance_to_window(x, y, window)
	local left = window.at.x
	local right = left + window.size.x
	local top = window.at.y
	local bottom = top + window.size.y
	local dx = math.max(left - x, 0, x - right)
	local dy = math.max(top - y, 0, y - bottom)

	return dx * dx + dy * dy
end

local function focus_nearest_opposite_window()
	local window = hl.get_active_window()

	if not window or not window.workspace then
		return
	end

	local center_x = window.at.x + window.size.x / 2
	local center_y = window.at.y + window.size.y / 2
	local nearest = nil
	local nearest_distance = math.huge

	for _, candidate in
		ipairs(hl.get_windows({
			floating = not window.floating,
			mapped = true,
			workspace = window.workspace,
		}))
	do
		if candidate.visible then
			local distance = squared_distance_to_window(center_x, center_y, candidate)

			if distance < nearest_distance then
				nearest = candidate
				nearest_distance = distance
			end
		end
	end

	if nearest then
		hl.dispatch(hl.dsp.focus({ window = nearest }))
	end
end

local function swap_or_snap(direction)
	return function()
		local window = hl.get_active_window()

		if not window then
			return
		end

		if window.floating then
			hl.dispatch(hl.dsp.window.move({ direction = direction, window = window }))
		else
			hl.dispatch(hl.dsp.window.swap({ direction = direction }))
		end
	end
end

local function adjust_gaps(delta)
	return function()
		local gaps_in = hl.get_config("general.gaps_in").top
		local gaps_out = hl.get_config("general.gaps_out").top

		hl.config({
			general = {
				gaps_in = math.max(0, gaps_in + delta),
				gaps_out = math.max(0, gaps_out + delta),
			},
		})
	end
end

local performance_snapshot = nil
local performance_mode_source = nil
local automatic_performance_mode_suppressed = false

local function sync_game_dnd()
	-- Query the current mode in the child, so queued updates cannot arrive out of order.
	hl.exec_cmd("~/.config/hypr/scripts/game-dnd.sh")
end

local function capture_visual_settings()
	return {
		animations = {
			enabled = hl.get_config("animations.enabled"),
		},
		decoration = {
			shadow = { enabled = hl.get_config("decoration.shadow.enabled") },
			blur = { enabled = hl.get_config("decoration.blur.enabled") },
			motion_blur = { enabled = hl.get_config("decoration.motion_blur.enabled") },
			glow = { enabled = hl.get_config("decoration.glow.enabled") },
			rounding = hl.get_config("decoration.rounding"),
		},
	}
end

local function enable_performance_mode(source)
	if performance_mode_source then
		return
	end

	performance_snapshot = capture_visual_settings()
	performance_mode_source = source

	hl.config({
		animations = { enabled = false },
		decoration = {
			shadow = { enabled = false },
			blur = { enabled = false },
			motion_blur = { enabled = false },
			glow = { enabled = false },
			rounding = 0,
		},
	})
	looks.set_performance_mode(true)
	hl.notification.create({ text = "Performance mode enabled", timeout = 2000, icon = "ok" })
	sync_game_dnd()
end

local function disable_performance_mode()
	if not performance_mode_source then
		return
	end

	local snapshot = performance_snapshot
	performance_snapshot = nil
	performance_mode_source = nil

	if snapshot then
		hl.config(snapshot)
	end
	looks.set_performance_mode(false)
	hl.notification.create({ text = "Performance mode disabled", timeout = 2000, icon = "info" })
	sync_game_dnd()
end

local function active_steam_workspace_is_occupied()
	for _, monitor in ipairs(hl.get_monitors()) do
		local workspace = monitor.active_workspace

		if workspace and workspace.name == "10" and workspace.windows > 0 then
			return true
		end
	end

	return false
end

local function sync_game_workspace_performance_mode()
	if not active_steam_workspace_is_occupied() then
		automatic_performance_mode_suppressed = false

		if performance_mode_source == "automatic" then
			disable_performance_mode()
			return true
		end

		return false
	end

	if not automatic_performance_mode_suppressed and not performance_mode_source then
		enable_performance_mode("automatic")
		return true
	end

	return false
end

local function toggle_performance_mode()
	if performance_mode_source then
		disable_performance_mode()
		automatic_performance_mode_suppressed = active_steam_workspace_is_occupied()
		return
	end

	automatic_performance_mode_suppressed = false
	enable_performance_mode("manual")
end

for _, event in ipairs({
	"workspace.active",
	"monitor.layout_changed",
	"window.open",
	"window.destroy",
	"window.move_to_workspace",
}) do
	hl.on(event, sync_game_workspace_performance_mode)
end

hl.on("config.reloaded", function()
	local synced_dnd = sync_game_workspace_performance_mode()
	-- A reload can end manual mode; restore its saved DND preference too.
	if not synced_dnd then
		sync_game_dnd()
	end
end)

-- Hyprland utility binds
bind(mod .. " + Return", exec(programs.terminal), "Open terminal")
bind(mod .. " + Q", hl.dsp.window.close(), "Close window")
bind("SHIFT + " .. mod .. " + Q", hl.dsp.window.kill(), "Force kill window")
bind(mod .. " + U", toggle_floating, "Toggle floating")
bind(mod .. " + C", float_and_center, "Float and center")
bind("SHIFT + " .. mod .. " + C", tile_active_window, "Tile window")
bind(mod .. " + SHIFT + G", toggle_performance_mode, "Toggle performance mode")
bind(mod .. " + CTRL + G", looks.toggle_light_effects, "Toggle light effects mode")
bind(mod .. " + SHIFT + M", monitors.toggle_mirror, "Toggle external monitor mirror")
bind(mod .. " + G", hl.dsp.focus({ workspace = 10 }), "Steam workspace")
bind("SHIFT + " .. mod .. " + R", hl.dsp.force_renderer_reload(), "Reload renderer")
bind(mod .. " + F", hl.dsp.window.fullscreen(0), "Toggle fullscreen")
bind(mod .. " + P", exec("hyprpicker -a"), "Pick color")
bind("F11", hl.dsp.window.fullscreen(0), "Toggle fullscreen")

bind(mod .. " + O", exec("~/.config/hypr/scripts/ocr.sh"), "OCR selection")
bind(mod .. " + SHIFT + D", exec("noctalia msg notification-dnd-toggle"), "Toggle do not disturb")
bind(mod .. " + comma", adjust_gaps(2), "Increase Gaps", { repeating = true })
bind(mod .. " + period", adjust_gaps(-2), "Decrease Gaps", { repeating = true })

-- Noctalia
bind(mod .. " + N", exec("noctalia msg panel-toggle control-center notifications"), "Notifications")
bind(mod .. " + D", exec("noctalia msg panel-toggle control-center"), "Control center")
bind(mod .. " + W", exec("noctalia msg wallpaper-next"), "Next wallpaper")
bind(mod .. " + SHIFT + W", exec("noctalia msg panel-toggle noctalia/wallhaven:browser"), "Browse wallpapers")

bind(mod .. " + V", exec("noctalia msg panel-toggle clipboard"), "Clipboard")

bind(mod .. " + R", exec("noctalia msg panel-toggle launcher"), "Launcher")
bind(mod .. " + E", exec("noctalia msg panel-toggle launcher /e"), "Emoji picker")
bind(mod .. " + S", exec([[noctalia msg screenshot-region]]), "Screenshot")
bind(mod .. " + SHIFT + S", exec("noctalia msg settings-toggle"), "Settings")
bind(mod .. " + Backspace", exec("noctalia msg session lock"), "Lock")
bind(
	mod .. " + F9",
	exec("noctalia msg plugin noctalia/screen_recorder:service all replay-toggle"),
	"Toggle 30-second replay buffer"
)
bind(
	mod .. " + F10",
	exec("noctalia msg plugin noctalia/screen_recorder:service all replay-save"),
	"Save the last 30 seconds"
)

-- Voice dictation with vedit
bind(mod .. " + A", exec(os.getenv("HOME") .. "/.local/bin/vedit toggle"), "Toggle dictation")
bind(mod .. " + SHIFT + A", exec(os.getenv("HOME") .. "/.local/bin/vedit cancel"), "Cancel dictation")

-- Flexible bind
bind(mod .. " + Z", exec(os.getenv("HOME") .. "/projects/my-resume/scripts/quick_paste"), "Quick paste")

-- Mouse media keys
bind(mod .. " + mouse:274", exec("playerctl play-pause"), "Play/pause")
bind(mod .. " + mouse:275", exec("playerctl previous"), "Previous track")
bind(mod .. " + mouse:276", exec("playerctl next"), "Next track")

-- Mouse-wheel zoom: scrolling down to 1x resets it without another shortcut.
bind("CTRL + " .. mod .. " + mouse_up", adjust_zoom(0.1), "Zoom in")
bind("CTRL + " .. mod .. " + mouse_down", adjust_zoom(-0.1), "Zoom out")

-- Move/resize windows with mainMod + LMB/RMB and dragging
bind(mod .. " + mouse:272", hl.dsp.window.drag(), "Move window", { mouse = true })
bind(mod .. " + mouse:273", hl.dsp.window.resize(), "Resize window", { mouse = true })

-- Special workspaces
bind(mod .. " + M", hl.dsp.workspace.toggle_special("spotify"), "Show/hide Spotify")

bind(mod .. " + Escape", hl.dsp.workspace.toggle_special(), "Toggle scratchpad")
bind(mod .. " + SHIFT + Escape", move_to_workspace("special"), "Move to scratchpad")
-- bind("CTRL + Space", hl.dsp.workspace.toggle_special(), "Toggle scratchpad")
-- bind(mod .. " + Space", hl.dsp.workspace.toggle_special(), "Toggle scratchpad")
-- bind("SHIFT + CTRL + Space", move_to_workspace("special"), "Move to scratchpad")

-- Laptop keys
bind("XF86AudioMute", exec("noctalia msg volume-mute"), "Mute audio", { locked = true })
bind("XF86AudioMicMute", exec("noctalia msg mic-mute"), "Mute microphone", { locked = true })
bind("XF86AudioLowerVolume", exec("noctalia msg volume-down 1%"), "Volume down", { repeating = true, locked = true })
bind("XF86AudioRaiseVolume", exec("noctalia msg volume-up 1%"), "Volume up", { repeating = true, locked = true })
bind("XF86AudioPrev", exec("playerctl previous"), "Previous track", { locked = true })
bind("XF86AudioPlay", exec("playerctl play-pause"), "Play/pause", { locked = true })
bind("XF86AudioNext", exec("playerctl next"), "Next track", { locked = true })
bind(
	"XF86MonBrightnessDown",
	exec("noctalia msg brightness-down all"),
	"Brightness down",
	{ repeating = true, locked = true }
)
bind(
	"XF86MonBrightnessUp",
	exec("noctalia msg brightness-up all"),
	"Brightness up",
	{ repeating = true, locked = true }
)

-- Move focus with mainMod + arrow keys
bind(mod .. " + left", hl.dsp.focus({ direction = "left" }), "Focus left")
bind(mod .. " + right", hl.dsp.focus({ direction = "right" }), "Focus right")
bind(mod .. " + up", hl.dsp.focus({ direction = "up" }), "Focus up")
bind(mod .. " + down", hl.dsp.focus({ direction = "down" }), "Focus down")

-- Vim focus binds
bind(mod .. " + h", hl.dsp.focus({ direction = "left" }), "Focus left")
bind(mod .. " + j", hl.dsp.focus({ direction = "down" }), "Focus down")
bind(mod .. " + k", hl.dsp.focus({ direction = "up" }), "Focus up")
bind(mod .. " + l", hl.dsp.focus({ direction = "right" }), "Focus right")

-- Nudge floating windows
bind(
	"CTRL + " .. mod .. " + h",
	hl.dsp.window.move({ x = -12, y = 0, relative = true }),
	"Nudge window left",
	{ repeating = true }
)
bind(
	"CTRL + " .. mod .. " + j",
	hl.dsp.window.move({ x = 0, y = 12, relative = true }),
	"Nudge window down",
	{ repeating = true }
)
bind(
	"CTRL + " .. mod .. " + k",
	hl.dsp.window.move({ x = 0, y = -12, relative = true }),
	"Nudge window up",
	{ repeating = true }
)
bind(
	"CTRL + " .. mod .. " + l",
	hl.dsp.window.move({ x = 12, y = 0, relative = true }),
	"Nudge window right",
	{ repeating = true }
)

-- Equal-column layout controls
bind(mod .. " + Tab", cycle_floating_or_roll, "Cycle floating or roll right")
bind("CTRL + " .. mod .. " + Tab", hl.dsp.layout("rollprev"), "Roll layout left")
bind("SHIFT + " .. mod .. " + Tab", focus_nearest_opposite_window, "Toggle focus layer")
bind(mod .. " + bracketleft", hl.dsp.layout("mfact -0.01"), "Narrow layout column", { repeating = true })
bind(mod .. " + bracketright", hl.dsp.layout("mfact +0.01"), "Widen layout column", { repeating = true })
bind(mod .. " + backslash", hl.dsp.layout("mfact reset"), "Reset layout column widths")
bind("SHIFT + " .. mod .. " + h", swap_or_snap("left"), "Move window left")
bind("SHIFT + " .. mod .. " + j", swap_or_snap("down"), "Move window down")
bind("SHIFT + " .. mod .. " + k", swap_or_snap("up"), "Move window up")
bind("SHIFT + " .. mod .. " + l", swap_or_snap("right"), "Move window right")

-- Switch workspaces and move active windows.
for workspace = 1, 10 do
	local key = workspace % 10

	bind(mod .. " + " .. key, hl.dsp.focus({ workspace = workspace }), "Workspace " .. workspace)
	bind("SHIFT + " .. mod .. " + " .. key, move_to_workspace(workspace), "Move to workspace " .. workspace)
end

return {
	performance_mode_enabled = function()
		return performance_mode_source ~= nil
	end,
}
