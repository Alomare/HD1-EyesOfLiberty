-- Eyes of Liberty: a third person camera built on Obsidian hooks. Formerly Unleashed Camera (id
-- alomare.unleashedcamera, 0.8.0 to 0.9.1) and before that Integrated Third Person (id
-- alomare.integratedthirdperson, up to 0.7.0). Obsidian doesn't update a mod to another id, so an old
-- one stays installed beside this one until the player removes it; while one is loaded, this one stays
-- off (env.off), as both would hook the same game functions.
-- Based on Third Person Camera (HD2 Style) by yukiorsrs, used with permission.
--
-- The mod is split into parts (obsidian.json "parts"):
--   view             client: the third person camera, aim, crosshair, view distance, sky, fog, depth
--                    of field, enemy indicators, compass, pings
--   weapon_range     session (Ballistics revamp): every weapon reaches as far as the farthest one, and
--                    bullets lose damage past their weapon's own range
--   enemy_detection  session: enemies notice the squad from farther away
--   free_movement    session: the Helldiver can leave the shared top-down screen
--   throw_range      session: grenades and stratagem balls fly twice as far
--   ship_strikes     session: Hellpods and orbital shells come down from the ship in the sky
-- Every hook, frame function and key is registered with the options of the part it belongs to ({ part = "..." }),
-- so a lobby that isn't cleared switches only the session parts off. A loader without parts ignores
-- the extra argument and gates everything, the safe fallback.

local api = obsidian.import("obsidian.api")
local config = obsidian.module("src/config")

local VIEW = { part = "view" }
local KEY_VIEW = { part = "view", always = true }

-- Shared between the modules. camera.lua and aim.lua write it, the others read it.
local state = {
	active = false,     -- third person is steering the view this frame
	vehicle = false,    -- the player sits in a vehicle or a turret
	aiming = false,     -- the aim button is held
	firing = false,     -- fire or a throw is held
	crosshair = nil,    -- { x, y } in pixels from the bottom left, where shots go (where the weapon points)
	centre = nil,       -- { x, y } the middle of the view, where the camera looks
	aim_point = nil,    -- { x, y, z } the crosshair is on (src/aim.lua), and aim_unit, the unit there
	claimed_by = nil,   -- id of a mod that draws the crosshair instead of this one
	sprint_fade = 1,    -- 1, down to 0 while sprinting: the crosshair fades out
}

local env = {
	api = api,
	config = config,
	state = state,
	VIEW = VIEW,
	KEY_VIEW = KEY_VIEW,
	part = function(id) return { part = id } end,
	log = function(...) obsidian.log(...) end,
	parts = obsidian.capabilities and obsidian.capabilities.parts or false,
	-- Filled by src/camera.lua: fn(view, camera_manager, dt) after each frame's pose, fn(camera_manager)
	-- when the view goes back to the top-down camera, and the pose itself while third person is on.
	-- true while an old id of this mod is loaded too: everything stays off.
	off = false,
	on_pose = {},
	on_release = {},
	view = nil,
}

config.start(env)

local started = {}
for _, name in ipairs({ "src/art", "src/camera", "src/drawcam", "src/aim", "src/body", "src/aimpose", "src/loose", "src/carried", "src/crosshair", "src/view", "src/ship", "src/eagle", "src/radar", "src/hits", "src/hurt", "src/look", "src/edge", "src/beacon", "src/compass", "src/ping", "src/arc", "src/ammobar", "src/alarm", "src/kick", "src/session", "src/strikes", "src/split", "src/viewmodel", "src/fpscope" }) do
	local ok, err = pcall(function()
		local m = obsidian.module(name)
		if m and m.start then m.start(env) end
		started[name] = m
	end)
	if not ok then obsidian.log("Eyes of Liberty: " .. name .. " did not start: " .. tostring(err)) end
end

-- An old id of this mod, loaded beside it: this one steps aside and says so once. Asked after every
-- mod has started, whichever loaded first.
local OLD_IDS = {
	{ id = "alomare.unleashedcamera", name = "Unleashed Camera" },
	{ id = "alomare.integratedthirdperson", name = "Integrated Third Person" },
}
local function old_one()
	for _, old in ipairs(OLD_IDS) do
		local ok, mod = pcall(obsidian.import, old.id)
		if ok and type(mod) == "table" then
			env.off = true
			obsidian.log("Eyes of Liberty: " .. old.name .. " is loaded too; staying off until it is removed")
			obsidian.toast("Eyes of Liberty stays off: " .. old.name .. ", the old version, is still installed. Remove it in Obsidian.", 10)
			return
		end
	end
end
if type(obsidian.after_startup) == "function" then obsidian.after_startup(old_one) else old_one() end

-- What other mods get from obsidian.import("alomare.eyesofliberty").
local export = { version = obsidian.version or "1.0.1" }
local NO_API = {}
-- Whether the HUD shows (src/compass.lua). Looked up here, while the mod loads: export.crosshair runs in
-- the frame of the mod that calls it, where obsidian.module may look in that mod; the error there lost the
-- crosshair of Custom Crosshair altogether (1.2.4 test build 1203-2118).
local compass_shown = started["src/compass"] and started["src/compass"].shown
local function covered(a) return compass_shown == nil or compass_shown(a) end

