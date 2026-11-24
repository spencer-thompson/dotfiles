local monitors = {}
local applied_monitor_rules = {}
local timers = {}
local event_handlers = {}
local notifications = {}
local executed_commands = {}
local lid_state = "open"

local original_io_open = io.open

---@diagnostic disable-next-line: duplicate-set-field
io.open = function(path, mode)
	if path == "/proc/acpi/button/lid/LID/state" then
		return {
			read = function()
				return "state:      " .. lid_state
			end,
			close = function() end,
		}
	end

	if path:match("^/proc/acpi/button/lid/") then
		return nil
	end

	return original_io_open(path, mode)
end

---@type any
_G.hl = {
	bind = function() end,
	dispatch = function() end,
	dsp = {
		dpms = function(spec)
			return spec
		end,
	},
	exec_cmd = function(cmd)
		executed_commands[#executed_commands + 1] = cmd
	end,
	get_monitors = function()
		return monitors
	end,
	monitor = function(rule)
		applied_monitor_rules[#applied_monitor_rules + 1] = rule
	end,
	notification = {
		create = function(opts)
			notifications[#notifications + 1] = opts
		end,
	},
	on = function(event, callback)
		event_handlers[event] = callback
	end,
	timer = function(callback, opts)
		timers[#timers + 1] = { callback = callback, opts = opts }
	end,
}

local lid = require("modules.lid")
local laptop_monitor = "desc:Laptop"
local external_monitor = "desc:External"
local profile = {
	laptop_monitor = laptop_monitor,
	monitors = {
		{
			output = laptop_monitor,
			mode = "preferred",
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
}

local laptop = { name = "eDP-1", description = "Laptop", enabled = false }
local external = { name = "DP-1", description = "External", enabled = true }

lid_state = "closed"
monitors = { laptop, external }

local effective_rules = lid.effective_monitor_rules(profile)

assert(effective_rules[1].disabled == true, "kept the laptop disabled while reloading in clamshell mode")
assert(effective_rules[1] ~= profile.monitors[1], "copied the laptop rule before overriding it")
assert(profile.monitors[1].disabled == nil, "left the device profile unchanged")

lid_state = "open"
effective_rules = lid.effective_monitor_rules(profile)
assert(effective_rules[1].disabled == nil, "kept the laptop enabled while the lid was open")

lid_state = "closed"
monitors = { laptop }
effective_rules = lid.effective_monitor_rules(profile)
assert(effective_rules[1].disabled == nil, "left the laptop enabled until closed-lid suspension without an external")

monitors = { laptop, external }
notifications = {}
executed_commands = {}
lid.setup(profile)
assert(executed_commands[1]:find("flock -n", 1, true), "used non-blocking flock for the lid inhibitor")
assert(#timers == 1, "scheduled closed-lid reconciliation")
assert(timers[1].opts.timeout == 250, "used short reconciliation delay on config reload")
timers[1].callback()
assert(#applied_monitor_rules == 0, "did not disable an already-disabled laptop panel again")
assert(#notifications == 0, "avoided notification spam when reloading already in clamshell mode")

laptop.enabled = true
timers = {}
notifications = {}
lid.setup(profile)
assert(#timers == 1, "scheduled closed-lid reconciliation for an enabled laptop panel")
timers[1].callback()
assert(#applied_monitor_rules == 1, "disabled an enabled laptop panel")
assert(applied_monitor_rules[1].output == laptop_monitor, "disabled the configured laptop panel")
assert(applied_monitor_rules[1].disabled == true, "applied the disabled monitor rule")
assert(#notifications == 1, "notified when entering clamshell mode")

-- Boot with empty monitor list uses longer grace period and reconciles on monitor.added.
monitors = {}
timers = {}
applied_monitor_rules = {}
notifications = {}
lid.setup(profile)
assert(#timers == 1 and timers[1].opts.timeout == 2000, "gave DRM enumeration time before suspending on closed-lid boot")
laptop.enabled = true
monitors = { laptop, external }
event_handlers["monitor.added"]()
assert(#applied_monitor_rules == 1 and applied_monitor_rules[1].disabled == true, "enabled clamshell as soon as external appeared")
laptop.enabled = false
timers[1].callback()
assert(#applied_monitor_rules == 1, "startup timer became a no-op once clamshell was already active")

-- Disconnecting external display waits 2s and aborts if reconnected or lid opened.
timers = {}
executed_commands = {}
monitors = { laptop }
event_handlers["monitor.removed"]()
assert(#timers == 1 and timers[1].opts.timeout == 2000, "waited 2s before suspending after monitor removal")
monitors = { laptop, external }
event_handlers["monitor.added"]()
timers[1].callback()
assert(#executed_commands == 0, "aborted suspend when external monitor reappeared")

timers = {}
monitors = { laptop }
event_handlers["monitor.removed"]()
timers[1].callback()
assert(
	executed_commands[1] == "loginctl lock-session && systemctl suspend",
	"suspended when lid remained closed with no external monitors"
)

io.open = original_io_open

print("lid tests passed")
