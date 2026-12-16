local programs = require("modules.programs")
local laptop_monitor = "desc:Samsung Display Corp. 0x4165"
local work_external_dp_monitor = "desc:CSF DP"
local work_external_hdmi_monitor = "desc:CSF HDMI"
local home_external_monitor = "desc:Samsung Electric Company Odyssey G75F HNTL201148"
local projector_monitor = "desc:Hisense Electric Co. Ltd. HISENSE 0x676C626C"

-- Workspaces 2-10 follow connected external displays dynamically via
-- modules.workspace_routing rather than freezing a monitor at config load.
local routed_workspaces = {}
for workspace = 2, 10 do
	routed_workspaces[#routed_workspaces + 1] = tostring(workspace)
end

return {
	config = {
		render = {
			new_render_scheduling = true,
		},
	},
	main_monitor = nil,
	secondary_monitor = nil,
	laptop_monitor = laptop_monitor,

	monitors = {
		{
			output = laptop_monitor,
			mode = "3840x2400@60",
			position = "0x0",
			scale = 1.5,
		},
		{
			output = work_external_dp_monitor,
			mode = "5120x2160@120",
			position = "-640x-2160",
			scale = 1,
		},
		{
			output = work_external_hdmi_monitor,
			mode = "modeline 594.00 5120 5168 5200 5280 2160 2163 2173 2250 +hsync -vsync",
			position = "-640x-2160",
			scale = 1,
		},
		{
			output = home_external_monitor,
			mode = "5120x2160@179.99",
			position = "-640x-2160",
			scale = 1,
		},
		{
			output = projector_monitor,
			mode = "preferred",
			position = "auto",
			scale = 1,
			mirror = laptop_monitor,
		},
	},

	devices = {
		{
			name = "elan0683:00-04f3:320b-touchpad",
			sensitivity = 0.5,
			scroll_factor = 1.0,
		},
		{
			name = "apple-inc.-magic-trackpad",
			sensitivity = 0.6,
			clickfinger_behavior = true,
		},
		{
			name = "apple-inc.-magic-trackpad-1",
			sensitivity = 0.6,
			clickfinger_behavior = true,
		},
	},

	workspaces = {
		{
			workspace = "1",
			monitor = laptop_monitor,
			default = true,
		},
	},

	window_rules = {
		{
			name = "slack-chatgpt-no-auto-hdr",
			match = { class = "^(slack|chatgpt)$" },
			no_auto_hdr = true,
		},
		{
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
		},
	},

	workspace_routing = {
		monitors = { work_external_dp_monitor, work_external_hdmi_monitor, home_external_monitor },
		workspaces = routed_workspaces,
	},

	startup = {
		"slack --gtk-version=3 --force-renderer-accessibility",
		{
			command = programs.browser,
			rules = { workspace = "1 silent" },
		},
	},
}
