-- Option values for the modules. Starts from what the player set in Obsidian, and follows the rows
-- of the in-game settings page (Obsidian API mod_settings, bound to the obsidian.json options), so a
-- change in the pause menu applies at once.
local M = {}

local values = {}
local listeners = {}

local function set(id, value)
	if values[id] == value then return end
	values[id] = value
	for _, fn in ipairs(listeners[id] or {}) do pcall(fn, value) end
end

function M.get(id)
	local v = values[id]
	if v == nil then v = obsidian.settings.get(id) end
	return v
end

-- Calls fn(value) whenever the option changes in game.
function M.on_change(id, fn)
	listeners[id] = listeners[id] or {}
	table.insert(listeners[id], fn)
end

M.set = set

-- Rows of the in-game page, in the order and groups of obsidian.json (tests/test_settings.lua keeps
-- the two in step): every option that applies at once. The Sky option needs a deploy, and the session
-- features switch parts of the mod on and off, which needs one too, so those stay in Obsidian only.
-- Rows sit in groups, but labels still name what they belong to ("Ammo bar scale", not "Scale").

-- The groups of rows, each a row of the page that opens its own (Obsidian API 1.58.0 on; the rows go
-- on the page itself before that).
local GROUPS = {
	{ id = "camera" },
	{ id = "first" },
	{ id = "events" },
	{ id = "shake" },
	{ id = "vehicles" },
	{ id = "aim" },
	{ id = "ammo" },
	{ id = "navigation" },
	{ id = "indicators" },
	{ id = "damage" },
	{ id = "picture" },
	{ id = "split" },
}
M.GROUPS = GROUPS

