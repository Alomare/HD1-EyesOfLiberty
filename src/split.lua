-- Split screen: with two to four players on one computer, each gets a view of the mission and of the ship with a
-- camera, an aim, a HUD and menus, instead of the top-down camera all of them share.
--
-- View 1 is the game's own viewport and the mod's modules as they are. Each other view is a second
-- viewport of the same world (the template "eol_split" of res/render_config.bin), driven by a copy of the
-- modules (src/slot.lua). Every view has an overlay world on top for what only that player sees: the HUD
-- (src/split_hud.lua), the menus (src/split_menu.lua) and the mod's art (src/art.lua).
--
-- It runs in missions and on the ship, in third person. Anywhere else, and with the option off, the screen is
-- shared as the game has it. The ship's part, with the menus over it, is in src/split_ship.lua.
local base = obsidian.module("src/slot")
local layout = obsidian.module("src/split_layout")
local hud = obsidian.module("src/split_hud")
local menu = obsidian.module("src/split_menu")
local ship = obsidian.module("src/split_ship")
local scoped = obsidian.module("src/scoped")
local sound = obsidian.module("src/split_sound")
local fx = obsidian.module("src/split_fx")
local M = {}

local g = function(name) return rawget(_G, name) end

M.TEMPLATE = "eol_split"
M.slots = { base }      -- every slot made so far; the ones in use have .on
M.active = {}           -- the slots of this frame, by view
M.on = false
M.state = nil           -- the game state object the views belong to
M.OVERLAY_LAYER = 50
M.hold = false          -- menus closed in this frame, so no view may (M.close_menus)
M.failed = false        -- the state object of a mission where the views could not be made

-- The modules of a copy, in the order main.lua starts them.
M.STARTS = { "src/art", "src/camera", "src/drawcam", "src/aim", "src/body", "src/aimpose", "src/loose", "src/crosshair", "src/radar",
	"src/hits", "src/hurt", "src/edge", "src/beacon", "src/compass", "src/ping", "src/arc", "src/ammobar", "src/alarm", "src/kick" }

local env = nil

-- Whether the render config of this game has the second view: asking the engine for a viewport it has no
-- template of ends the game, and another mod's render config can stand in the place of this one's.
local template_known = nil
function M.has_template()
	if template_known == nil then
		local ok, v = pcall(function() return g("Application").render_config("settings", M.TEMPLATE) end)
		template_known = ok and v and true or false
		if not template_known then env.log("Eyes of Liberty: no split screen: the render config in use has no second view") end
	end
	return template_known
end

-- Obsidian API as the modules of a slot see it: "this player" is the slot's.
local function api_of(slot)
	local api = env.api
	local game = setmetatable({}, { __index = api.game })
	function game.me() return slot.record, slot.player end
	-- The unit is the one the last camera update found, and the game can take a body away between two of
	-- them: reading the place of a unit that is gone ends the game.
	function game.my_unit()
		local unit = slot.unit
		return unit ~= nil and g("Unit").alive(unit) and unit or nil
	end
	local map = setmetatable({}, { __index = api.map })
	function map.is_open(unit) return api.map.is_open(unit or slot.unit) end
	return setmetatable({ game = game, map = map }, { __index = api })
end

-- The slot of view k, with its copy of the modules, made once and kept.
local function slot_at(k)
	local slot = M.slots[k]
	if slot then return slot end
	slot = base.new(k)
	slot.env = { api = api_of(slot), config = env.config, VIEW = env.VIEW, KEY_VIEW = env.KEY_VIEW, part = env.part, log = env.log,
		parts = env.parts, off = false, on_pose = {}, on_release = {}, view = nil,
		state = { active = false, vehicle = false, aiming = false, firing = false, sprint_fade = 1 } }
	slot.camera = slot.load("src/camera")
	slot.art = slot.load("src/art")
	for _, name in ipairs(M.STARTS) do
		local ok, err = pcall(function()
			local m = slot.load(name)
			if m and m.start then m.start(slot.env) end
		end)
		if not ok then env.log("Eyes of Liberty: " .. name .. " of view " .. k .. " did not start: " .. tostring(err)) end
	end
	M.slots[k] = slot
	return slot
end

