local M = {}
local env = require("modules.env")

local session_env_names = {
	"DISPLAY",
	"WAYLAND_DISPLAY",
	"HYPRLAND_INSTANCE_SIGNATURE",
}
local seen = {}
for _, name in ipairs(session_env_names) do
	seen[name] = true
end
for _, name in ipairs(env.names or {}) do
	if not seen[name] then
		seen[name] = true
		session_env_names[#session_env_names + 1] = name
	end
end

local session_env = table.concat(session_env_names, " ")

M.once = {
	"noctalia",
	"bash ~/.config/hypr/plugins/brightness-scroll/load.sh",
	"~/.config/hypr/scripts/weather_notification.sh",
	"~/.config/hypr/scripts/updates_notification.sh",
}

hl.on("hyprland.start", function()
	-- Keep environment setup ahead of autostart, without waiting in the compositor.
	local commands = {
		"dbus-update-activation-environment --systemd " .. session_env,
		"systemctl --user import-environment " .. session_env,
		"systemctl --user start hyprland-session.target",
	}

	for _, command in ipairs(M.once) do
		commands[#commands + 1] = command .. " &"
	end

	hl.exec_cmd(table.concat(commands, "\n"))
end)

hl.on("hyprland.shutdown", function()
	hl.exec_cmd("systemctl --user --no-block stop hyprland-session.target")
end)

return M