local ROWS = {
	{ kind = "choice", id = "camera_mode", group = "camera",
		choices = { { id = "default" }, { id = "third" }, { id = "first" } } },
	{ kind = "number", id = "look_speed", group = "camera", min = 0.1, max = 3, step = 0.05 },
	{ kind = "toggle", id = "invert_y", group = "camera" },
	{ kind = "choice", id = "shoulder", group = "camera",
		choices = { { id = "right" }, { id = "left" } } },
	{ kind = "number", id = "foot_distance", group = "camera", min = 1, max = 10, step = 0.5 },
	{ kind = "number", id = "side_distance", group = "camera", min = 0, max = 2, step = 0.05 },
	{ kind = "toggle", id = "hide_stowed_support", group = "camera" },
	{ kind = "toggle", id = "scroll_distance", group = "camera" },
	{ kind = "number", id = "foot_fov", group = "camera", min = 40, max = 110, step = 1 },
	{ kind = "number", id = "camera_height", group = "camera", min = -1, max = 1.5, step = 0.1 },
	{ kind = "number", id = "ship_distance", group = "camera", min = 0.5, max = 10, step = 0.5 },
	{ kind = "number", id = "first_person_fov", group = "first", min = 45, max = 100, step = 1 },
	{ kind = "toggle", id = "first_person_arms", group = "first" },
	{ kind = "number", id = "first_person_weapon_size", group = "first", min = 0.7, max = 1.3, step = 0.05 },
	{ kind = "toggle", id = "first_person_sights", group = "first" },
	{ kind = "toggle", id = "first_person_scopes", group = "first" },
	{ kind = "number", id = "first_person_head_bob", group = "first", min = 0, max = 2, step = 0.1 },
	{ kind = "number", id = "first_person_weapon_bob", group = "first", min = 0, max = 2, step = 0.1 },
	{ kind = "number", id = "first_person_weapon_sway", group = "first", min = 0, max = 2, step = 0.1 },
	{ kind = "number", id = "first_person_recoil", group = "first", min = 0, max = 2, step = 0.1 },
	{ kind = "choice", id = "first_person_shake", group = "first",
		choices = { { id = "off" }, { id = "weak" }, { id = "medium" }, { id = "strong" } } },
	{ kind = "number", id = "first_person_height", group = "first", min = -0.3, max = 0.6, step = 0.01 },
	{ kind = "number", id = "first_person_forward", group = "first", min = -0.2, max = 0.8, step = 0.01 },
	{ kind = "number", id = "first_person_side", group = "first", min = -0.5, max = 0.5, step = 0.01 },
	{ kind = "toggle", id = "hellpod_camera", group = "events" },
	{ kind = "toggle", id = "dive_camera", group = "events" },
	{ kind = "toggle", id = "downed_camera", group = "events" },
	{ kind = "toggle", id = "death_cam", group = "events" },
	{ kind = "toggle", id = "extraction_camera", group = "events" },
	{ kind = "choice", id = "camera_shake", group = "shake",
		choices = { { id = "off" }, { id = "weak" }, { id = "medium" }, { id = "strong" } } },
	{ kind = "toggle", id = "explosion_kick", group = "shake" },
	{ kind = "number", id = "vehicle_distance", group = "vehicles", min = 3, max = 20, step = 0.5 },
	{ kind = "number", id = "vehicle_fov", group = "vehicles", min = 40, max = 120, step = 1 },
	{ kind = "toggle", id = "throw_arc", group = "aim" },
	{ kind = "toggle", id = "weapon_ergonomics", group = "aim" },
	{ kind = "toggle", id = "aim_pose", group = "aim" },
	{ kind = "toggle", id = "ammo_bar", group = "ammo" },
	{ kind = "choice", id = "ammo_bar_position", group = "ammo",
		choices = { { id = "top" }, { id = "bottom" }, { id = "oppose" }, { id = "same" } } },
	{ kind = "toggle", id = "ammo_bar_curved", group = "ammo" },
	{ kind = "number", id = "ammo_bar_scale", group = "ammo", min = 0.5, max = 2, step = 0.1 },
	{ kind = "number", id = "ammo_bar_length", group = "ammo", min = 0.5, max = 2, step = 0.1 },
	{ kind = "toggle", id = "compass", group = "navigation" },
	{ kind = "choice", id = "compass_width", group = "navigation",
		choices = { { id = "short" }, { id = "medium" }, { id = "wide" } } },
	{ kind = "number", id = "compass_opacity", group = "navigation", min = 0, max = 1, step = 0.1 },
	{ kind = "toggle", id = "compass_angle", group = "navigation" },
	{ kind = "toggle", id = "pings", group = "navigation" },
	{ kind = "choice", id = "ping_pad", group = "navigation",
		choices = { { id = "d_down" }, { id = "d_left" }, { id = "d_right" }, { id = "d_up" }, { id = "right_thumb" }, { id = "off" } } },
	{ kind = "toggle", id = "radar", group = "indicators" },
	{ kind = "number", id = "radar_range", group = "indicators", min = 5, max = 40, step = 2.5 },
	{ kind = "toggle", id = "edge_markers", group = "indicators" },
	{ kind = "toggle", id = "beacon_icon", group = "indicators" },
	{ kind = "toggle", id = "names_above", group = "indicators" },
	{ kind = "toggle", id = "hud_on_map", group = "indicators" },
	{ kind = "toggle", id = "hit_indicators", group = "damage" },
	{ kind = "toggle", id = "hurt_feedback", group = "damage" },
	{ kind = "toggle", id = "alarm_effect", group = "damage" },
	{ kind = "number", id = "reduce_fog", group = "picture", min = 0, max = 1, step = 0.1 },
	{ kind = "choice", id = "depth_of_field", group = "picture",
		choices = { { id = "game" }, { id = "helldiver" }, { id = "off" } } },
	{ kind = "toggle", id = "far_view", group = "picture" },
	{ kind = "toggle", id = "sky_ship", group = "picture" },
	{ kind = "toggle", id = "eagle_flybys", group = "picture" },
	{ kind = "toggle", id = "split_screen", group = "split" },
	{ kind = "choice", id = "split_two", group = "split",
		choices = { { id = "side" }, { id = "stacked" } } },
	{ kind = "choice", id = "split_three", group = "split",
		choices = { { id = "top" }, { id = "bottom" } } },
	{ kind = "choice", id = "split_four", group = "split",
		choices = { { id = "grid" }, { id = "columns" } } },
	{ kind = "number", id = "split_gap", group = "split", min = 0, max = 40, step = 2 },
}

-- The words of each row and group (src/words.lua), in every language of the game the mod has.
local words = obsidian.module("src/words")
for _, group in ipairs(GROUPS) do group.label = words.groups[group.id] end
for _, row in ipairs(ROWS) do
	local w = words.rows[row.id]
	row.label, row.info = w.label, w.info
	for _, c in ipairs(row.choices or {}) do c.label = w.choices[c.id] end
end

M.ROWS = ROWS

-- The words a number row shows.
function M.number_text(v)
	return string.format("%g", v)
end

function M.start(env)
	local api = env.api
	if not (api and api.mod_settings and api.mod_settings.BINDS) then return end
	local page = api.mod_settings.page("Eyes of Liberty")
	local groups = {}
	if type(page.group) == "function" then
		for _, g in ipairs(GROUPS) do groups[g.id] = page:group(g.label) end
	end
	for _, row in ipairs(ROWS) do
		local into = groups[row.group] or page
		local start = into[row.kind](into, row.id, {
			option = true,
			label = row.label,
			info = row.info,
			min = row.min, max = row.max, step = row.step,
			choices = row.choices,
			default = obsidian.settings.get(row.id),
			format = row.kind == "number" and M.number_text or nil,
			on_change = function(v) set(row.id, v) end,
		})
		if start ~= nil then values[row.id] = start end
	end
end

return M