-- Who plays here now, or nil when the screen isn't to be split.
local function wanted(cm)
	if env.off or env.config.get("split_screen") == false or g("HD2CAM_OVERLAY") then return nil end
	if not (env.camera and env.camera.enabled) then return nil end
	local api = env.api
	if not (api and api.game) then return nil end
	local state = api.game.state()
	if cm.state == "follow_menu" then
		if not ship.ready(state) then return nil end
	elseif cm.state ~= "follow" or not api.game.in_mission() then
		return nil
	end
	if type(state) ~= "table" or state == M.failed or state.wants_exit or type(state.players) ~= "table" or not state.hud then return nil end
	local taken = api.world and api.world.camera and api.world.camera.taken
	if taken and taken() then return nil end
	local people = 0
	for _, p in ipairs(state.players) do if p.player_go:exists() and p.player_go:owned() then people = people + 1 end end
	if people < 2 then return nil end
	local _, me = api.game.me()
	local humans = layout.humans(state.players, api.bots and api.bots.all and api.bots.all(), me)
	if #humans < 2 or not M.has_template() then return nil end
	return humans, state
end
M.wanted = wanted

-- A viewport of the mission for a view past the first, seen through what the first one is seen through.
local function open_view(slot, cm)
	local one = cm.viewport
	local proxy = one:get_world_proxy()
	local name = "eol_split_" .. slot.k
	local vp = proxy:create_viewport(name, M.TEMPLATE, "gameobjects/camera")
	slot.view, slot.view_name, slot.view_proxy = vp, name, proxy
	vp.shading_environment = one.shading_environment
	vp.layer = one.layer + slot.k - 1
	local observer = nil
	if cm.scatter_system then observer = g("ScatterSystem").make_observer(cm.scatter_system, g("Vector3").zero()) end
	slot.cm = setmetatable({ viewport = vp, observer_id = observer, camera_particles = {} }, { __index = cm })
end

-- The settings the game changes on its viewport, on this one too: the same shading environment, blended
-- by the same weights and values, as far as the first view reaches.
local function follow_view(slot, one)
	local vp = slot.view
	vp.shading_environment, vp.shading_environment_path = one.shading_environment, one.shading_environment_path
	vp.shading_environment_settings = one.shading_environment_settings
	vp.variable_values, vp.value_types = one.variable_values, one.value_types
	local C = g("Camera")
	C.set_far_range(vp:get_camera(), C.far_range(one:get_camera()))
end

-- The world over a view, for its HUD, menu and art.
local function open_overlay(slot)
	local name = "eol_split_over_" .. slot.k
	local App = g("Application")
	local proxy = g("WorldManager"):new_world_proxy(name, App.DISABLE_PHYSICS, App.DISABLE_SOUND)
	slot.world_name = name
	local vp = proxy:create_viewport(name, "overlay")
	vp:set_shading_environment("core/rendering/default_outdoor")
	vp:set_layer(M.OVERLAY_LAYER + slot.k)
	vp:set_active(true)
	slot.overlay, slot.world = vp, proxy:get_world()
end

-- Closes the menus of these slots. An Armory destroys the world of its preview as it closes, and the game ends when
-- views of the split go in the same frame: they wait for the next one. True when they have to.
function M.close_menus(list, state)
	for _, slot in ipairs(list) do
		if slot.menu then
			M.hold = true
			menu.shut(slot, state)
			ship.leave(slot, state)
		end
	end
	return M.hold
end

local function close_slot(slot, state, alive)
	if slot.art then slot.art.forget() end
	menu.close(slot, alive and state or nil)
	ship.leave(slot, state)
	hud.close(slot, state)
	fx.forget(slot)
	if slot.camera and slot.k > 1 and slot.cm then pcall(slot.camera.release, slot.env, slot.cm) end
	if slot.view then
		local vp, proxy = slot.view, slot.view_proxy
		pcall(function()
			if slot.cm and slot.cm.observer_id and rawget(slot.cm, "observer_id") then
				g("ScatterSystem").destroy_observer(slot.cm.scatter_system, rawget(slot.cm, "observer_id"))
			end
		end)
		pcall(function()
			vp:set_active(false)
			-- The first view's: destroying it here as well would free it twice.
			vp.shading_environment = nil
			proxy.viewports[slot.view_name] = nil
			vp:destroy()
		end)
	end
	if slot.world_name then
		local name = slot.world_name
		pcall(function() g("WorldManager"):destroy_world(name) end)
	end
	slot.on, slot.menu, slot.mouse, slot.far, slot.small = false, false, nil, nil, nil
	slot.view, slot.view_name, slot.view_proxy, slot.overlay, slot.world, slot.world_name = nil, nil, nil, nil, nil, nil
	slot.cm, slot.unit, slot.record, slot.player, slot.pad, slot.mirrors, slot.fades, slot.entities = nil, nil, nil, nil, nil, nil, nil, nil
