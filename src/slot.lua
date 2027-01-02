-- One player of this computer. Split screen (src/split.lua) gives each local player a view, and with it
-- a copy of the modules that hold what one player sees: the camera, the aim, the crosshair, the HUD
-- marks. Each of those modules starts with
--
--   local slot = obsidian.module("src/slot")
--   local obsidian, g = slot.obsidian, slot.g
--
-- The mod's modules, as main.lua loads them, are slot 1: the main player, and the only player of a
-- computer with one. slot.new(k) makes the slot of another player, whose load(name) answers a copy of
-- the module that sees that slot instead.
--
-- Fields of a slot:
--   k        1 for the main player, then 2 to 4
--   on       split screen runs and this slot has a player
--   mouse    false when another slot has the mouse and keyboard, or this one plays with a controller
--   pad      the pad number of the player while split screen is on
--   cm       what g("CameraManager") answers: the game's with this slot's viewport
--   world    the overlay world of the slot's HUD, which src/art.lua draws in; nil draws in the level
--   far      how much farther the camera sits, as a multiple of its distance (nil for as it is)
--   small    the size of the marks and the HUD in this view, as a share of the size alone (nil for 1)
--   menu     true while this player has a menu open
--   hud      the slot's Hud, the only one the slot's Hud hooks run for
--   shared   one table for all slots: pings (a counter), ping_to (who hears of a local ping), view_held (the Helldiver whose view another mod holds still), keyboard
--            (the slot with the mouse and keyboard), slots (the slots in use, by view), whole (the overlay world over the whole window),
--            claimed_by (id of a mod that draws the crosshair of every view)
local M = {}

local base = obsidian
local PREFIX = "obsidian/mods/alomare.eyesofliberty/"

-- The modules a slot has a copy of. Everything else is one for the whole mod.
M.PER_PLAYER = {
	"src/frustum", "src/shake", "src/deathcam", "src/kick", "src/art", "src/camera", "src/drawcam", "src/aim", "src/body",
	"src/aimpose", "src/loose", "src/crosshair", "src/radar", "src/hits", "src/hurt", "src/edge", "src/beacon", "src/compass",
	"src/ping", "src/arc", "src/ammobar", "src/alarm",
}
local per_player = {}
for _, name in ipairs(M.PER_PLAYER) do per_player[name] = true end

local MENU = { screen = "menu" }

-- What a hook of this slot runs under: a hook on the HUD runs for the slot's own Hud only.
local function hud_only(slot, target, fn)
	if target ~= "Hud" then return fn end
	return function(original, self, ...)
		if slot.on and slot.hud ~= nil and self ~= slot.hud then return original(self, ...) end
		return fn(original, self, ...)
	end
end

-- obsidian.ui as a slot sees it: a menu of this player counts as the screen shown, one of another
-- player doesn't. A copy's canvases have names of their own.
local function ui_of(slot)
	local current, current_of = nil, nil
	return setmetatable({}, { __index = function(_, key)
		local ui = base.ui
		local real = type(ui) == "table" and ui[key] or nil
		if key == "current" and type(real) == "function" then
			if current_of ~= real then
				current_of = real
				current = function(...)
					if slot.on then return slot.menu and MENU or nil end
					return real(...)
				end
			end
			return current
		elseif key == "canvas" and type(real) == "function" and slot.k > 1 then
			return function(id, ...) return real(id .. slot.k, ...) end
		end
		return real
	end })
end

local function getter(slot)
	return function(name)
		if name == "CameraManager" and slot.cm then return slot.cm end
		return rawget(_G, name)
	end
end

-- Slot 1 -------------------------------------------------------------------------------------------

M.k = 1
M.keys = {}
M.shared = { pings = 0, ping_to = {} }
M.g = getter(M)

-- Whose controller pressed a button this frame, in split screen: the loader says only that one did. nil
-- when none of them did.
function M.pad_slot()
	local pads = rawget(_G, "PadManager")
	for _, slot in ipairs(M.shared.slots or {}) do
		if slot.on and slot.pad ~= nil and slot.pad ~= rawget(_G, "KEYBOARD_MOUSE_PAD_NUMBER") then
			local ok, pressed = pcall(function()
				local pad = pads:get_pad(slot.pad)
				return pad and pad.any_pressed()
			end)
			if ok and pressed then return slot end
		end
	end
	return nil
end

local own = {
	hook = function(target, method, fn, opts) return base.hook(target, method, hud_only(M, target, fn), opts) end,
	-- A key works for the player with the mouse and keyboard: another slot's while split screen gives it
	-- the keyboard. The view key changes the camera for everybody.
	keybind = function(id, fn, opts)
		M.keys[id] = fn
		return base.keybind(id, function(device, ...)
			local to = M.shared.keyboard
			if device == "pad" then to = M.pad_slot() end
			local theirs = id ~= "toggle_view" and to and to.keys[id]
			if theirs then return theirs(device, ...) end
			return fn(device, ...)
		end, opts)
	end,
}
local ui = ui_of(M)
M.obsidian = setmetatable({}, { __index = function(_, key)
	if key == "ui" then return type(base.ui) == "table" and ui or base.ui end
	return own[key] or base[key]
end })

-- The other slots ----------------------------------------------------------------------------------

function M.new(k)
	local slot = { k = k, on = false, keys = {}, frames = {}, part_frames = {}, shared = M.shared, modules = {} }
	slot.g = getter(slot)

	-- The copy of a module for this slot, loaded once: the loader's require runs the file again while its
	-- place in package.loaded is empty, with this slot in the place of "src/slot".
	function slot.load(name)
		local have = slot.modules[name]
		if have ~= nil then return have end
		if not per_player[name] then return base.module(name) end
		local loaded = package.loaded
		local at, key = PREFIX .. "src/slot", PREFIX .. name
		local was_slot, was = loaded[at], loaded[key]
		loaded[at], loaded[key] = slot, nil
		local ok, m = pcall(base.module, name)
		loaded[at], loaded[key] = was_slot, was
		if not ok then error(m, 0) end
		slot.modules[name] = m
		return m
	end

	local shim = {
		module = function(name)
			if name == "src/slot" then return slot end
			return slot.load(name)
		end,
		hook = function(target, method, fn, opts)
			-- src/split.lua runs these two for each slot in its own order.
			if (target == "CameraManager" and method == "update") or (target == "Hud" and method == "update") then return end
			local run = hud_only(slot, target, fn)
			return base.hook(target, method, function(original, ...)
				if not slot.on then return original(...) end
				return run(original, ...)
			end, opts)
		end,
		on_frame = function(fn, opts)
			local part = type(opts) == "table" and opts.part or "view"
			local list = part == "view" and slot.frames or slot.part_frames
			list[#list + 1] = fn
		end,
		keybind = function(id, fn) slot.keys[id] = fn end,
	}
	local slot_ui = ui_of(slot)
	slot.obsidian = setmetatable({}, { __index = function(_, key)
		if key == "ui" then return type(base.ui) == "table" and slot_ui or base.ui end
		return shim[key] or base[key]
	end })
	return slot
end

return M
