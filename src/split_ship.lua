-- Split screen on the ship: each player has the ship's menus in the view of that player (the Armory, the Encyclopedia,
-- the pause menu, the galaxy map) while the others go on. The ship's state (StateMenu) keeps a stack of open screens;
-- each slot has a stack, and screens, of its own, which stand on the state while that slot's menu runs
-- (src/split_menu.lua).
--
-- What is one for everybody ends split screen while it lasts: the briefing, the loadout, the way into the mission, the
-- end of a war. The news, the hints, the countdown and the planet in orbit are drawn once, over the whole window.
--
-- There is one galaxy map, so one player has it at a time, in the same view: its viewport moves there, the ship's
-- world stays on, and what the game asks about open menus (the countdown waits for the map) sees it.
local scoped = obsidian.module("src/scoped")
local menu = obsidian.module("src/split_menu")
local M = {}

local g = function(name) return rawget(_G, name) end
local split = nil       -- src/split.lua
local world = nil       -- what the ship had before: open, close
local dirty = false     -- a menu opened or closed, so who has the input is due (M.settle)
local later = nil       -- a menu for everybody, which waits until the views are gone

M.MAP = "campaign"
-- The screens a player has alone, by the game's names, and their classes (StateMenu.on_enter).
M.OWN = { main = "MenuScreenMain", armory = "MenuScreenArmory", encyclopedia = "MenuScreenEncyclopedia", how_to_play = "MenuScreenHowToPlay",
	training = "MenuScreenTraining", training_manual = "MenuScreenTrainingManualSeed", provinggrounds = "MenuScreenProvingGrounds",
	multiplayer_back = "MenuScreenMultiplayerBack", multiplayer_offline = "MenuScreenMultiplayerOffline" }

function M.is(state)
	return type(state) == "table" and state.MENU_STATE_INVALID ~= nil and type(state.screens) == "table" and state.campaign_world_proxy ~= nil
end

-- Whether the ship can be split now: no menu over the whole window, and no mission on its way.
function M.ready(state)
	if not M.is(state) or state.active_screens then return false end
	local s = state.menu_state
	return s == state.MENU_STATE_INVALID or s == state.MENU_STATE_COUNTDOWN or s == state.MENU_STATE_HOST_IN_CAMPAIGN
end

-- A slot's menus ----------------------------------------------------------------------------------

local function nothing() end
-- The chat is for everybody: a menu that closes makes it again (StateMenu.pop_menu), so it gets this one to end.
local CHAT = { get_state = nothing, destroy = nothing, update = nothing }
local function no_chat() return CHAT end

-- The ship's world as a slot's menus see it: the galaxy map turns it off, and the others still walk there.
local function world_of(slot, state)
	local real, calls = state.world_proxy, {}
	return setmetatable({ set_active = nothing, is_active = function() return not slot.map end }, { __index = function(_, key)
		local v = real[key]
		if type(v) ~= "function" then return v end
		calls[key] = calls[key] or function(_, ...) return real[key](real, ...) end
		return calls[key]
	end })
end

-- What a slot's menus need on the ship. fade: a FadeManager, as the map fades in and out.
function M.dress(slot, state, fade)
	local m = slot.menus
	fade:set_fade_level(0)
	m.kept = { "active_screens", "already_created_menu_this_frame" }
	m.stand = { text_chat = CHAT, world_proxy = world_of(slot, state), fade_manager = fade }
	m.fade, m.blur = fade, 0
	-- Made as they are opened: most never are. The map is the ship's.
	m.screens = setmetatable({ [M.MAP] = state.screens[M.MAP] }, { __index = function(own, name)
		local class = M.OWN[name]
		if not class then return nil end
		local s = g(class)(state, name == "main" and "menu" or nil)
		rawset(own, name, s)
		return s
	end })
	slot.map = false
end

local function map_slot()
	for _, slot in ipairs(split.active) do if slot.map then return slot end end
	return nil
end

local function has_map(slot)
	for _, s in ipairs(slot.menus and slot.menus.active_screens or {}) do if s.name == M.MAP then return true end end
	return false
end

