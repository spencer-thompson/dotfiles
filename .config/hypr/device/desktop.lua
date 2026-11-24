local programs = require("modules.programs")
local main_monitor = "DP-1"
local secondary_monitor = "HDMI-A-1"

return {
	main_monitor = main_monitor,
	secondary_monitor = secondary_monitor,

	monitors = {
		{
			output = main_monitor,
			mode = "3440x1440@100",
			position = "0x0",
			scale = "auto",
		},
		{
			output = secondary_monitor,
			mode = "1920x1080@60",
			position = "-1080x0",
			scale = "auto",
			transform = 1,
		},
	},

	workspaces = {
		{
			workspace = "name:vertical",
			monitor = secondary_monitor,
			default = true,
		},
		{
			workspace = "name:discord",
			default = false,
			on_created_empty = "discord",
		},
	},

	startup = {
		{
			command = programs.browser,
			rules = { workspace = "name:vertical silent" },
		},
		{
			command = programs.terminal,
			rules = { workspace = "1 silent" },
		},
		{
			dispatcher = hl.dsp.focus({ monitor = main_monitor }),
		},
	},

	window_rules = {
		{
			name = "desktop-file-chooser",
			match = { class = "^xdg-desktop-portal-gtk$" },
			monitor = main_monitor,
		},
		{
			name = "desktop-screenshots",
			match = { class = "^com\\.gabm\\.satty$" },
			monitor = main_monitor,
		},
	},

	binds = {
		{
			keys = "SUPER + grave",
			dispatcher = hl.dsp.focus({ workspace = "name:vertical" }),
			desc = "Vertical workspace",
		},
		{
			keys = "SUPER + SHIFT + grave",
			dispatcher = hl.dsp.window.move({ workspace = "name:vertical", follow = false }),
			desc = "Move to vertical workspace",
		},
	},
}
