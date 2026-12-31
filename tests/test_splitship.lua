-- Split screen on the ship: when it runs, whose menu a call reaches, and what comes back after.
local function ship() return obsidian.module("src/split_ship") end
local function menu() return obsidian.module("src/split_menu") end
local E = dofile("tests/engine.lua")

local GLOBALS = { "PadManager", "InputManager", "InputUtility", "GameSettings", "KEYBOARD_MOUSE_USER_NAME", "TextChat", "TimpaniWorld", "MenuScreenArmory",
	"MenuScreenMain", "MenuScreenEncyclopedia" }

local function screen(name)
	return function(state)
		local s = { name = name, parent = state, entered = 0, updated = 0 }
		function s:on_enter(params) self.entered, self.user_pad_number = self.entered + 1, params and params.user_pad_number end
		function s:on_exit() self.left = true end
		function s:handle_input() end
		function s:update() self.updated, self.saw = self.updated + 1, self.parent.gui_manager end
		return s
	end
end

-- The ship with two players and split screen on: the state, the slots, and the game's show_menu and pop_menu as
-- the hooks see them.
local fit
local function ready()
	local e = E.install()
	local calls = {}
	fit = fit or menu().fit
	menu().fit = function(m, view) calls.fit = m.active_screens[#m.active_screens].name .. " in " .. view end
	local function record(name) return function(_, ...) calls[#calls + 1] = { name, ... } end end
	local focus = { take_focus = function(_, i, pad) calls[#calls + 1] = { "take", i, pad } end, release_focus = function(_, i, pad) calls[#calls + 1] = { "release", i, pad } end }
	_G.PadManager, _G.InputManager = focus, focus
	_G.InputComponent.INPUT_INTERFACE_NAME, _G.InputComponent.INPUT_INTERFACE_NAME_KEYBOARD_MOUSE = "play", "play_kbm"
	_G.KEYBOARD_MOUSE_USER_NAME = "kbm"
	_G.GameSettings = { get_main_pad_number = function() return 99 end }
	_G.InputUtility = { set_localization_modifier_set_for = function(pad) calls.words = pad end }
	_G.CursorManager.set_cursor, _G.CursorManager.set_clip_cursor = function(_, c) e.cursor = c end, function() end
	_G.TextChat = function() error("a second chat") end
	_G.TimpaniWorld = { pause_all = record("pause") }
	_G.MenuScreenArmory, _G.MenuScreenMain, _G.MenuScreenEncyclopedia = screen("menu_screen_armory"), screen("main"), screen("encyclopedia")
	_G.EntityAux.has_component_master = function() return true end
	_G.EntityAux.queue_command_master = function(unit, _, name, v) if name == "has_focus" then e.units[unit].focus = v end end
	e.units.u1, e.units.u2 = { position = {} }, { position = {} }
	local function person(unit) return { player_go = { exists = function() return true end, owned = function() return true end, get = function() return unit end } } end
	local function hides() return { hide = function(self) self.hidden = true end, show = function(self) self.hidden = false end } end
	local state = { MENU_STATE_INVALID = 0, MENU_STATE_COUNTDOWN = 1, MENU_STATE_BRIEFING = 2, MENU_STATE_HOST_IN_CAMPAIGN = 6, menu_state = 0,
		gui_manager = "whole", viewport = { get_layer = function() return 2 end }, hud = hides(), screens = { campaign = screen("campaign")(), loadout = screen("loadout")() },
		menu_space_manager = hides(), galactic_event_manager = hides(), text_chat = { get_state = function() error("the shared chat") end },
		players = { person("u1"), person("u2") }, menu_input_interface_name = "menu", menu_input_interface_name_keyboard_mouse = "menu_kbm",
		campaign_gui_manager = "map gui", campaign_world_proxy = { get_world = function() return "map world" end }, timpani_world = "ship sound",
		world_proxy = { set_active = function(_, on) calls.ship_active = on end, is_active = function() return true end, get_name = function(self) return self.name end, name = "game_world" } }
	calls.made = {}
	_G.Application.create_viewport = function(world, template) calls.made[#calls.made + 1] = template .. " in " .. world return template end
	_G.Application.destroy_viewport = function(_, vp) calls.gone = vp end
	state.campaign_viewport = { viewport = "default", minimum_aspect = 1.2, maximum_aspect = 2, layer = 1, limit_aspect_ratio = function(self, a, b) self.minimum_aspect, self.maximum_aspect = a, b end,
		set_layer = function(self, l) self.layer = l end, set_rect = function(self, ...) self.rect = { ... } end }
	local split = { TEMPLATE = "eol_split", on = true, state = state, active = {}, rects = { "left", "right" }, set_rect = function(vp, r) vp.at = r end }
	for k, pad in ipairs({ 99, 1 }) do
		local slot = { k = k, on = true, menu = false, pad = pad, record = state.players[k], overlay = "over" .. k, hud = hides() }
		slot.menus = { gui_manager = "gui" .. k }
		ship().dress(slot, state, { set_fade_level = function() end, update = function() end })
		split.active[k] = slot
	end
	function split.slot_of_pad(pad) for _, s in ipairs(split.active) do if s.pad == pad then return s end end end
	function split.stop(alive) split.on, split.stopped = false, alive for _, s in ipairs(split.active) do s.menu = false end end
	local real = obsidian.module("src/split")
	real.hold, split.close_menus = false, real.close_menus
	ship().start({ VIEW = {}, log = function() end }, split)
	-- The game's own two, in short.
	local function show(self, name, params)
		if self.already_created_menu_this_frame then return end
		if not self.active_screens then
			self.active_screens = {}
			self.hud:hide() self.menu_space_manager:hide() self.galactic_event_manager:hide()
			e.units.u1.focus, e.units.u2.focus = false, false
		end
		local s = assert(self.screens[name], name)
		s:on_enter(params)
		self.active_screens[#self.active_screens + 1] = s
		self.already_created_menu_this_frame = true
		if name == "campaign" then TimpaniWorld.pause_all(self.timpani_world) self.world_proxy:set_active(false) end
	end
	local function pop(self, all)
		local list = self.active_screens
		if list then repeat local s = table.remove(list) if s then s:on_exit() end until not all or #list == 0 end
		if list and #list == 0 then
			self.active_screens = nil
			e.units.u1.focus, e.units.u2.focus = true, true
			self.hud:show() self.menu_space_manager:show() self.galactic_event_manager:show()
			self.text_chat:get_state()
			self.text_chat = TextChat()
		end
	end
	local on_show, on_pop = E.hook("StateMenu", "show_menu"), E.hook("StateMenu", "pop_menu")
	function state:show_menu(...) return on_show(show, self, ...) end
	function state:pop_menu(...) return on_pop(pop, self, ...) end
	return e, state, split, calls
end

local function done() E.remove() menu().fit = fit for _, k in ipairs(GLOBALS) do _G[k] = nil end end

return {
	{ "the ship splits with no menu over the whole window and no mission being started", function()
		local s = { MENU_STATE_INVALID = 0, MENU_STATE_COUNTDOWN = 1, MENU_STATE_BRIEFING = 2, MENU_STATE_HOST_IN_CAMPAIGN = 6, screens = {}, campaign_world_proxy = {}, menu_state = 0 }
		eq(ship().ready(s), true) s.menu_state = 1 eq(ship().ready(s), true) s.menu_state = 6 eq(ship().ready(s), true)
		s.menu_state = 2 eq(ship().ready(s), false, "the briefing")
		s.menu_state, s.active_screens = 0, { {} } eq(ship().ready(s), false, "a menu for everybody")
		eq(ship().ready({ screens = {} }), false, "a mission")
	end },

	{ "each player's menu opens in their view, and the other player goes on", function()
		local e, state, split, calls = ready()
		state:show_menu("armory", { user_pad_number = 1 })
		local one, two = split.active[1], split.active[2]
		eq(state.active_screens, nil) eq(one.menu, false) eq(two.menu, true)
		eq(two.menus.active_screens[1].name, "menu_screen_armory")
		eq(e.units.u1.focus, true, "the first walks on") eq(e.units.u2.focus, false)
		eq(state.menu_space_manager.hidden, true)
		state:show_menu("armory", { user_pad_number = 99 })
		assert(one.menus.active_screens[1] ~= two.menus.active_screens[1], "an Armory each")
		ship().update(state, 0.1, {})
		eq(calls.fit, "menu_screen_armory in over2", "in the room of the view")
		eq(one.menus.active_screens[1].saw, "gui1") eq(two.menus.active_screens[1].saw, "gui2")
		eq(state.gui_manager, "whole") eq(state.viewport:get_layer(), 2)
		done()
	end },

	{ "the news stay on the layer over the window, and off while a menu is open", function()
		local e, state = ready()
		local at, News = "game_world", {}
		News.__index = News
		function News:init() self.on, self.at = true, at end
		function News:enable() self:init() end
		function News:disable() self.on = false end
		function News:is_enabled() return self.on end
		function News:destroy() self.gone = true end
		_G.NewsScroller = function() local n = setmetatable({}, News) n:init() return n end
		local theirs = _G.NewsScroller()
		state.news_scroller = theirs
		local function on_world(name, fn, ...) at = name local r = { fn(...) } at = "game_world" return unpack(r) end
		ship().open(state, { gui_manager = "whole" }, on_world, "over all")
		local ours = state.news_scroller
		eq(theirs.on, false) eq(ours.at, "over all")
		ours:disable() ours:enable() eq(ours.at, "over all", "made again")
		state:show_menu("armory", { user_pad_number = 1 }) eq(ours.on, false)
		ours:enable() eq(ours.on, false, "the game's try of each frame")
		state:pop_menu() ours:enable() eq(ours.on, true)
		ship().close(state) eq(state.news_scroller, theirs) eq(ours.gone, true)
		_G.NewsScroller = nil
		done()
	end },

	{ "closing one menu leaves the other open with the menu's input", function()
		local e, state, split, calls = ready()
		state:show_menu("armory", { user_pad_number = 1 })
		state:show_menu("main", { user_pad_number = 99 })
		local s = split.active[1].menus.active_screens[1]
		s.update = function() state:pop_menu() end
		ship().update(state, 0.1, {})
		eq(split.active[1].menu, false) eq(split.active[2].menu, true)
		eq(e.units.u1.focus, true) eq(e.units.u2.focus, false)
		local last
		for _, c in ipairs(calls) do if c[1] == "take" and c[3] == 1 then last = c[2] end end
		eq(last, "menu", "the pad stays in the menu")
		eq(state.menu_space_manager.hidden, true, "a menu is still open")
		split.active[2].menus.active_screens[1].update = function() state:pop_menu() end
		ship().update(state, 0.1, {})
		eq(state.menu_space_manager.hidden, false) eq(e.units.u2.focus, true)
		eq(type(state.text_chat.get_state), "function", "the chat of everybody is untouched")
		done()
	end },

	{ "what is for everybody ends split screen first", function()
		local _, state, split = ready()
		state:show_menu("loadout")
		eq(split.stopped, true) eq(state.active_screens[1].name, "loadout")
		done()
		_, state, split = ready()
		done()
	end },

	{ "with a menu open the views stay for the rest of the frame, and the menu for everybody waits", function()
		local _, state, split = ready()
		state:show_menu("armory", { user_pad_number = 1 })
		local armory = split.active[2].menus.active_screens[1]
		-- What the game does as the loadout starts.
		state:pop_menu(true)
		eq(armory.left, true) eq(split.active[2].menu, false) eq(split.stopped, nil) eq(ship().waits(), false)
		state:show_menu("loadout", { seed = 5 })
		eq(split.stopped, nil) eq(state.active_screens, nil) eq(ship().waits(), true)
		-- The next frame (src/split.lua: sync).
		split.stop(true)
		state.already_created_menu_this_frame = nil
		eq(ship().show_waiting(state), true) eq(state.active_screens[1].name, "loadout") eq(ship().waits(), false)
		eq(ship().show_waiting(state), false)
		done()
	end },

	{ "the galaxy map opens in one view, once, and the ship stays", function()
		local _, state, split, calls = ready()
		state:show_menu("campaign", { user_pad_number = 1 })
		local two = split.active[2]
		eq(two.map, true) eq(state.campaign_viewport.at, "right") eq(state.campaign_viewport.minimum_aspect, -1)
		eq(state.campaign_viewport.viewport, "eol_split", "one that wipes nothing") eq(calls.made[1], "eol_split in map world") eq(state.campaign_viewport.layer, 3)
		eq(calls.ship_active, nil, "the ship's world stays on")
		for _, c in ipairs(calls) do assert(c[1] ~= "pause", "the ship's sound stays") end
		state:show_menu("campaign", { user_pad_number = 99 })
		eq(split.active[1].menu, false, "one map for the ship")
		-- What the game asks about open menus sees the map.
		local seen = E.hook("StateMenu", "is_campaign_menu_active")(function(self) return self.active_screens and self.active_screens[1].name end, state)
		eq(seen, "campaign") eq(state.active_screens, nil)
		two.menus.active_screens[1].update = function(self) self.at_gui = self.gui_manager state:pop_menu() end
		ship().update(state, 0.1, {})
		eq(state.screens.campaign.at_gui, "map gui")
		eq(two.map, false) eq(state.campaign_viewport.minimum_aspect, 1.2) eq(state.campaign_viewport.layer, 1)
		eq(state.campaign_viewport.viewport, "default") eq(calls.gone, "eol_split")
		-- In view 1 it is the first drawn, with the template that wipes the picture for all.
		state.already_created_menu_this_frame = nil
		state:show_menu("campaign", { user_pad_number = 99 })
		eq(state.campaign_viewport.viewport, "default") eq(state.campaign_viewport.layer, 2) eq(#calls.made, 1)
		done()
	end },

	{ "the previews of two menus share the picture they are drawn into", function()
		local tile = ship().tile
		local function apart(n)
			local got = {}
			for k = 1, n do
				local x, y, w, h = tile(k, n, 0, 0, 600 / 1280, 600 / 720)
				near((w * 1280) / (h * 720), 1, "the shape")
				assert(x >= 0 and y >= 0 and x + w <= 1.0001 and y + h <= 1.0001, "inside")
				for _, o in ipairs(got) do assert(x >= o[1] + o[3] - 1e-9 or o[1] >= x + w - 1e-9 or y >= o[2] + o[4] - 1e-9 or o[2] >= y + h - 1e-9, "overlap") end
				got[k] = { x, y, w, h }
			end
		end
		apart(2) apart(3) apart(4)
		local x, _, w = tile(2, 2, 0, 0, 600 / 1280, 600 / 720)
		near(x, 0.5) near(w, 600 / 1280, "as large as alone")
	end },
}