end

-- Back to one view. alive: the mission goes on.
function M.stop(alive)
	if not M.on then return end
	local state, list = M.state, M.active
	M.on, M.state, M.active, M.rects_key = false, nil, {}, nil
	base.shared.keyboard, base.shared.slots = nil, nil
	pcall(sound.stop, alive)
	env.others = nil
	hud.guard(false)
	for i = #list, 1, -1 do
		local ok, err = pcall(close_slot, list[i], state, alive)
		if not ok then hud.report("end", err) end
	end
	base.art.forget()
	if M.ship then ship.close(state) end
	M.ship, M.hud_late = false, nil
	base.shared.whole = nil
	hud.close_whole()
	local one = M.one
	M.one = nil
	if one and not rawget(one, "destroyed") then
		pcall(function()
			one:limit_aspect_ratio(M.min, M.max)
			one:set_rect(0, 0, 1, 1)
		end)
	end
	if alive and state and state.hud then pcall(state.hud.destroy_all_gui_objects, state.hud) end
	env.log("Eyes of Liberty: split screen off")
end

local function opts()
	local get = env.config.get
	return { two = get("split_two"), three = get("split_three"), four = get("split_four"), gap = get("split_gap") }
end

-- Gives a viewport its part of the window. The engine counts the rows of the window from the top; the
-- game adds ViewportProxy.window's to places that count from the bottom, and so does this mod, so the
-- proxy keeps those.
function M.set_rect(vp, r)
	vp:set_rect(r.x, r.y, r.w, r.h)
	g("Viewport").set_rect(vp.viewport, r.x, 1 - r.y - r.h, r.w, r.h)
end

local function place_views(one)
	local W, H = g("Application").resolution()
	local o, n = opts(), #M.active
	local key = table.concat({ n, W, H, tostring(o.two), tostring(o.three), tostring(o.four), tostring(o.gap) }, "|")
	if key == M.rects_key then return end
	M.rects_key = key
	M.rects = layout.rects(n, o, W, H)
	M.bars = layout.bars(M.rects, W, H)
	for k, slot in ipairs(M.active) do
		local r = M.rects[k]
		local vp = k == 1 and one or slot.view
		M.set_rect(vp, r)
		M.set_rect(slot.overlay, r)
		slot.far, slot.small = layout.far(k, n), layout.shrink(k, n)
	end
	-- What shows once for everybody takes the size of the small views.
	hud.whole_small = layout.shrink(n, n)
end

local function start(cm, state)
	M.on, M.state, M.one = true, state, cm.viewport
	M.min, M.max = cm.viewport.minimum_aspect, cm.viewport.maximum_aspect
	cm.viewport:limit_aspect_ratio(-1, -1)
	hud.guard(true)
	hud.open_whole(M.OVERLAY_LAYER + 9, state)
	base.shared.whole = hud.whole.world
	M.ship = ship.is(state)
	if M.ship then ship.open(state, hud.whole, hud.on_world, hud.WHOLE) end
	state.hud:destroy_all_gui_objects()
	-- A menu open over the whole screen closes: each player opens one in their view.
	if state.active_screen then state:pop_menu(state.active_screen.user_pad_number) end
	env.log("Eyes of Liberty: split screen on")
end

