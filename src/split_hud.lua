-- The HUD of split screen: each view has a Hud of the game's in an overlay world of its own, which draws
-- one card, its player's, where the card of a single player sits, a little smaller as views are added
-- (split_layout.shrink), drawn at that size so it stays sharp. The game's own Hud stays as the one the components talk to, and draws nothing.
--
-- What tells every player the same shows once, over the whole window, where a single player has it: the
-- objectives, "objective completed", the stratagems on their way, the hints, the warnings of the
-- extraction and the mod's alarm. M.whole is the overlay world for it, over the views.
local scoped = obsidian.module("src/scoped")
local layout = obsidian.module("src/split_layout")
local menu = obsidian.module("src/split_menu")
local M = {}

local g = function(name) return rawget(_G, name) end
M.drawing = nil         -- the slot whose Hud draws now
M.whole_small = 1       -- the size of the shared layer, as a share of the size alone
M.whole = nil           -- { view, world, hd_gui, gui_manager }: the layer over the whole window
M.told = false          -- whether this frame's shared drawings are done: the first Hud to draw does them
M.WHOLE = "eol_split_whole"

local function user_scale()
	local ok, v = pcall(function() return g("SaveManager"):get("ui_scale") end)
	return ok and tonumber(v) or 1
end

-- HdGui.update of a slot's guis: the layout of src/split_layout.lua instead of the view's own scale.
local function gui_update(self)
	local w, h = self.viewport_proxy:window()
	local W, H = g("Application").resolution()
	local user, small = user_scale(), self.eol_slot and self.eol_slot.small or 1
	local at = self.eol_at
	if at and at.w == w and at.h == h and at.W == W and at.H == H and at.user == user and at.small == small then return end
	local fit = layout.hud(w, h, W, H, user, small)
	self.eol_at = { w = w, h = h, W = W, H = H, user = user, small = small }
	self.screen_resolution.width, self.screen_resolution.height = w, h
	self.ui_scale_resolution, self.ui_scale_user, self.ui_scale = fit.by_window, user * small, fit.scale
	self.resolution_offset_x, self.resolution_offset_y = fit.x, fit.y
	self.is_dirty = true
	if self.clip_region then self:set_clip_region(self.clip_region) end
end

-- HdGui.update of the shared layer: the game's own layout, as with a smaller UI scale in its options.
local function whole_update(self)
	local W, H = g("Application").resolution()
	local user = user_scale() * (M.whole_small or 1)
	local at = self.eol_at
	if at and at.W == W and at.H == H and at.user == user then return end
	local fit = layout.hud(W, H, W, H, user)
	self.eol_at = { W = W, H = H, user = user }
	self.screen_resolution.width, self.screen_resolution.height = W, H
	self.ui_scale_resolution, self.ui_scale_user, self.ui_scale = fit.by_window, user, fit.scale
	self.resolution_offset_x, self.resolution_offset_y = fit.x, fit.y
	self.is_dirty = true
	if self.clip_region then self:set_clip_region(self.clip_region) end
end

-- Draws fn(...) with the gui's layout moved by dx, dy pixels.
local function moved(gui, dx, dy, fn, ...)
	local x, y = gui.resolution_offset_x, gui.resolution_offset_y
	gui.resolution_offset_x, gui.resolution_offset_y = x + dx, y + dy
	local r = scoped.pack(pcall(fn, ...))
	gui.resolution_offset_x, gui.resolution_offset_y = x, y
	if not r[1] then error(r[2], 0) end
	return unpack(r, 2, r.n)
end

-- The game's Hud makes its guis on "game_world"; while it's made here, they go on the slot's world.
local function on_world(name, fn, ...)
	local HG = g("HdGui")
	local init = HG.init
	return scoped.swap(HG, "init", function(self, world, ...)
		return init(self, world == "game_world" and name or world, ...)
	end, fn, ...)
end