local shared = obsidian.module("src/slot").shared
local split = obsidian.module("src/split")

-- Where shots go on screen while third person steers the view: { x, y, aiming, firing, vehicle }, in
-- pixels from the bottom left (the coordinates of obsidian.ui.canvas). aiming: the aim button is held;
-- firing (since 0.4.2): fire or a throw is held, which also brings up the aiming cursor of the game in
-- the top-down view. fade (since 0.6.0): from 1 down to 0 as the Helldiver sprints; a crosshair drawn
-- there fades with it. armed (since 0.14.0): false while the Helldiver can't shoot (dead, in the
-- Hellpod, putting in a stratagem, on the map, the death cam); a crosshair drawn there
-- hides then. In a vehicle (since 1.1.0): the driver of a vehicle with no gun at the seat never
-- reports aiming or firing, and a seat with a gun always reports aiming (since 1.3.0; before, it was armed
-- only while firing). Since 1.2.4 also
-- not armed while the game is paused or a menu covers the HUD: Custom Crosshair drew over the pause
-- menu, as the game's menu cursor it waits for never shows in third person.
-- nil while the top-down camera is on.
local function spot_of(state, covered, api)
	if not state.active or not state.crosshair then return nil end
	local aiming, firing, armed = state.aiming, state.firing, state.armed ~= false
	if armed then
		local ok, shown = pcall(covered, api or NO_API)
		if ok and not shown then armed = false end
	end
	if state.vehicle then
		if state.seat_armed == false then aiming, firing = false, false
		else aiming = true end
	end
	return { x = state.crosshair.x, y = state.crosshair.y, aiming = aiming, firing = firing,
		vehicle = state.vehicle, fade = state.sprint_fade or 1, armed = armed }
end
function export.crosshair() return spot_of(state, covered, env.api) end

-- The same for every view on screen (since 1.3.0): a list with what export.crosshair answers for each, and with
-- it unit, the Helldiver of the view (nil without split screen: this player's), camera, the camera of the
-- view, height, its height in pixels, and scale, the size of the marks in the view (1 for the size alone). Without split screen, one entry. nil while the top-down camera is on.
function export.crosshairs()
	if not split.on then
		local spot = export.crosshair()
		return spot and { spot } or nil
	end
	local out = {}
	for k, s in ipairs(split.active) do
		local e = k == 1 and env or s.env
		local shown = covered
		if k > 1 then shown = s.modules["src/compass"] and s.modules["src/compass"].shown or shown end
		local spot = e and spot_of(e.state, shown, e.api)
		if spot then
			spot.view, spot.unit, spot.scale = k, s.unit, s.small or 1
			local vp = s.cm and s.cm.viewport
			if vp then
				local _, h = vp:window()
				spot.camera, spot.height = vp:get_camera(), h
			end
			out[#out + 1] = spot
		end
	end
	return out
end

-- Another mod draws the crosshair from now on (Custom Crosshair does this). Eyes of Liberty
-- stops drawing the game's crosshair at the middle of the view. every_view (since 1.3.0): the mod draws the
-- crosshairs of all the views of split screen (export.crosshairs), not only the first. Answers true.
function export.claim_crosshair(mod_id, every_view)
	state.claimed_by = mod_id or obsidian.caller and obsidian.caller() or "unknown"
	if every_view then shared.claimed_by = state.claimed_by end
	return true
end

-- true while the mod steers the view.
function export.active()
	return state.active
end

-- The camera mode (since 0.6.0): "default" (the game's top-down camera), "third" or "first" (since 1.4.0).
function export.mode()
	local camera = env.camera
	return camera and camera.mode or "default"
end

-- The shoulder the camera sits over while third person steers the view: 1 right, -1 left, nil in the
-- top-down view. During a swap, the shoulder the camera is moving to. In a vehicle, 0 while the camera
-- sits in the middle.
function export.shoulder()
	if not state.active then return nil end
	local camera = env.camera
	if state.vehicle and camera and camera.ride and camera.ride.kind then return camera.ride.side end
	local side = camera and camera.view and camera.view.side
	return side == -1 and -1 or 1
end

-- Holds the view of a Helldiver of this computer still (since 1.3.0), for a mod with a menu the mouse or the right
-- stick points at. Without a unit the view turns again.
function export.hold_view(unit)
	shared.view_held = unit
end

-- Where the view of a Helldiver of this computer is on screen in split screen (since 1.3.0): x, y, width and height in
-- pixels, from the bottom left. nil without split screen, or when the unit has no view.
function export.view_of(unit)
	if not split.on or unit == nil then return nil end
	for _, s in ipairs(split.active) do
		if s.unit == unit and s.cm and s.cm.viewport then
			local w, h, x, y = s.cm.viewport:window()
			return x, y, w, h
		end
	end
	return nil
end

-- Whether the ammo bar (since 0.14.0) shows in place of an ammo circle now: the option is on and third
-- person steers the view on foot. Better HUD hides its ammo circle while this is true.
function export.ammo_bar()
	local bar = started["src/ammobar"]
	return bar ~= nil and bar.wanted(env) == true
end

return export
