local M = {}
local programs = require("modules.programs")

local FLOATING_TAG_PREFIX = "float-size:"
local PIP_MARGIN = 24
local MAX_WIDTH_RATIO = 0.9
local MAX_HEIGHT_RATIO = 0.88

local FLOATING_PRESETS = {
	prompt = {
		width = 0.28,
		height = 0.32,
		min_width = 520,
		max_width = 720,
		min_height = 340,
		max_height = 480,
		priority = 2,
	},
	quick_access = {
		width = 0.38,
		height = 0.48,
		min_width = 760,
		max_width = 1040,
		min_height = 520,
		max_height = 720,
		priority = 3,
	},
	utility = {
		width = 0.40,
		height = 0.70,
		min_width = 880,
		max_width = 1280,
		min_height = 680,
		max_height = 1050,
		priority = 1,
	},
	file_chooser = {
		width = 0.55,
		height = 0.70,
		min_width = 1040,
		max_width = 1500,
		min_height = 720,
		max_height = 1080,
		priority = 1,
	},
	vault = {
		width = 0.60,
		height = 0.78,
		min_width = 1180,
		max_width = 1650,
		min_height = 800,
		max_height = 1200,
		priority = 1,
	},
	viewer = {
		width = 0.65,
		height = 0.75,
		min_width = 1100,
		max_width = 1920,
		min_height = 720,
		max_height = 1280,
		priority = 1,
	},
	canvas = {
		width = 0.70,
		height = 0.80,
		min_width = 1280,
		max_width = 2400,
		min_height = 800,
		max_height = 1500,
		priority = 1,
	},
	spotify = {
		width = 0.70,
		height = 0.70,
		min_width = 1200,
		max_width = 2200,
		min_height = 760,
		max_height = 1400,
		priority = 1,
	},
	pip = {
		width = 0.25,
		height = 0.25,
		min_width = 480,
		max_width = 720,
		aspect_ratio = 16 / 9,
		placement = "bottom_right",
		priority = 2,
	},
}

M.PRESETS = FLOATING_PRESETS

local function logical_monitor_size(monitor)
	if not monitor then
		return nil, nil
	end

	local scale = type(monitor.scale) == "number" and monitor.scale > 0 and monitor.scale or 1
	local rotated = type(monitor.transform) == "number" and (monitor.transform % 2 == 1)
	local width = (rotated and monitor.height or monitor.width) / scale
	local height = (rotated and monitor.width or monitor.height) / scale
	return width, height
end

local function clamp_dimension(logical, ratio, min_px, max_px, max_ratio)
	local desired = math.floor(logical * ratio)
	if min_px then
		desired = math.max(min_px, desired)
	end
	if max_px then
		desired = math.min(max_px, desired)
	end
	return math.min(math.floor(logical * max_ratio), desired)
end

function M.floating_size(monitor, preset_name)
	local preset = assert(FLOATING_PRESETS[preset_name], "unknown floating preset: " .. tostring(preset_name))
	local logical_width, logical_height = logical_monitor_size(monitor)
	if not logical_width or not logical_height then
		return nil, nil
	end

	local width = clamp_dimension(logical_width, preset.width, preset.min_width, preset.max_width, MAX_WIDTH_RATIO)
	local height
	if preset.aspect_ratio then
		height = math.min(
			math.floor(logical_height * MAX_HEIGHT_RATIO),
			math.floor(width / preset.aspect_ratio + 0.5)
		)
	else
		height = clamp_dimension(logical_height, preset.height, preset.min_height, preset.max_height, MAX_HEIGHT_RATIO)
	end

	return width, height
end