function M.open(slot, state)
	local real = state.hud
	local hud = on_world(slot.world_name, g("Hud"), state.gui_manager, real.entity_manager, real.mission_manager, real.pad_manager,
		real.patrol_manager, real.world_proxy, real.state_name, real.event_delegate, real.network_session)
	slot.hud = hud
	hud.stratagem_can_use_context = real.stratagem_can_use_context
	if state.generated_level then on_world(slot.world_name, hud.make_map, hud, state.generated_level) end
	local guis = { hud.hd_gui, hud.hd_gui_dialogue }
	for i = 1, 4 do guis[#guis + 1] = hud.map_hd_gui[i] end
	for _, gui in ipairs(guis) do
		gui.update, gui.eol_slot = gui_update, slot
		gui:update()
	end
	M.gui_of = M.gui_of or setmetatable({}, { __mode = "k" })
	M.gui_of[hud.hd_gui] = slot

	-- One card, in the first place.
	local H = g("Hud")
	hud.draw_hud = function(self, dt, unit, name, index, ...)
		if index ~= slot.player then return end
		return H.draw_hud(self, dt, unit, name, index, ...)
	end
	hud.draw_kia_transition = function(self, dt, info, index, ...)
		if index ~= slot.player then return end
		return H.draw_kia_transition(self, dt, info, index, ...)
	end
	hud.get_player_hud_pos = function(self) return H.get_player_hud_pos(self, 1) end
	-- The line that asks a free controller to join stands over the card of the first view.
	hud.pre_update_and_draw_hud = function(self, dt, pads, viewport, index, player, ...)
		if player.player_go:exists() then return H.pre_update_and_draw_hud(self, dt, pads, viewport, index, player, ...) end
		if slot.k > 1 or slot.join_drawn then return H.pre_update_and_draw_hud(self, dt, {}, viewport, index, player, ...) end
		slot.join_drawn = true
		local info, gap = self.hud_info[index], g("HudSettings").settings.player_hud.spacing
		local s = self.hd_gui.ui_scale
		return moved(self.hd_gui, -(info.width + gap) * (index - 1) * s, M.join_up(slot.player and self.hud_info[slot.player]) * s, H.pre_update_and_draw_hud,
			self, dt, pads, viewport, index, player, ...)
	end
end
-- Layout units the join line sits over the place it has beside the cards: above the card, however tall
-- it is (the map, the stratagems).
function M.join_up(info)
	return math.max(90, info and tonumber(info.current_height) or 0) + 12
end

-- A Hud places a card once, and lists the units its map shows and clips the map as the map opens. A Hud
-- that takes over a card does that here, as the card has a place and may have the map open already.
local function take_over(hud, index)
	local info = hud.hud_info[index]
	info.player_hud_pos, info.clip_region_set = nil, false
	hud:add_extra_clip_region_materials(hud.map_hd_gui[index])
end

-- The layer over the whole window, made with the views and as large as the window.
function M.open_whole(layer, state)
	local App, WM, HG = g("Application"), g("WorldManager"), g("HdGui")
	local proxy = WM:new_world_proxy(M.WHOLE, App.DISABLE_PHYSICS, App.DISABLE_SOUND)
	local vp = proxy:create_viewport(M.WHOLE, "overlay")
	vp:set_shading_environment("core/rendering/default_outdoor")
	vp:set_layer(layer)
	vp:set_active(true)
	local gui = HG(M.WHOLE, "hud_gui", { "hud/hud", "fonts/fonts" })
	gui:add_fonts(g("FontSettings").fonts)
	gui:set_current_font("body_large")
	gui.update = whole_update
	M.whole = { view = vp, world = proxy:get_world(), hd_gui = gui, gui_manager = menu.make_gui(M.WHOLE, state) }
end

function M.close_whole()
	local whole = M.whole
	if not whole then return end
	M.whole = nil
	pcall(function() whole.gui_manager:destroy() end)
	pcall(function() g("WorldManager"):destroy_world(M.WHOLE) end)
end

-- Runs a drawing that is the same for everybody on the whole window's gui: once a frame, by the first
-- Hud that draws. Out of a view's Hud it runs as it is.
local function for_all(key, original, self, gui, ...)
	local slot = M.drawing
	if not (slot and M.whole and gui == (slot.hud and slot.hud.hd_gui)) then return original(self, gui, ...) end
	if M.told[key] then return end
	M.told[key] = true
	return original(self, M.whole.hd_gui, ...)
end

-- Runs fn(...) with the fields of a state set to other values (false for nil).
local function with_fields(st, fields, fn, ...)
	local before = {}
	for k, v in pairs(fields) do
		before[k] = st[k]
		st[k] = v or nil
	end
	local r = scoped.pack(pcall(fn, ...))
	for k in pairs(fields) do st[k] = before[k] end
	if not r[1] then error(r[2], 0) end
	return unpack(r, 2, r.n)
end

-- The card of the slot's player keeps its state (the zoom and the pan of the map among it) in the table
-- the game's Hud has for that player, where Obsidian API reads it. index nil gives it back.
function M.share_info(slot, hud, real, index)
	if slot.info_of == index then return end
	hud:destroy_all_gui_objects()
	local before = slot.info_of
	if before then hud.hud_info[before] = slot.info_own end
	slot.info_of, slot.info_own = nil, nil
	if index and real then
		slot.info_of, slot.info_own = index, hud.hud_info[index]
		hud.hud_info[index] = real.hud_info[index]
		take_over(hud, index)
	end
	if before and real then take_over(real, before) end
end

function M.close(slot, state)
	local hud = slot.hud
	if not hud then return end
	slot.hud = nil
	pcall(M.share_info, slot, hud, state and state.hud, nil)
	pcall(function() hud.event_delegate:unregister(hud) end)
	pcall(function() hud:destroy() end)
end

-- The plugins of a slot's Hud: the components' own, each with a place of its own for whether it is on
-- the screen, as that differs from view to view.
local function mirror(slot, real)
	local list, of = slot.hud.plugins, slot.mirrors
	if not of then
		of = setmetatable({}, { __mode = "k" })
		slot.mirrors = of
	end
	local alive, n = g("Unit").alive, 0
	for i = 1, #real.plugins do
		local entry = real.plugins[i]
		-- Some components leave the callback of a unit that is gone, and not every callback looks.
		if entry.unit == nil or alive(entry.unit) then
			local m = of[entry]
			if not m then
				m = { callback = entry.callback, require_inside_screen = entry.require_inside_screen, unit = entry.unit,
					is_inside_screen_delegate = entry.is_inside_screen_delegate, id = entry.id, inside_screen = true }
				of[entry] = m
			end
			n = n + 1
			list[n] = m
		end
	end
	for i = #list, n + 1, -1 do list[i] = nil end
end

-- The game's Hud drops the plugin of a unit that is gone, one look a frame.
local look = 1
local function drop_dead(real)
	local list = real.plugins
	if look > #list then look = 1 end
	local entry = list[look]
	if entry and entry.require_inside_screen and not entry.is_inside_screen_delegate and entry.unit ~= nil and not g("Unit").alive(entry.unit) then
		table.remove(list, look)
	else
		look = look + 1
	end
end

-- Reading the place of a unit that is gone ends the game, and with several views the game's code and the
-- mod's run in more places a frame than the game was made for. While split screen is on such a read
-- answers the middle of the level instead, and the log says once where it came from.
local GUARDED = { "world_position", "world_rotation", "world_pose" }
local EMPTY = {
	world_position = function() return g("Vector3").zero() end,
	world_rotation = function() return g("Quaternion").identity() end,
	world_pose = function() return g("Matrix4x4").identity() end,
}
local guarded = nil
function M.guard(on)
	local U = g("Unit")
	if on and not guarded then
		local alive, told = U.alive, {}
		guarded = {}
		for _, name in ipairs(GUARDED) do
			local original, empty = U[name], EMPTY[name]
			local function safe(unit, node)
				if alive(unit) then return original(unit, node) end
				local where = debug.traceback("", 2)
				if not told[where] then
					told[where] = true
					obsidian.log("Eyes of Liberty: split screen: Unit." .. name .. " of a unit that is gone, from" .. where:sub(1, 700))
				end
				return empty()
			end
			guarded[name] = { original, safe }
			U[name] = safe
		end
	elseif guarded and not on then
		for name, pair in pairs(guarded) do
			if U[name] == pair[2] then U[name] = pair[1] end
		end
		guarded = nil
	end
end

local warned = {}
local function report(what, err)
	if warned[what] then return end
	warned[what] = true
	obsidian.log("Eyes of Liberty: split screen " .. what .. ": " .. tostring(err))
end
M.report = report

-- One frame of every view's HUD, in the place of the game's (Hud.update of the game's Hud).
function M.frame(slots, real, dt, players)
	real.hd_gui:update()
	real.hd_gui_dialogue:update()
	real.const_vector_zero = g("Vector3").zero()
	real.players = players
	drop_dead(real)
	M.told = {}
	if M.whole then M.whole.hd_gui:update() end
	local cm = g("CameraManager")
	for _, slot in ipairs(slots) do
		local hud = slot.hud
		if hud then
			mirror(slot, real)
			M.share_info(slot, hud, real, slot.player)
			hud.hidden = real.hidden or slot.menu == true
			hud.enabled, hud.plugins_enabled = real.enabled, real.plugins_enabled
			hud.show_all_patrols, hud.dialogues_ignore_hidden = real.show_all_patrols, real.dialogues_ignore_hidden
			slot.join_drawn = false
			M.drawing = slot
			rawset(_G, "CameraManager", slot.cm)
			local ok, err = pcall(hud.update, hud, dt, players)
			rawset(_G, "CameraManager", cm)
			M.drawing = nil
			if not ok then report("HUD " .. slot.k, err) end
		end
	end
	real.is_drawing_dialogue = false
end

function M.start(env)
	local V = env.VIEW
	obsidian.hook("MissionManager", "draw_ui", function(original, ...) return for_all("mission", original, ...) end, V)
	obsidian.hook("StratagemComponent", "draw_ui", function(original, ...) return for_all("stratagems", original, ...) end, V)
	obsidian.hook("HintManager", "update", function(original, self, dt, gui_manager, ...)
		return original(self, dt, M.whole and M.whole.gui_manager or gui_manager, ...)
	end, V)
	-- The extraction beacon says "extraction abandoned" and "too far away" to everybody; its arrows, its
	-- timer and its line sit over it in the level, so each view has those.
	local WARNINGS = { extraction_abandoned_timer = false, too_far_away_timer = false }
	local PLACED = { interacting_unit = false, activated = false, enabled = false }
	obsidian.hook("ExtractBeaconComponent", "draw_ui", function(original, self, what, gui, dt, ...)
		local slot = M.drawing
		local st = type(what) == "table" and type(what[2]) == "table" and what[2].state
		if not (slot and M.whole and type(st) == "table") then return original(self, what, gui, dt, ...) end
		if not M.told[st] and (st.extraction_abandoned_timer or st.too_far_away_timer) then
			M.told[st] = true
			with_fields(st, PLACED, original, self, what, M.whole.hd_gui, dt, ...)
		end
		return with_fields(st, WARNINGS, original, self, what, gui, dt, ...)
	end, V)
	obsidian.hook("Hud", "draw_health_bar", function(original, self, dt, ...)
		if M.drawing and M.drawing.k > 1 then dt = 0 end
		return original(self, dt, ...)
	end, V)
	-- The button to press to get up grows and shrinks at one pace, however many views draw it.
	obsidian.hook("CharacterComponent", "draw_ui", function(original, self, what, gui, dt, ...)
		if M.drawing and M.drawing.k > 1 then dt = 0 end
		return original(self, what, gui, dt, ...)
	end, V)
	-- The line of what a player can pick up or use shows in the view of the player beside it, and fades
	-- there on its own.
	local FADE = { "interactable_fade_alpha", "previous_interacting_character_unit", "icon_size_multiplier" }
	obsidian.hook("Hud", "draw_interactable", function(original, self, what, ...)
		local slot = M.drawing
		local context = slot and type(what) == "table" and what[2]
		local st = type(context) == "table" and context.state
		if type(st) ~= "table" then return original(self, what, ...) end
		slot.fades = slot.fades or setmetatable({}, { __mode = "k" })
		local mine = slot.fades[st]
		if not mine then
			mine = {}
			slot.fades[st] = mine
		end
		local before = {}
		for _, f in ipairs(FADE) do before[f], st[f] = st[f], mine[f] end
		local manager = self.entity_manager
		slot.entities = slot.entities or setmetatable({}, { __index = function(_, key)
			return function(_, ...) return manager[key](manager, ...) end
		end })
		slot.entities.get_slave_entities = function(_, name)
			local all = manager:get_slave_entities(name)
			if name ~= "character" then return all end
			local unit = slot.unit
			return { [unit or false] = unit and all[unit] or nil }
		end
		self.entity_manager = slot.entities
		local r = scoped.pack(pcall(original, self, what, ...))
		self.entity_manager = manager
		for _, f in ipairs(FADE) do mine[f], st[f] = st[f], before[f] end
		if not r[1] then error(r[2], 0) end
		return unpack(r, 2, r.n)
	end, V)
end

return M
