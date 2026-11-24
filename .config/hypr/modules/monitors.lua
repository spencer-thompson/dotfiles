local M = {}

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

return M