local function iter_tags(tags)
	local list = {}
	if type(tags) == "table" then
		for _, tag in ipairs(tags) do
			if type(tag) == "string" then
				list[#list + 1] = tag
			end
		end
	elseif type(tags) == "string" then
		for tag in tags:gmatch("%S+") do
			list[#list + 1] = tag
		end
	end
	return list
end

local function select_floating_preset(window)
	local chosen_name = nil
	local chosen_priority = -math.huge

	for _, tag in ipairs(iter_tags(window.tags)) do
		local name = tag:match("^" .. FLOATING_TAG_PREFIX:gsub("%-", "%%-") .. "(.+)$")
		local preset = name and FLOATING_PRESETS[name]
		if preset and preset.priority >= chosen_priority then
			chosen_name = name
			chosen_priority = preset.priority
		end
	end

	return chosen_name
end

local function bottom_right_position(monitor, width, height)
	local logical_width, logical_height = logical_monitor_size(monitor)
	if not logical_width or not logical_height then
		return nil, nil
	end

	local reserved = type(monitor.reserved) == "table" and monitor.reserved or {}
	local reserved_right = tonumber(reserved[3]) or 0
	local reserved_bottom = tonumber(reserved[4]) or 0
	local x = math.floor((monitor.x or 0) + logical_width - reserved_right - width - PIP_MARGIN)
	local y = math.floor((monitor.y or 0) + logical_height - reserved_bottom - height - PIP_MARGIN)
	return x, y
end

local function apply_floating_preset(window)
	if not window or not window.floating or not window.monitor then
		return
	end

	local preset_name = select_floating_preset(window)
	if not preset_name then
		return
	end

	local preset = FLOATING_PRESETS[preset_name]
	local width, height = M.floating_size(window.monitor, preset_name)
	if not width or not height then
		return
	end

	hl.dispatch(hl.dsp.window.resize({
		x = width,
		y = height,
		window = window,
	}))

	if preset.placement == "bottom_right" then
		local x, y = bottom_right_position(window.monitor, width, height)
		if x and y then
			hl.dispatch(hl.dsp.window.move({
				x = x,
				y = y,
				window = window,
			}))
		end
	else
		hl.dispatch(hl.dsp.window.center({ window = window }))
	end
end

local function layer(namespace, props)
	props.match = { namespace = namespace }
	hl.layer_rule(props)
end

local function window(class, props)
	props.match = { class = class }
	hl.window_rule(props)
end

local function floating(name, match, preset_name, props)
	local preset = assert(FLOATING_PRESETS[preset_name], "unknown floating preset: " .. tostring(preset_name))
	props = props or {}
	props.name = name
	props.match = match
	props.float = true
	if preset.placement == "bottom_right" then
		props.move = { "(monitor_w-window_w-24)", "(monitor_h-window_h-60)" }
	else
		props.center = true
	end
	props.size = {
		("(monitor_w*%g)"):format(preset.width),
		("(monitor_h*%g)"):format(preset.height),
	}
	props.tag = "+" .. FLOATING_TAG_PREFIX .. preset_name
	hl.window_rule(props)
end

local function workspace(name, props)
	props.workspace = name
	hl.workspace_rule(props)
end

local function has_monitor(monitor)
	return type(monitor) == "string" and monitor ~= ""
end

local open_handler_registered = false

function M.setup(opts)
	opts = opts or {}

	local main_monitor = opts.main_monitor or opts.mainMonitor

	if not open_handler_registered and hl.on then
		hl.on("window.open", apply_floating_preset)
		open_handler_registered = true
	end

	-- Baseline compositor hygiene.
	hl.window_rule({
		name = "suppress-maximize-events",
		match = { class = ".*" },
		suppress_event = "maximize",
	})
	hl.window_rule({
		name = "fix-xwayland-drags",
		match = {
			class = "^$",
			title = "^$",
			xwayland = true,
			float = true,
			fullscreen = false,
			pin = false,
		},
		no_focus = true,
	})

	-- Ordinary work windows keep the layout's tiling. Generic modals float and
	-- center at their natural dimensions; named utilities use clamped monitor-
	-- relative sizing presets so they scale cleanly across laptop, ultrawide,
	-- and vertical displays.
	hl.window_rule({
		name = "modal-dialogs",
		match = { modal = true },
		float = true,
		center = true,
		dim_around = true,
	})
	floating("keyring-prompt", {
		class = "^([Gg]cr-prompter(-4)?|org\\.gnome\\.keyring\\.SystemPrompter|org\\.gnome\\.gcr\\.Prompter)$",
	}, "prompt", { dim_around = true, stay_focused = true, no_screen_share = true })
	floating("gpg-pinentry", {
		class = "^(pinentry.*|org\\.gnupg\\.pinentry.*)$",
	}, "prompt", { dim_around = true, stay_focused = true, no_screen_share = true })

	layer("^launcher$", {
		blur = true,
		xray = false,
		dim_around = true,
	})

	floating("appearance-settings", { class = "^nwg-look$" }, "utility")
	floating("qt-settings", { class = "^qt[56]ct$" }, "utility")
	floating("audio-settings", { class = "^org\\.pulseaudio\\.pavucontrol$" }, "utility")
	floating("passwords-and-keys", { class = "^org\\.gnome\\.seahorse\\.Application$" }, "utility", {
		no_screen_share = true,
	})
	floating("file-chooser", { class = "^xdg-desktop-portal-gtk$" }, "file_chooser")
	floating("termfilechooser", { class = "^kitty$", initial_title = "^termfilechooser$" }, "file_chooser")
	floating("imv", { class = "^imv$" }, "viewer")
	floating("screenshots", { class = "^com\\.gabm\\.satty$" }, "canvas", { dim_around = true })

	local password_manager = "^(1[Pp]assword|com\\.(1|one)password\\.(1|One)[Pp]assword)$"
	floating("1password", { class = password_manager }, "vault", {
		no_screen_share = true,
	})
	-- Quick Access is a separate transient window, not the full vault UI.
	floating("1password-quick-access", {
		class = password_manager,
		initial_title = "^.*Quick Access.*$",
	}, "quick_access", {
		dim_around = true,
		stay_focused = true,
		no_screen_share = true,
	})

	floating("browser-pip", {
		class = "^(firefox|chromium)$",
		title = "^Picture[- ]in[- ][Pp]icture$",
	}, "pip", {
		pin = true,
		keep_aspect_ratio = true,
		no_initial_focus = true,
	})
	floating("firefox-utilities", {
		class = "^firefox$",
		title = "^(Library|About Mozilla Firefox|Page Info|Extension: .*)$",
	}, "utility")

	hl.window_rule({
		name = "zoom-popouts",
		match = {
			class = "^[Zz]oom$",
			title = "^(as_toolbar|annotate_toolbar|menu window|Meeting Chat|Participants.*|Polls.*|Zoom)$",
		},
		float = true,
		no_initial_focus = true,
	})

	hl.window_rule({
		name = "special-kitty",
		match = { class = "^kitty$" },
		scroll_touchpad = 5,
	})

	hl.window_rule({
		name = "special-ghostty",
		match = { class = "^com\\.mitchellh\\.ghostty$" },
		scroll_touchpad = 2.5,
	})

	-- The annotation popup has a large transparent surface around its editor.
	-- Compositor effects expose that surface as a blurred, bordered rectangle.
	hl.window_rule({
		name = "chatgpt-browser-comment",
		match = {
			class = "^chatgpt$",
			initial_title = "^Browser comment$",
		},
		decorate = false,
		no_shadow = true,
		no_glow = true,
		no_wobble = true,
		no_blur = true,
		no_anim = true,
	})

	hl.window_rule({
		name = "codex-pet-overlay",
		match = {
			class = "^codex-desktop$",
			title = "^Codex$",
			float = true,
		},

		pin = true,
		no_initial_focus = true,
		no_follow_mouse = true,
		decorate = false,
		no_shadow = true,
		no_glow = true,
		no_wobble = true,
		no_blur = true,
	})

	hl.window_rule({
		name = "slack-main",
		match = {
			class = "^slack$",
			initial_title = "^Slack$",
		},
		workspace = "1 silent",
	})
	hl.window_rule({
		name = "slack-popouts",
		match = {
			class = "^slack$",
			title = "^(Huddle.*|Slack \\| mini panel.*)$",
		},
		float = true,
		no_initial_focus = true,
	})

	workspace("special:spotify", { on_created_empty = "spotify-launcher" })
	floating("spotify-scratchpad", { class = "^[Ss]potify$" }, "spotify", {
		workspace = "special:spotify silent",
	})

	local steam_workspace = { on_created_empty = "steam" }
	local steam_client = { workspace = "10 silent" }
	if has_monitor(main_monitor) then
		steam_workspace.monitor = main_monitor
		steam_client.monitor = main_monitor
	end
	window("^steam$", steam_client)
	workspace("10", steam_workspace)

	for number = 2, 5 do
		workspace(tostring(number), { on_created_empty = programs.terminal })
	end

	local steam_game = {
		name = "steam-games",
		workspace = "10 silent",
		content = "game",
		fullscreen = true,
	}
	if has_monitor(main_monitor) then
		steam_game.monitor = main_monitor
	end
	window("^steam_app_[0-9]+$", steam_game)

	window("^discord$", { no_initial_focus = true })
	window("^chromium$", { no_initial_focus = true })

	hl.window_rule({
		name = "outrival-operator",
		match = { class = "^outrival-operator$" },
		float = true,
		center = true,
		size = { "(monitor_w*0.6)", "(monitor_h*0.7)" },
		border_size = 2,
		border_color = "rgb(ff0000)",
		no_blur = true,
		no_initial_focus = true,
		focus_on_activate = false,
		suppress_event = "maximize",
	})

	hl.layer_rule({
		name = "noctalia",
		match = {
			namespace = "^noctalia-(bar-.+|dock|panel|attached-panel|osd|window-switcher)$",
		},
		no_anim = true,
		ignore_alpha = 0.5,
		blur = true,
		blur_popups = true,
	})

	hl.layer_rule({
		name = "noctalia-notifications",
		match = {
			namespace = "^noctalia-notification$",
		},
		no_anim = true,
		ignore_alpha = 0.5,
		blur = true,
		blur_popups = true,
		no_screen_share = true,
	})

	floating("noctalia-settings", { class = "^dev\\.noctalia\\.Noctalia$" }, "utility")
	floating("quickshell-settings", { class = "^org\\.quickshell$" }, "utility")
end

return M
