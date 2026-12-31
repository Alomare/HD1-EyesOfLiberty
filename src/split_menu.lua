-- The menus of split screen: each player has the game's own menu in the overlay world of their view. The
-- game state holds one open screen, one gui manager and one viewport for menus; while a slot's menu runs,
-- the slot's stand there, and the game's come back after. So the game's menu code runs as it is, and what
-- it writes on the state (leave the mission, go to the ship) stays there.
local scoped = obsidian.module("src/scoped")
local layout = obsidian.module("src/split_layout")
local M = {}

local g = function(name) return rawget(_G, name) end
local FIELDS = { "gui_manager", "viewport", "hud", "active_screen", "screens" }

-- Runs fn(...) with the slot's menu fields on the state. What fn leaves in active_screen is the slot's.
M.inside = nil
function M.with(slot, state, fn, ...)
	if M.inside == slot then return fn(...) end
	local before, was = {}, M.inside
	for _, f in ipairs(FIELDS) do before[f] = rawget(state, f) end
	local m = slot.menus
	state.gui_manager, state.viewport, state.hud, state.screens = m.gui_manager, slot.overlay, slot.hud, m.screens
	state.active_screen = m.active_screen
	M.inside = slot
	local r = scoped.pack(pcall(fn, ...))
	M.inside = was
	m.active_screen = state.active_screen
	for _, f in ipairs(FIELDS) do state[f] = before[f] end
	slot.menu = m.active_screen ~= nil
	if not r[1] then error(r[2], 0) end
	return unpack(r, 2, r.n)
end

-- A gui manager in an overlay world, made as the game makes its own (StateGame.on_enter).
function M.make_gui(world_name, state)
	local fonts = g("FontSettings").fonts
	local function class_of(...)
		local out = {}
		for _, name in ipairs({ ... }) do
			local f = fonts[name]
			out[#out + 1] = { font = f.font, material = f.material, size = f.gm_font_size or f.font_size }
		end
		return out
	end
	local gm = g("GuiManager")(world_name, "menu_screen_gui", g("GuiSettings"),
		{ "material", "hud/hud", "material", "fonts/fonts", "material", "hud/controller_icons" })
	gm.gui_drawer:add_font_class("body", class_of("body", "body_large"))
	gm.gui_drawer:add_font_class("heading", class_of("heading"))
	gm:set_clippable_materials({ fonts.body.material, fonts.body_large.material, fonts.heading.material, fonts.heading_large.material })
	-- The overlay world has no sound: a menu clicks in the mission's.
	gm.timpani_world = state.gui_manager.timpani_world
	return gm
end

-- The open page of a menu takes the room of the view (split_layout.menu).
local NARROW = { options = true, are_you_sure = true, are_you_sure_player = true }
function M.fit(m, view)
	local screen, gm = m.active_screen, m.gui_manager
	if not (screen and view) then return end
	local w, h = view:window()
	local W, H = g("Application").resolution()
	local stack = screen.state_stack
	local page = type(stack) == "table" and stack[#stack] or screen
	local wide = screen.states == nil
	if page ~= screen then
		wide = true
		for name in pairs(NARROW) do if screen.states[name] == page then wide = false end end
	end
	local scale, left = layout.menu(w, h, wide, math.min(W / 1280, H / 720))
	gm.w_scale, gm.h_scale = scale, scale
	local at = page.center_layout_offset
	if at and not wide then at.x = left end
end

-- The gui manager and the menu of a slot.
function M.open(slot, state)
	slot.menus = { gui_manager = M.make_gui(slot.world_name, state) }
	M.with(slot, state, function() slot.menus.screens = { main = g("MenuScreenMain")(state, "game") } end)
	slot.menu = false
end

function M.close(slot, state)
	local m = slot.menus
	if not m then return end
	if m.active_screen and state then pcall(M.with, slot, state, function() state:pop_menu(slot.pad) end) end
	slot.menus, slot.menu = nil, false
	pcall(function() m.gui_manager:destroy() end)
end

-- Gives a player with an open menu the menu's input, after the game took it back for everybody
-- (StateGame.pop_menu).
function M.refocus(slot, state)
	local EA, U = g("EntityAux"), g("Unit")
	local go = slot.record and slot.record.player_go
	local unit = go and go:exists() and go:get("avatar_unit")
	if unit and U.alive(unit) and EA.has_component_master(unit, "input") then EA.queue_command_master(unit, "input", "has_focus", false) end
	local IC = g("InputComponent")
	if slot.pad == g("KEYBOARD_MOUSE_PAD_NUMBER") then
		local im, user = g("InputManager"), g("KEYBOARD_MOUSE_USER_NAME")
		im:release_focus(user, IC.INPUT_INTERFACE_NAME_KEYBOARD_MOUSE)
		im:take_focus(user, state.menu_input_interface_name_keyboard_mouse)
		local cursors = g("CursorManager")
		cursors:set_cursor("hud/cursors/menu")
		cursors:set_show_cursor(true)
		cursors:set_clip_cursor(false)
	else
		local pads = g("PadManager")
		pads:release_focus(IC.INPUT_INTERFACE_NAME, slot.pad)
		pads:take_focus(state.menu_input_interface_name, slot.pad)
	end
end

-- Tells an open menu about a player who came or left since the last frame.
local function tell_players(m, state)
	local seen = m.seen
	m.seen = {}
	for i, p in ipairs(state.players) do
		local there = p.player_go:exists() and true or false
		m.seen[i] = there
		local screen = m.active_screen
		if seen and screen and seen[i] ~= there then
			local tell = there and screen.on_player_added or screen.on_player_removed
			if tell then tell(screen, p) end
		end
	end
end

-- One frame of a slot's menu, where the game runs its own (the middle of StateGame.update).
function M.update(slot, state, dt, input)
	local m = slot.menus
	if not m then return end
	tell_players(m, state)
	if not m.active_screen then return end
	M.fit(m, slot.overlay)
	M.with(slot, state, function()
		state.active_screen:update(dt, 300)
		if state.active_screen then state.active_screen:handle_input(input) end
	end)
end

return M