-- The map's viewport in the view of a slot, or back over the window. The game's template for it wipes the whole
-- picture, so it can only be the first one drawn: in view 1. In another view the map is seen through the template of
-- those views, with the camera and the rest as they are.
local map_was = nil
local function place_map(state, slot)
	local vp = state.campaign_viewport
	local App = g("Application")
	if slot then
		if not map_was then
			map_was = { vp.minimum_aspect, vp.maximum_aspect, vp.layer, vp.viewport }
			vp:limit_aspect_ratio(-1, -1)
			vp:set_layer(state.viewport:get_layer() + slot.k - 1)
			if slot.k > 1 then
				map_was[5] = App.create_viewport(state.campaign_world_proxy:get_world(), split.TEMPLATE)
				vp.viewport = map_was[5]
			end
		end
		split.set_rect(vp, split.rects[slot.k])
	elseif map_was then
		local was = map_was
		map_was = nil
		vp.viewport = was[4]
		if was[5] then App.destroy_viewport(state.campaign_world_proxy:get_world(), was[5]) end
		vp:limit_aspect_ratio(was[1], was[2])
		vp:set_layer(was[3])
		vp:set_rect(0, 0, 1, 1)
	end
end

local function track_map(state, slot)
	local now = has_map(slot)
	if slot.map and not now then place_map(state, nil) end
	slot.map = now
end

-- A slot closes, with the map open or not.
function M.leave(slot, state)
	if slot.map then place_map(state, nil) end
	slot.map = false
end

-- Who has the input after a menu opened or closed: the game's own code gives or takes it for everybody. The news
-- and the planet in orbit hide while a menu is open, as with one player.
function M.settle(state)
	dirty = false
	local EA, U, IC = g("EntityAux"), g("Unit"), g("InputComponent")
	local any, kbm = false, g("KEYBOARD_MOUSE_PAD_NUMBER")
	for _, slot in ipairs(split.active) do
		if slot.menu then
			any = true
			menu.refocus(slot, state)
		else
			local go = slot.record and slot.record.player_go
			local unit = go and go:exists() and go:get("avatar_unit")
			if unit and U.alive(unit) and EA.has_component_master(unit, "input") then EA.queue_command_master(unit, "input", "has_focus", true) end
			if slot.pad == kbm then
				local im, user = g("InputManager"), g("KEYBOARD_MOUSE_USER_NAME")
				im:release_focus(user, state.menu_input_interface_name_keyboard_mouse)
				im:take_focus(user, IC.INPUT_INTERFACE_NAME_KEYBOARD_MOUSE)
				local cursors = g("CursorManager")
				cursors:set_cursor("hud/cursors/game")
				cursors:set_show_cursor(false)
				cursors:set_clip_cursor(true)
			elseif slot.pad ~= nil then
				local pads = g("PadManager")
				pads:release_focus(state.menu_input_interface_name, slot.pad)
				pads:take_focus(IC.INPUT_INTERFACE_NAME, slot.pad)
			end
		end
	end
	for _, name in ipairs({ "menu_space_manager", "galactic_event_manager" }) do
		local manager = state[name]
		if manager then if any then manager:hide() else manager:show() end end
	end
	M.any = any
	-- What it drew stays until it is turned off.
	local news = world and world.own_news
	if any and news and news:is_enabled() then news:disable() end
end

-- Runs a call of the game about a slot's menus, for that slot.
local function for_slot(slot, state, fn, ...)
	local r = scoped.pack(pcall(menu.with, slot, state, fn, ...))
	track_map(state, slot)
	if not r[1] then error(r[2], 0) end
	return unpack(r, 2, r.n)
end

