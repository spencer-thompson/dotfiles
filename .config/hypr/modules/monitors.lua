local M = {}
local active_device = {}

local function copy_rule(rule)
	local copy = {}

	for key, value in pairs(rule) do
		copy[key] = value
	end

	return copy
end

function M.setup(device)
	active_device = device or {}
end

function M.is_enabled(monitor)
	return monitor ~= nil and monitor.enabled ~= false
end

function M.matches(selector, monitor)
	if type(selector) ~= "string" or selector == "" or not monitor then
		return false
	end

	local description = selector:match("^desc:(.+)$")
	if description then
		return type(monitor.description) == "string"
			and (monitor.description == description or monitor.description:sub(1, #description) == description)
	end

	return monitor.name == selector
end

function M.profile_rule_for(device, monitor)
	for _, rule in ipairs((device and device.monitors) or {}) do
		if M.matches(rule.output, monitor) then
			return rule
		end
	end
end

function M.standalone_rule(device, monitor)
	local profile_rule = M.profile_rule_for(device, monitor)
	local rule = profile_rule and copy_rule(profile_rule)
		or {
			output = monitor.name,
			mode = "preferred",
			position = "auto",
			scale = monitor.scale or 1,
		}

	rule.mirror = ""
	return rule
end

function M.mirror_rule(device, monitor, source_output)
	local profile_rule = M.profile_rule_for(device, monitor)
	local rule = profile_rule and copy_rule(profile_rule)
		or {
			output = monitor.name,
			mode = "preferred",
			position = "auto",
			scale = 1,
		}

	rule.mirror = source_output
	return rule
end

local function collect_monitors()
	local monitors = {}
	local seen = {}
	local mirrored_set = {}

	local function add(monitor)
		if not monitor then
			return
		end

		local key = monitor.name or monitor
		if seen[key] then
			return
		end

		seen[key] = true
		monitors[#monitors + 1] = monitor
	end

	for _, monitor in ipairs(hl.get_monitors({ all = true }) or {}) do
		add(monitor)

		if type(monitor.mirrors) == "table" then
			for _, mirrored in ipairs(monitor.mirrors) do
				mirrored_set[mirrored.name or mirrored] = true
				add(mirrored)
			end
		end
	end

	return monitors, mirrored_set
end

local function find_source_monitor(device, monitors, mirrored_set)
	local laptop_selector = device and device.laptop_monitor
	if type(laptop_selector) == "string" and laptop_selector ~= "" then
		for _, monitor in ipairs(monitors) do
			if M.matches(laptop_selector, monitor) then
				if not M.is_enabled(monitor) then
					return nil, "Laptop display is disabled; cannot mirror"
				end

				return monitor
			end
		end

		return nil, "Laptop display not found"
	end

	local main_selector = device and device.main_monitor
	if type(main_selector) == "string" and main_selector ~= "" then
		for _, monitor in ipairs(monitors) do
			if M.is_enabled(monitor) and M.matches(main_selector, monitor) then
				return monitor
			end
		end
	end

	local fallback = nil
	for _, monitor in ipairs(monitors) do
		local is_mirror = monitor.is_mirror == true or mirrored_set[monitor.name or monitor] == true
		if M.is_enabled(monitor) and not is_mirror then
			if monitor.focused then
				return monitor
			end

			fallback = fallback or monitor
		end
	end

	if fallback then
		return fallback
	end

	return nil, "No source display available"
end

function M.toggle_mirror()
	local monitors, mirrored_set = collect_monitors()
	local source, err = find_source_monitor(active_device, monitors, mirrored_set)
	if not source then
		hl.notification.create({ text = err, timeout = 2000, icon = "info" })
		return false
	end

	local externals = {}
	local mirrored_externals = {}

	for _, monitor in ipairs(monitors) do
		local is_source = monitor == source or (monitor.name ~= nil and monitor.name == source.name)
		if M.is_enabled(monitor) and not is_source then
			externals[#externals + 1] = monitor
			if monitor.is_mirror == true or mirrored_set[monitor.name or monitor] == true then
				mirrored_externals[#mirrored_externals + 1] = monitor
			end
		end
	end

	if #externals == 0 then
		hl.notification.create({ text = "No external display connected", timeout = 2000, icon = "info" })
		return false
	end

	local names = {}
	if #mirrored_externals > 0 then
		for _, monitor in ipairs(mirrored_externals) do
			hl.monitor(M.standalone_rule(active_device, monitor))
			names[#names + 1] = monitor.name or "external"
		end

		hl.notification.create({
			text = "Extended display: " .. table.concat(names, ", "),
			timeout = 2000,
			icon = "info",
		})
		return false
	end

	local source_output = source.name or active_device.laptop_monitor
	for _, monitor in ipairs(externals) do
		hl.monitor(M.mirror_rule(active_device, monitor, source_output))
		names[#names + 1] = monitor.name or "external"
	end

	hl.notification.create({
		text = "Mirroring " .. source_output .. " to " .. table.concat(names, ", "),
		timeout = 2000,
		icon = "ok",
	})
	return true
end

return M
