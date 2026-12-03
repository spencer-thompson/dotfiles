local layer_rules = {}
local window_rules = {}
local workspace_rules = {}
local event_handlers = {}
local dispatched = {}

local function dispatcher(kind)
	return function(spec)
		return { kind = kind, spec = spec }
	end
end

---@type any
_G.hl = {
	dispatch = function(action)
		dispatched[#dispatched + 1] = action
	end,
	dsp = {
		window = {
			center = dispatcher("center"),
			move = dispatcher("move"),
			resize = dispatcher("resize"),
		},
	},
	layer_rule = function(spec)
		layer_rules[#layer_rules + 1] = spec
	end,
	on = function(event, callback)
		event_handlers[event] = callback
	end,
	window_rule = function(spec)
		window_rules[#window_rules + 1] = spec
	end,
	workspace_rule = function(spec)
		workspace_rules[#workspace_rules + 1] = spec
	end,
}

local rules_module = require("modules.rules")
rules_module.setup({
	main_monitor = "DP-1",
	secondary_monitor = "HDMI-A-1",
})

local function matching(rules, field, value)
	local matches = {}

	for _, rule in ipairs(rules) do
		if rule[field] == value or (rule.match and rule.match[field] == value) then
			matches[#matches + 1] = rule
		end
	end

	return matches
end

assert(#matching(layer_rules, "namespace", "^launcher$") == 0, "removed legacy launcher layer rule")

local noctalia_layer = matching(layer_rules, "name", "noctalia")
local noctalia_notifs = matching(layer_rules, "name", "noctalia-notifications")
assert(#noctalia_layer == 1 and not noctalia_layer[1].match.namespace:find("notification", 1, true), "separated notifications from shared Noctalia layer rule")
assert(#noctalia_notifs == 1 and noctalia_notifs[1].match.namespace == "^noctalia-notification$", "anchored Noctalia notifications layer rule")
assert(noctalia_notifs[1].no_screen_share and noctalia_notifs[1].blur and noctalia_notifs[1].no_anim, "hid Noctalia notifications from screen share while keeping blur")

local suppress_max = matching(window_rules, "name", "suppress-maximize-events")
assert(#suppress_max == 1 and suppress_max[1].match.class == ".*" and suppress_max[1].suppress_event == "maximize", "suppressed maximize requests globally")

local xwayland_drags = matching(window_rules, "name", "fix-xwayland-drags")
assert(
	#xwayland_drags == 1
		and xwayland_drags[1].match.class == "^$"
		and xwayland_drags[1].match.title == "^$"
		and xwayland_drags[1].match.xwayland
		and xwayland_drags[1].match.float
		and xwayland_drags[1].match.fullscreen == false
		and xwayland_drags[1].match.pin == false
		and xwayland_drags[1].no_focus,
	"added XWayland empty-window drag focus fix"
)

local modal = matching(window_rules, "name", "modal-dialogs")
assert(#modal == 1 and modal[1].match.modal and modal[1].float and modal[1].center and modal[1].dim_around, "modal dialogs float and center visibly")
assert(modal[1].size == nil, "generic modal dialogs keep their natural size")

local keyring = matching(window_rules, "name", "keyring-prompt")
assert(#keyring == 1 and keyring[1].dim_around and keyring[1].stay_focused and keyring[1].no_screen_share, "protected keyring prompt")

local pinentry = matching(window_rules, "name", "gpg-pinentry")
assert(#pinentry == 1 and pinentry[1].float and pinentry[1].center and pinentry[1].dim_around and pinentry[1].stay_focused and pinentry[1].no_screen_share, "floated and protected GPG pinentry")

local nwg_look = matching(window_rules, "name", "appearance-settings")
assert(#nwg_look == 1 and nwg_look[1].float and nwg_look[1].center and nwg_look[1].tag == "+float-size:utility", "centered appearance settings with utility preset")

local seahorse = matching(window_rules, "name", "passwords-and-keys")
assert(#seahorse == 1 and seahorse[1].no_screen_share and seahorse[1].tag == "+float-size:utility", "hid seahorse from screen share")

local portal = matching(window_rules, "name", "file-chooser")
local term_portal = matching(window_rules, "name", "termfilechooser")
assert(#portal == 1 and portal[1].tag == "+float-size:file_chooser", "gave GTK file chooser the roomy file_chooser preset")
assert(#term_portal == 1 and term_portal[1].match.initial_title == "^termfilechooser$" and term_portal[1].tag == "+float-size:file_chooser", "matched termfilechooser by initial_title with file_chooser preset")

local imv = matching(window_rules, "name", "imv")
assert(#imv == 1 and imv[1].tag == "+float-size:viewer", "gave imv a landscape-friendly viewer preset")

local vault = matching(window_rules, "name", "1password")
local quick_access = matching(window_rules, "name", "1password-quick-access")
assert(#vault == 1 and #quick_access == 1, "separate main vault and Quick Access rules")
assert(vault[1].match.class:find("one", 1, true) and vault[1].match.class:find("One", 1, true), "matched com.onepassword.OnePassword class")
assert(vault[1].tag == "+float-size:vault" and vault[1].no_screen_share, "gave 1Password main vault the larger preset and screen-share protection")
assert(
	quick_access[1].match.initial_title
		and quick_access[1].tag == "+float-size:quick_access"
		and quick_access[1].dim_around
		and quick_access[1].stay_focused
		and quick_access[1].no_screen_share,
	"gave 1Password Quick Access its own focused, dimmed, private preset"
)

local pip = matching(window_rules, "name", "browser-pip")
assert(#pip == 1 and pip[1].float and pip[1].pin and pip[1].keep_aspect_ratio and pip[1].no_initial_focus and pip[1].tag == "+float-size:pip", "configured pinned browser PiP")

local firefox_utils = matching(window_rules, "name", "firefox-utilities")
assert(#firefox_utils == 1 and firefox_utils[1].float and firefox_utils[1].center and firefox_utils[1].tag == "+float-size:utility", "floated Firefox utility dialogs")

local zoom_popouts = matching(window_rules, "name", "zoom-popouts")
assert(#zoom_popouts == 1 and zoom_popouts[1].float and zoom_popouts[1].no_initial_focus, "floated Zoom popouts without stealing focus")

local slack_main = matching(window_rules, "name", "slack-main")
local slack_popouts = matching(window_rules, "name", "slack-popouts")
assert(#slack_main == 1 and slack_main[1].match.initial_title == "^Slack$" and slack_main[1].workspace == "1 silent", "scoped Slack workspace routing to main window")
assert(#slack_popouts == 1 and slack_popouts[1].float and slack_popouts[1].no_initial_focus, "let Slack popouts float on active workspace")

assert(#matching(window_rules, "name", "xwayland-border") == 0, "XWayland windows inherit the theme")

local steam = matching(workspace_rules, "workspace", "10")
assert(#steam == 1, "registered one Steam workspace rule")
assert(steam[1].monitor == "DP-1" and steam[1].on_created_empty == "steam", "kept all Steam workspace effects")
assert(#matching(workspace_rules, "workspace", "name:steam") == 0, "removed the named Steam workspace")

local steam_client = matching(window_rules, "class", "^steam$")
assert(#steam_client == 1 and steam_client[1].workspace == "10 silent", "anchored Steam class and routed to workspace 10")
assert(steam_client[1].monitor == "DP-1", "kept Steam on the main monitor")

local steam_game = matching(window_rules, "class", "^steam_app_[0-9]+$")
assert(#steam_game == 1 and steam_game[1].workspace == "10 silent", "routed games to workspace 10")
assert(steam_game[1].fullscreen and steam_game[1].content == "game", "kept fullscreen game behavior")

assert(#matching(workspace_rules, "workspace", "name:discord") == 0, "removed the named Discord workspace")
local discord = matching(window_rules, "class", "^discord$")
assert(#discord == 1 and discord[1].no_initial_focus and discord[1].monitor == nil, "anchored Discord rule without workspace or monitor pinning")

assert(#matching(window_rules, "class", "^outrival-operator$") == 0, "scoped OutRival Operator rule to the outrival device profile")
local outrival_profile = require("device.outrival")
local operator = matching(outrival_profile.window_rules, "class", "^outrival-operator$")
assert(#operator == 1, "registered one OutRival Operator window rule on outrival")
assert(operator[1].float and operator[1].no_initial_focus, "kept Operator floating without initial focus")
assert(
	operator[1].center
		and operator[1].size[1] == "(monitor_w*0.6)"
		and operator[1].size[2] == "(monitor_h*0.7)",
	"kept Operator at its existing 60 by 70 percent size"
)
assert(operator[1].border_size == 2 and operator[1].border_color == "rgb(ff0000)", "gave Operator a red 2px border")
assert(operator[1].no_blur, "disabled blur behind Operator's Wayland surface")
assert(operator[1].focus_on_activate == false, "prevented Operator activation requests from taking focus")
assert(operator[1].suppress_event == "maximize", "suppressed Operator maximize requests")

local quickshell = matching(window_rules, "name", "quickshell-settings")
assert(#quickshell == 1, "registered one Quickshell window rule")
assert(quickshell[1].center and quickshell[1].float, "centered floating Quickshell settings")
assert(quickshell[1].tag == nwg_look[1].tag, "shared utility preset")

local chatgpt_comment = matching(window_rules, "name", "chatgpt-browser-comment")
assert(#chatgpt_comment == 1 and chatgpt_comment[1].no_glow and chatgpt_comment[1].no_wobble, "suppressed glow and wobble on ChatGPT comment overlay")

local codex_pet = matching(window_rules, "name", "codex-pet-overlay")
assert(#codex_pet == 1 and codex_pet[1].no_glow and codex_pet[1].no_wobble, "suppressed glow and wobble on Codex overlay")

local kitty_rule = matching(window_rules, "name", "special-kitty")
local ghostty_rule = matching(window_rules, "name", "special-ghostty")
assert(#kitty_rule == 1 and kitty_rule[1].match.class == "^kitty$", "anchored kitty class regex")
assert(#ghostty_rule == 1 and ghostty_rule[1].match.class == "^com\\.mitchellh\\.ghostty$", "anchored and escaped ghostty class regex")

-- Verify clamped floating sizing across laptop, ultrawide, and vertical displays.
local laptop = { width = 3840, height = 2400, scale = 1.5, transform = 0, x = 0, y = 0, reserved = { 0, 36, 0, 36 } }
local ultrawide = { width = 5120, height = 2160, scale = 1, transform = 0, x = 0, y = 0, reserved = { 0, 36, 0, 36 } }
local vertical = { width = 1920, height = 1080, scale = 1, transform = 1, x = -1080, y = 0, reserved = { 0, 0, 0, 0 } }

local w, h = rules_module.floating_size(laptop, "vault")
assert(w == 1536 and h == 1200, "sized 1Password vault comfortably on laptop")

w, h = rules_module.floating_size(ultrawide, "vault")
assert(w == 1650 and h == 1200, "clamped 1Password vault width on 5K2K ultrawide")

w, h = rules_module.floating_size(vertical, "vault")
assert(w == 972 and h == 1200, "capped 1Password vault to 90% width on vertical display")

w, h = rules_module.floating_size(ultrawide, "utility")
assert(w == 1280 and h == 1050, "clamped utility windows on 5K2K ultrawide")

w, h = rules_module.floating_size(vertical, "utility")
assert(w == 880 and h == 1050, "kept utility windows usable on vertical display")

-- Verify window.open handler resolves preset precedence and bottom-right PiP placement.
assert(event_handlers["window.open"], "registered window.open handler for clamped floating sizing")

local qa_window = {
	floating = true,
	monitor = laptop,
	tags = { "float-size:vault", "float-size:quick_access" },
}
event_handlers["window.open"](qa_window)
assert(#dispatched == 2, "resized and centered Quick Access window")
assert(dispatched[1].kind == "resize" and dispatched[1].spec.x == 972 and dispatched[1].spec.y == 720, "preferred quick_access preset over vault")
assert(dispatched[2].kind == "center" and dispatched[2].spec.window == qa_window, "centered Quick Access window")

local pip_window = {
	floating = true,
	monitor = laptop,
	tags = { "float-size:pip" },
}
event_handlers["window.open"](pip_window)
assert(#dispatched == 4, "resized and positioned PiP window")
assert(dispatched[3].kind == "resize" and dispatched[3].spec.x == 640 and dispatched[3].spec.y == 360, "sized PiP at 16:9 on laptop")
assert(dispatched[4].kind == "move" and dispatched[4].spec.x == 1896 and dispatched[4].spec.y == 1180, "positioned PiP above bottom bar in bottom-right corner")

print("rule tests passed")