-- The middle of StateMenu.update for one slot.
local function run_menu(slot, state, dt, input)
	local m = slot.menus
	m.already_created_menu_this_frame = nil
	menu.tell_players(m, state)
	if slot.menu then
		if slot.map then place_map(state, slot) end
		if menu.fit and not slot.map then menu.fit(m, slot.overlay) end
		for_slot(slot, state, function()
			local list = state.active_screens
			local top = list and list[#list]
			if not top then return end
			top.gui_manager = top.name == M.MAP and state.campaign_gui_manager or state.gui_manager
			top:handle_input(input)
			list = state.active_screens
			if list and list[#list] == top then top:update(dt, 300) end
		end)
	end
	m.fade:update(dt, m.gui_manager)
	m.blur = math.max(0, math.min(1, m.blur + (slot.menu and dt or -dt) * 4))
end

local warned = {}
function M.update(state, dt, input)
	for _, slot in ipairs(split.active) do
		if slot.menus and slot.menus.stand then
			local ok, err = pcall(run_menu, slot, state, dt, input)
			if not ok and not warned[slot.k] then
				warned[slot.k] = true
				obsidian.log("Eyes of Liberty: ship menu of view " .. slot.k .. ": " .. tostring(err))
			end
		end
	end
	if later then split.close_menus(split.active, state) return end
	if dirty then M.settle(state) end
end

function M.waits() return later ~= nil end

-- After split screen ended: the menu that waited for it. True when there was one.
function M.show_waiting(state)
	local call = later
	later = nil
	if call then state:show_menu(call[1], call[2]) end
	return call ~= nil
end

-- The blur behind an open menu, in the view of that menu only. The views are seen through one shading environment, and
-- each gives it these values as it is drawn.
local OWN_LOOK = { "dof_amount", "dof_near_setting", "dof_far_setting" }
function M.look(state)
	local one = state.viewport
	one:set_shading_environment_variable("dof_amount", "scalar", 0)
	for k = #split.active, 1, -1 do
		local slot = split.active[k]
		local m, vp = slot.menus, k == 1 and one or slot.view
		if m and vp then
			if k > 1 then
				m.values, m.types = m.values or {}, m.types or {}
				for name in pairs(m.values) do m.values[name], m.types[name] = nil, nil end
				for name, v in pairs(one.variable_values) do m.values[name], m.types[name] = v, one.value_types[name] end
				vp.variable_values, vp.value_types = m.values, m.types
			end
			local menus = slot.overlay
			for i = 2, 3 do
				local name = OWN_LOOK[i]
				local v = menus.variable_values and menus.variable_values[name]
				vp.variable_values[name], vp.value_types[name] = v, v and menus.value_types[name] or nil
			end
			vp.variable_values.dof_amount, vp.value_types.dof_amount = m.blur, "scalar"
			-- The map covers the view.
			vp:set_active(not slot.map)
		end
	end
end

-- What is drawn once ------------------------------------------------------------------------------

-- whole: the layer over the window (src/split_hud.lua), on_world: runs a function whose HdGuis go to another world.
function M.open(state, whole, on_world, name)
	world = { gui = state.gui_manager, news = state.news_scroller }
	state.gui_manager = whole.gui_manager
	state.menu_space_manager.gui_manager, state.galactic_event_manager.gui_manager = whole.gui_manager, whole.gui_manager
	if world.news then
		world.news:disable()
		local ok, news = pcall(on_world, name, g("NewsScroller"), 850)
		if ok then
			-- It is made again whenever the window changes, and the game turns it on each frame.
			local again, on = news.init, news.enable
			news.init = function(self, ...) return on_world(name, again, self, ...) end
			news.enable = function(self, ...) if not M.any then return on(self, ...) end end
			world.own_news, state.news_scroller = news, news
		end
	end
	dirty, later, M.any = false, nil, false
end

-- After the slots are closed.
function M.close(state)
	local had = world
	world = nil
	place_map(state, nil)
	if not had then return end
	state.gui_manager = had.gui
	if state.menu_space_manager then state.menu_space_manager.gui_manager = had.gui state.menu_space_manager:show() end
	if state.galactic_event_manager then state.galactic_event_manager.gui_manager = had.gui state.galactic_event_manager:show() end
	if had.own_news then
		if state.news_scroller == had.own_news then state.news_scroller = had.news end
		pcall(had.own_news.destroy, had.own_news)
	end
	if state.viewport then
		pcall(function()
			state.viewport:set_active(true)
			for _, name in ipairs({ "dof_near_setting", "dof_far_setting" }) do state.viewport:remove_shading_environment_variable(name) end
		end)
	end
end

-- The previews ------------------------------------------------------------------------------------

-- The Helldiver of the Armory is drawn into one picture as large as the window, which the menu then cuts a part
-- of. Two menus take a part each: x, y, w, h of it for view k of n, from the parts the game chose.
function M.tile(k, n, x, y, w, h)
	local tw, th = 0.5, n > 2 and 0.5 or 1
	local s = math.min(1, tw / (x + w), th / (y + h))
	return ((k - 1) % 2) * tw + x * s, math.floor((k - 1) / 2) * th + y * s, w * s, h * s
end

-- Hooks -------------------------------------------------------------------------------------------

function M.start(env, of)
	split = of
	local V = env.VIEW
	local function mine(state) return split.on and state == split.state and M.is(state) end

	obsidian.hook("StateMenu", "show_menu", function(original, self, name, params, ...)
		if not mine(self) then return original(self, name, params, ...) end
		if menu.inside then
			dirty = true
			if name ~= M.MAP and not M.OWN[name] then later = { name, params } return end
			return scoped.swap(_G, "TextChat", no_chat, original, self, name, params, ...)
		end
		local slot = type(params) == "table" and split.slot_of_pad(params.user_pad_number)
		if not slot or not (name == M.MAP or M.OWN[name]) then
			if split.close_menus(split.active, self) then later = { name, params } return end
			split.stop(true)
			return original(self, name, params, ...)
		end
		if name == M.MAP then
			if map_slot() then return end
			slot.map = true
			local T, ship = g("TimpaniWorld"), self.timpani_world
			local pause = T.pause_all
			-- The others still hear the ship.
			for_slot(slot, self, scoped.swap, T, "pause_all", function(w, ...) if w ~= ship then return pause(w, ...) end end, original, self, name, params, ...)
			if slot.map then place_map(self, slot) end
		else
			for_slot(slot, self, original, self, name, params, ...)
		end
		M.settle(self)
	end, V)

	obsidian.hook("StateMenu", "pop_menu", function(original, self, all, ...)
		if not mine(self) then return original(self, all, ...) end
		if menu.inside then
			dirty = true
			return scoped.swap(_G, "TextChat", no_chat, original, self, all, ...)
		end
		if all then
			later = nil
			if split.close_menus(split.active, self) then return M.settle(self) end
			split.stop(true)
			return original(self, all, ...)
		end
		for _, slot in ipairs(split.active) do
			if slot.menu then for_slot(slot, self, scoped.swap, _G, "TextChat", no_chat, original, self, all, ...) end
		end
		M.settle(self)
	end, V)

	-- The map of a slot, where the game looks for it.
	local function with_map(original, self, ...)
		local slot = mine(self) and not menu.inside and rawget(self, "active_screens") == nil and map_slot()
		if not slot then return original(self, ...) end
		local list = slot.menus.active_screens
		self.active_screens = list
		local r = scoped.pack(pcall(original, self, ...))
		if rawget(self, "active_screens") == list then self.active_screens = nil end
		if not r[1] then error(r[2], 0) end
		return unpack(r, 2, r.n)
	end
	for _, name in ipairs({ "update_host", "update_client", "is_campaign_menu_active", "is_menu_active", "campaign_status_changed" }) do
		obsidian.hook("StateMenu", name, with_map, V)
	end

	-- The news and the line over them hide while a menu is open.
	obsidian.hook("StateMenu", "draw_overlay", function(original, self, dt, ...)
		if mine(self) and M.any then return self.hint_manager:update(dt, self.gui_manager, 860) end
		return original(self, dt, ...)
	end, V)

	obsidian.hook("PreviewWindow", "init", function(original, self, name, ...)
		local slot = split.on and menu.inside
		if not slot or not slot.menus.stand then return original(self, name, ...) end
		self.eol_slot = slot
		return original(self, slot.k > 1 and name .. "_eol" .. slot.k or name, ...)
	end, V)
	obsidian.hook("PreviewWindow", "update_dimensions", function(original, self, ...)
		original(self, ...)
		local slot, n = rawget(self, "eol_slot"), #split.active
		if not slot or not slot.on or n < 2 then return end
		self.norm_x, self.norm_y, self.norm_width, self.norm_height = M.tile(slot.k, n, self.norm_x, self.norm_y, self.norm_width, self.norm_height)
		self.viewport_proxy:set_rect(self.norm_x, self.norm_y, self.norm_width, self.norm_height)
	end, V)
end

return M