-- The views as the players of this frame need them. Runs before the game's camera update.
function M.sync(cm)
	local humans, state = wanted(cm)
	M.hold = false
	if M.on and (not humans or state ~= M.state or cm.viewport ~= M.one or ship.waits()) then
		local was, alive = M.state, state == M.state or state == nil
		if alive and M.close_menus(M.active, was) then return end
		M.stop(alive)
		if ship.show_waiting(was) then return end
	end
	if not humans then return end
	if not M.on then start(cm, state) end
	local was = {}
	for k, slot in ipairs(M.active) do was[k] = slot.player end
	local seats = layout.seats(humans, was)
	if M.close_menus({ unpack(M.active, #seats + 1) }, state) then return end
	for k = #M.active, #seats + 1, -1 do
		close_slot(M.active[k], state, true)
		M.active[k] = nil
	end
	local kbm = g("KEYBOARD_MOUSE_PAD_NUMBER")
	local mouse, keyboard = layout.mouse_seat(seats, kbm)
	local others = {}
	for k, h in ipairs(seats) do
		local slot = slot_at(k)
		if slot.player ~= nil and slot.player ~= h.index and slot.menu then
			menu.with(slot, state, function() state:pop_menu(M.ship or slot.pad) end)
			ship.leave(slot, state)
		end
		slot.player, slot.record, slot.pad = h.index, h.record, h.pad
		slot.unit = env.api.game.avatar(h.record)
		slot.mouse = k == mouse
		if not slot.overlay then
			M.active[k] = slot
			if k > 1 then open_view(slot, cm) else slot.cm = cm end
			open_overlay(slot)
			hud.open(slot, state)
			menu.open(slot, state)
			M.rects_key = nil
		end
		slot.on = true
		if k > 1 then
			follow_view(slot, cm.viewport)
			slot.env.off = env.off
			slot.camera.enabled = env.camera.enabled
			slot.camera.mode = env.camera.mode
			others[#others + 1] = slot.env
		end
	end
	base.shared.keyboard, base.shared.slots = keyboard and M.active[mouse] or nil, M.active
	env.others = others
	place_views(cm.viewport)
	for k, slot in ipairs(M.active) do
		if k > 1 and not slot.map and not slot.view:is_active() then slot.view:set_active(true) end
	end
end

-- Each view hears what is around it.
local poses = {}
local function listen(cm)
	local C = g("Camera")
	for k = #poses, #M.active + 1, -1 do poses[k] = nil end
	for k, slot in ipairs(M.active) do
		local cam = slot.cm.viewport:get_camera()
		poses[k] = k == 1 or C.local_pose(cam)
	end
	sound.views(cm.timpani_world, poses)
end

function M.slot_of_pad(pad)
	for _, slot in ipairs(M.active) do if slot.pad == pad then return slot end end
	return nil
end

function M.start(e)
	env = e
	-- Whether the views come back after a menu for everybody.
	function env.splits()
		return not env.off and env.config.get("split_screen") ~= false and M.has_template() and (not M.failed or M.failed ~= env.api.game.state())
	end
	if not (env.api and env.api.game and env.api.game.avatar) then return end
	local V = env.VIEW
	base.env = env
	base.art = obsidian.module("src/art")

	-- Last of the hooks on the camera update, so around all of them.
	obsidian.hook("CameraManager", "update", function(original, self, dt, ...)
		local ok, err = pcall(M.sync, self)
		if not ok then
			hud.report("views", err)
			M.failed = env.api.game.state()
			if M.on then M.stop(true) end
		end
		if not M.on or M.hold then
			M.hud_late = nil
			return original(self, dt, ...)
		end
		for k = 2, #M.active do M.active[k].camera.before() end
		local r = scoped.pack(original(self, dt, ...))
		-- The game's rules about the edges of the screen measure the whole window (src/frustum.lua).
		self.screen_resolution.width, self.screen_resolution.height = g("Application").resolution()
		local shown, why = pcall(fx.follow, self, env.camera, M.active)
		if not shown then hud.report("effects", why) end
		for k = 2, #M.active do
			local slot = M.active[k]
			slot.camera.after(slot.env, slot.cm, dt, true)
		end
		local heard, err = pcall(listen, self)
		if not heard then hud.report("sound", err) end
		-- The ship draws the HUD before the camera update, so the marks would sit where they were a frame ago.
		local late = M.hud_late
		M.hud_late = nil
		if late then
			env.camera.hud_now = true
			local drawn, why = pcall(hud.frame, M.active, late[1], late[2], late[3])
			env.camera.hud_now = false
			if not drawn then hud.report("HUD", why) end
		end
		return unpack(r, 1, r.n)
	end, V)

	local function run(list_name)
		return function(...)
			if not M.on then return end
			for k = 2, #M.active do
				for _, fn in ipairs(M.active[k][list_name]) do
					local ok, err = pcall(fn, ...)
					if not ok then hud.report("frame " .. k, err) end
				end
			end
		end
	end
	obsidian.on_frame(run("frames"), V)
	obsidian.on_frame(run("part_frames"), env.part("throw_range"))

	-- The bars between the views.
	local ui = obsidian.ui
	local kit = type(ui) == "table" and type(ui.canvas) == "function" and ui.canvas("eyesofliberty_split", { layer = 1 }) or nil
	local black = { 0, 0, 0, 255 }
	if kit then
		obsidian.on_frame(function()
			if not M.on then return end
			for _, b in ipairs(M.bars or {}) do kit:rect(b.x, b.y, b.w, b.h, black) end
		end, V)
	end

	hud.start(env)
	-- After the script that defines Hud: an early Hud of the game's has an update that is written over.
	obsidian.on_require("lua/hud/hud", function()
		obsidian.hook("Hud", "update", function(original, self, dt, players, ...)
			if not M.on or self ~= M.state.hud then return original(self, dt, players, ...) end
			if M.ship then M.hud_late = { self, dt, players } return end
			hud.frame(M.active, self, dt, players)
		end, V)
	end)

	-- Menus.
	obsidian.hook("StateGame", "show_menu", function(original, self, name, params, ...)
		local slot = M.on and not menu.inside and self == M.state and type(params) == "table" and M.slot_of_pad(params.user_pad_number)
		if not slot then return original(self, name, params, ...) end
		if slot.menu then return end
		return menu.with(slot, self, original, self, name, params, ...)
	end, V)
	obsidian.hook("StateGame", "pop_menu", function(original, self, ...)
		local r = scoped.pack(original(self, ...))
		if M.on and self == M.state then
			for _, slot in ipairs(M.active) do
				if slot ~= menu.inside and slot.menu then pcall(menu.refocus, slot, self) end
			end
		end
		return unpack(r, 1, r.n)
	end, V)
	obsidian.hook("StateGame", "update", function(original, self, dt, ...)
		if not M.on or self ~= M.state then return original(self, dt, ...) end
		if hud.whole then hud.whole.gui_manager:update(dt) end
		for _, slot in ipairs(M.active) do
			if slot.menus then slot.menus.gui_manager:update(dt) end
		end
		local r = scoped.pack(original(self, dt, ...))
		if M.on and self == M.state and not self.wants_exit then
			local input = g("PadManager"):get_combined_inputs(g("InputComponent").INPUT_INTERFACE_NAME)
			for _, slot in ipairs(M.active) do
				local ok, err = pcall(menu.update, slot, self, dt, input)
				if not ok then hud.report("menu " .. slot.k, err) end
			end
		end
		return unpack(r, 1, r.n)
	end, V)
	obsidian.hook("StateGame", "post_update", function(original, self, dt, ...)
		if M.on and self == M.state then
			if hud.whole then hud.whole.gui_manager:post_update(dt) end
			for _, slot in ipairs(M.active) do
				if slot.menus then slot.menus.gui_manager:post_update(dt) end
			end
		end
		return original(self, dt, ...)
	end, V)
	-- The same on the ship, where the menus run after the whole update: they stand over all of it.
	obsidian.hook("StateMenu", "update", function(original, self, dt, ...)
		if not M.on or self ~= M.state then return original(self, dt, ...) end
		local input = g("PadManager"):get_combined_inputs(g("InputComponent").INPUT_INTERFACE_NAME)
		for _, slot in ipairs(M.active) do
			if slot.menus then slot.menus.gui_manager:update(dt, input) end
		end
		local r = scoped.pack(original(self, dt, ...))
		if M.on and self == M.state then
			ship.update(self, dt, input)
			if M.on then ship.look(self) end
		end
		return unpack(r, 1, r.n)
	end, V)
	obsidian.hook("StateMenu", "post_update", function(original, self, dt, ...)
		if M.on and self == M.state then
			for _, slot in ipairs(M.active) do
				if slot.menus then slot.menus.gui_manager:post_update(dt) end
			end
		end
		return original(self, dt, ...)
	end, V)
	obsidian.hook("StateMenu", "on_exit", function(original, self, ...)
		if M.on then M.stop(true) end
		M.failed = false
		return original(self, ...)
	end, V)
	ship.start(env, M)
	-- The mission ends: the views go before the world they show.
	obsidian.hook("StateGame", "on_exit", function(original, self, ...)
		if M.on then M.stop(false) end
		M.failed = false
		return original(self, ...)
	end, V)
end

return M
