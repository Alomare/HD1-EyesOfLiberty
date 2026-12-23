-- The game's top-down screen, kept for the game's rules while the third-person view is drawn.
--
-- CameraManager:is_position_inside_frustum decides gameplay, not only drawing: enemies and patrols
-- spawn and despawn outside it, a patrol raises the alarm only inside it, escort NPCs die after time off
-- it, the squad leash keeps players on one screen, a downed Helldiver gets up only inside it, and a
-- respawn waits for it. The game's own CameraManager.update keeps running under the third-person view
-- and keeps the top-down pose in CameraManager.position and .rotation, so these questions are answered
-- against that pose, as if the top-down camera were still drawn. Only the HUD's markers (Hud.draw_plugins)
-- ask about the view on screen.
--
-- The answer comes from the game's own two functions, which ask the viewport: while one of them runs,
-- ViewportProxy.world_to_viewport and ViewportProxy.screen_to_world answer for the top-down pose.
local slot = obsidian.module("src/slot")
local obsidian, g = slot.obsidian, slot.g
local rig = obsidian.module("src/rig")
local scoped = obsidian.module("src/scoped")

local M = {}

M.NAME_HEIGHT = 2.3   -- metres above the feet where a name card goes in the shoulder view
M.OFF = -100000       -- a screen place far outside any window, for points behind the camera

-- A camera in plain numbers: position, forward, right and up unit vectors, fov (vertical, radians).
-- The top-down camera never rolls, so right and up follow from forward.
function M.camera_from(position, forward, fov)
	local f = rig.normalize(forward) or { x = 0, y = 1, z = 0 }
	local r = rig.normalize({ x = f.y, y = -f.x, z = 0 }) or { x = 1, y = 0, z = 0 }
	-- up = right x forward
	local u = { x = r.y * f.z - r.z * f.y, y = r.z * f.x - r.x * f.z, z = r.x * f.y - r.y * f.x }
	return { position = position, forward = f, right = r, up = u, fov = fov }
end

-- What Camera.world_to_screen answers for this camera: x and y in pixels of a w by h viewport (y up
-- from the bottom), and the depth along forward. A point behind gets the mirrored place, as the
-- engine's does.
function M.project(cam, p, w, h)
	local d = rig.sub(p, cam.position)
	local depth = rig.dot(d, cam.forward)
	local ty = math.tan(cam.fov / 2)
	local tx = ty * w / h
	local z = depth
	if math.abs(z) < 1e-6 then z = 1e-6 end
	local sx = w / 2 * (1 + rig.dot(d, cam.right) / (z * tx))
	local sy = h / 2 * (1 + rig.dot(d, cam.up) / (z * ty))
	return sx, depth, sy
end

-- The point of the level at a place of the viewport (pixels) and a depth along forward.
function M.unproject(cam, x, y, depth, w, h)
	local ty = math.tan(cam.fov / 2)
	local tx = ty * w / h
	local nx, ny = x / (w / 2) - 1, y / (h / 2) - 1
	local p = rig.add(cam.position, cam.forward, depth)
	p = rig.add(p, cam.right, nx * depth * tx)
	return rig.add(p, cam.up, ny * depth * ty)
end

-- Where a point behind the camera goes on a w by h screen: far off screen on the side to turn to, as
-- if it stood in front (behind and to the right goes right), straight down for a point dead behind.
-- The game's off-screen marker of a player (Hud.draw_player_name_in_world, "icon_outofscreen_player_01")
-- clamps such a place to the edge of the screen and points at it.
function M.behind(cam, p, w, h)
	local d = rig.sub(p, cam.position)
	local dx, dy = rig.dot(d, cam.right), rig.dot(d, cam.up)
	if dx * dx + dy * dy < 1e-12 then dx, dy = 0, -1 end
	-- Just past the edge along the way, not far out: the game clamps x and y each on their own, so a
	-- point far out would slide into a corner.
	local t = math.huge
	if math.abs(dx) > 1e-9 then t = math.min(t, (w / 2) / math.abs(dx)) end
	if math.abs(dy) > 1e-9 then t = math.min(t, (h / 2) / math.abs(dy)) end
	t = t * M.PAST
	return w / 2 + dx * t, h / 2 + dy * t
end
M.PAST = 1.1          -- how far past the screen edge a point behind is put, as a share of the way there

-- Whether the HUD's markers are being drawn now (set by M.install), so a rule of the game is not.
M.drawing = function() return slot.shared.drawing == true end

-- The top-down pose the game's CameraManager keeps, as a camera.
function M.top_down(cm)
	local V3A, QA, Q = g("Vector3Aux"), g("QuaternionAux"), g("Quaternion")
	local p = V3A.unbox(cm.position)
	local f = Q.forward(QA.unbox(cm.rotation))
	return M.camera_from({ x = p.x, y = p.y, z = p.z }, { x = f.x, y = f.y, z = f.z }, cm.fov or math.rad(60))
end

-- Whether a name card is the one of the Helldiver the shoulder view follows.
-- While the Helldiver is down, that card carries the health and recovery bars, the only ones the game
-- shows then: it stays unless Better HUD is loaded, which draws its own.
function M.own_card(env, unit, remote, health)
	local view = env.view
	if not (env.state.active and not remote and view ~= nil and unit ~= nil and unit == view.avatar) then return false end
	if type(health) == "table" and health.is_downed and not M.better_hud() then return false end
	return true
end

-- Whether Better HUD is loaded, looked up once.
local better = nil
function M.better_hud()
	if better == nil then
		local ok, found = pcall(function() return obsidian.import and obsidian.import("alomare.betterhud") end)
		better = ok and type(found) == "table"
	end
	return better
end

-- The red of a downed player's name card, t from 0 to 1 over the heartbeat (Hud.draw_player_name_in_world).
function M.downed_rgb(health)
	local t = 1
	if type(health) == "table" and type(health.downed_heartbeat_interval) == "number"
		and type(health.downed_heartbeat_timer) == "number" then
		t = math.min((health.downed_heartbeat_interval - health.downed_heartbeat_timer) * 2, 1)
		if t < 0 then t = 0 end
	end
	return 200, 64 + 136 * t, 64 + 136 * t
end

-- Whether the game draws a name card as its off-screen marker: the same test as
-- Hud.draw_player_name_in_world, on info.screen_pos_immediate and the gui's screen size.
function M.card_off_screen(gui, info)
	local p = type(info) == "table" and info.screen_pos_immediate
	local res = gui.screen_resolution
	if not (p and res) then return false end
	return not (p.x > 0 and p.x < res.width and p.y > 0 and p.y < res.height)
end

-- Runs the game's name card of a downed player with its off-screen marker and name in that red. The
-- game draws the marker white and the name grey there; on screen it already reddens the name itself.
function M.downed_marker(gui, health, info, original, ...)
	if not M.card_off_screen(gui, info) then return original(...) end
	local r, gg, b = M.downed_rgb(health)
	local red = g("Color")(255, r, gg, b)
	local names = { "rotated_image", "update_text", "create_text" }
	local own, real = {}, {}
	for _, n in ipairs(names) do own[n], real[n] = rawget(gui, n), gui[n] end
	gui.rotated_image = function(s, icon, pos, size, angle, colour, ...)
		if icon == "icon_outofscreen_player_01" then colour = red end
		return real.rotated_image(s, icon, pos, size, angle, colour, ...)
	end
	gui.update_text = function(s, id, text, pos, colour, ...) return real.update_text(s, id, text, pos, red, ...) end
	gui.create_text = function(s, text, pos, colour, ...) return real.create_text(s, text, pos, red, ...) end
	local results = { pcall(original, ...) }
	for _, n in ipairs(names) do rawset(gui, n, own[n]) end
	if not results[1] then error(results[2], 0) end
	return unpack(results, 2, table.maxn(results))
end

-- Name cards fade out near the crosshair (the user, 2026-12-23): TAG_LEAST opaque with the crosshair on
-- the card, up to full TAG_FAR away from it. Pixels at 1080 lines, times the size of the view's marks.
M.TAG_LEAST = 0.1
M.TAG_TOUCH, M.TAG_FAR = 16, 90
M.TAG_UP = 21         -- layout units the card sits under its point (Hud.draw_player_name_in_world)

-- How opaque a card is with its nearest edge `d` pixels from the crosshair's middle. unit: the pixels of
-- one line at 1080.
function M.tag_alpha(d, unit)
	local t = (d / unit - M.TAG_TOUCH) / (M.TAG_FAR - M.TAG_TOUCH)
	return M.TAG_LEAST + (1 - M.TAG_LEAST) * math.max(0, math.min(1, t))
end

-- How far (x, y) is from the card of a player whose point is (px, py), the name w by h layout units at
-- scale s. 0 on the card.
function M.tag_distance(x, y, px, py, w, h, s)
	local dx = math.max(0, math.abs(x - px) - (w / 2 + 4) * s)
	local dy = math.max(0, math.abs(y - (py - M.TAG_UP * s)) - (h / 2 + 3) * s)
	return math.sqrt(dx * dx + dy * dy)
end

-- Runs the game's name card with everything it draws `alpha` as opaque.
local fading = 1
local function dim(c)
	if c == nil then return g("Color")(math.floor(255 * fading + 0.5), 255, 255, 255) end
	local a, r, gg, b = g("Quaternion").to_elements(c)
	return g("Color")(a * fading, r, gg, b)
end
local FADED = {
	image = function(of) return function(s, name, pos, size, c, ...) return of(s, name, pos, size, dim(c), ...) end end,
	rect = function(of) return function(s, pos, size, c, ...) return of(s, pos, size, dim(c), ...) end end,
	update_text = function(of) return function(s, id, text, pos, c, ...) return of(s, id, text, pos, dim(c), ...) end end,
	create_text = function(of) return function(s, text, pos, c, ...) return of(s, text, pos, dim(c), ...) end end,
}
function M.faded(gui, alpha, original, ...)
	fading = alpha
	local own = {}
	for n, wrap in pairs(FADED) do
		own[n] = rawget(gui, n)
		rawset(gui, n, wrap(gui[n]))
	end
	local r = scoped.pack(pcall(original, ...))
	for n in pairs(FADED) do rawset(gui, n, own[n]) end
	if not r[1] then error(r[2], 0) end
	return unpack(r, 2, r.n)
end

-- How opaque the card of `name` is now: 1 without a crosshair or with the card at the edge of the screen.
function M.tag_now(env, gui, info, name)
	local cross = env.state.crosshair
	local size = type(info) == "table" and type(info.sizes) == "table" and info.sizes[name]
	local cm = g("CameraManager")
	if not (cross and size and type(cm) == "table" and cm.viewport) or M.card_off_screen(gui, info) then return 1 end
	local p = info.screen_pos_immediate
	local _, h, x0, y0 = cm.viewport:window()
	local d = M.tag_distance(cross.x - (x0 or 0), cross.y - (y0 or 0), p.x, p.y, size[1] or 0, size[2] or 0, gui.ui_scale or 1)
	return M.tag_alpha(d, obsidian.module("src/radar").tall(h) / 1080)
end

-- Removes the text of a name card the game made already.
function M.drop_card(hud, info)
	local texts = type(info) == "table" and type(info.gui_objects) == "table" and info.gui_objects.texts
	local text = type(texts) == "table" and texts.in_world_name
	if text then
		hud.hd_gui:destroy_text(text)
		texts.in_world_name = nil
	end
end

function M.install(env)
	local state = env.state
	local asking = 0      -- inside the game's frustum functions, for the game's rules
	local drawing = false -- inside the HUD's markers, which follow the view on screen
	local cached, cached_frame = nil, nil

	local function top_down(cm)
		local frame = env.frame and env.frame() or 0
		if cached and cached_frame == frame then return cached end
		cached, cached_frame = M.top_down(cm), frame
		return cached
	end

	-- The game asks these many times a frame (spawns, patrols, the leash, HUD markers): no table and no
	-- closure per call. is_position_inside_frustum answers four values (camera_manager.lua 565), the
	-- other fewer; six leave room for more.
	local function rules(original, self, ...)
		if not state.active or drawing then return original(self, ...) end
		asking = asking + 1
		local ok, a, b, c, d, e, f = pcall(original, self, ...)
		asking = asking - 1
		if not ok then error(a, 0) end
		return a, b, c, d, e, f
	end
	obsidian.hook("CameraManager", "is_position_inside_frustum", rules, env.VIEW)
	obsidian.hook("CameraManager", "get_closest_position_outside_frustum", rules, env.VIEW)

	-- shared.drawing: any player's HUD of this computer (src/session.lua asks).
	local function draw_on() drawing, slot.shared.drawing = true, true end
	local function draw_off() drawing, slot.shared.drawing = false, false end
	obsidian.hook("Hud", "draw_plugins", function(original, ...)
		return scoped.around(draw_on, draw_off, original, ...)
	end, env.VIEW)

	local function ours(viewport)
		local cm = g("CameraManager")
		return asking > 0 and type(cm) == "table" and cm.viewport == viewport and cm.position and cm.rotation, cm
	end

	-- The size the game's rules measure the shared screen by: the viewport, but the whole window in split
	-- screen (src/split.lua keeps CameraManager.screen_resolution the same), so enemies come as near as
	-- with one view.
	local function screen_of(viewport)
		local w, h, x0, y0 = viewport:window()
		if slot.on then
			w, h = g("Application").resolution()
			x0, y0 = 0, 0
		end
		return w, h, x0, y0
	end

	-- Player name cards: Hud.pre_update_and_draw_hud projects the feet of each player once and draws the
	-- card just under that point. With names_above on, the shoulder view takes a point above the head.
	local naming = false
	local function name_on() naming = true end
	local function name_off() naming = false end
	obsidian.hook("Hud", "pre_update_and_draw_hud", function(original, ...)
		if not state.active or env.config.get("names_above") == false then return original(...) end
		return scoped.around(name_on, name_off, original, ...)
	end, env.VIEW)

	-- The player's own name card stays off in the shoulder view, where the Helldiver fills the middle of
	-- the screen; the cards of others stay. Hud.draw_player_name_in_world(dt, info, player, unit, health,
	-- shield, character, name, remote, colour) keeps the name as a text that lives on until destroyed.
	obsidian.hook("Hud", "draw_player_name_in_world", function(original, self, dt, info, player, unit, health, shield,
		character, name, remote, ...)
		if M.own_card(env, unit, remote, health) then
			pcall(M.drop_card, self, info)
			return
		end
		if state.active and type(self) == "table" and self.hd_gui then
			local ok, alpha = pcall(M.tag_now, env, self.hd_gui, info, name)
			if ok and alpha < 1 then
				return M.faded(self.hd_gui, alpha, original, self, dt, info, player, unit, health, shield, character, name, remote, ...)
			end
		end
		if state.active and type(health) == "table" and health.is_downed and type(self) == "table" and self.hd_gui then
			return M.downed_marker(self.hd_gui, health, info, original, self, dt, info, player, unit, health, shield,
				character, name, remote, ...)
		end
		return original(self, dt, info, player, unit, health, shield, character, name, remote, ...)
	end, env.VIEW)

	-- ViewportProxy.world_to_viewport answers Camera.world_to_screen as it is: x, depth, y. HUD plugins
	-- call it straight (the "!" over the crew on the ship, the busy box, interact prompts, the player name
	-- cards), so a point behind the shoulder camera, mirrored in front, goes far off screen here too, on
	-- the side to turn to (M.behind).
	local function seen(self, v, p)
		local cm = g("CameraManager")
		if state.active and v and type(v.y) == "number" and v.y <= 0 and type(cm) == "table" and cm.viewport == self then
			local view = env.view
			if p and view and view.position and view.forward then
				local w, h = self:window()
				local ok, x, y = pcall(M.behind, M.camera_from(view.position, view.forward, math.rad(view.fov or 70)),
					{ x = p.x, y = p.y, z = p.z }, w or 1920, h or 1080)
				if ok then return g("Vector3")(x, v.y, y) end
			end
			return g("Vector3")(M.OFF, v.y, M.OFF)
		end
		return v
	end
	obsidian.hook("ViewportProxy", "world_to_viewport", function(original, self, p, ...)
		if naming and asking == 0 and p then
			naming = false
			local up = g("Vector3")(p.x, p.y, p.z + M.NAME_HEIGHT)
			return seen(self, original(self, up, ...), up)
		end
		local yes, cm = ours(self)
		if not yes then
			if asking > 0 then return original(self, p, ...) end
			return seen(self, original(self, p, ...), p)
		end
		local w, h = screen_of(self)
		local sx, depth, sy = M.project(top_down(cm), { x = p.x, y = p.y, z = p.z }, w, h)
		return g("Vector3")(sx, depth, sy)
	end, env.VIEW)

	obsidian.hook("ViewportProxy", "screen_to_world", function(original, self, a, b, c, ...)
		local yes, cm = ours(self)
		if not yes or (b == nil and c == nil) then return original(self, a, b, c, ...) end
		local w, h, x0, y0 = screen_of(self)
		local p = M.unproject(top_down(cm), a - (x0 or 0), b - (y0 or 0), c, w, h)
		return g("Vector3")(p.x, p.y, p.z)
	end, env.VIEW)

	-- Points behind the third-person camera project mirrored in front of it. Callers that draw at
	-- world_to_screen (names, markers) get them far off screen instead, with the depth kept.
	-- Both answer the depth in z. Between a mission's end and the next CameraManager:init the manager
	-- keeps the destroyed viewport (destroy_object empties it and sets `destroyed`): the game's function
	-- would throw there, and the loader would count it against this mod, so the answer is nil instead (a
	-- mod asking through Obsidian API at the end of a mission switched Eyes of Liberty off after 10).
	local function off_screen(original, self, p, ...)
		if type(self) == "table" and type(rawget(self, "viewport")) == "table" and rawget(self.viewport, "destroyed") then
			return nil
		end
		local v = original(self, p, ...)
		if state.active and asking == 0 and v and type(v.z) == "number" and v.z <= 0 and type(self) == "table" then
			-- The view of another player of this computer has another camera.
			local cm = g("CameraManager")
			if type(cm) == "table" and cm.viewport ~= self.viewport then return v end
			local view = env.view
			if p and view and view.position and view.forward and type(self) == "table" and self.viewport then
				local ok, x, y = pcall(function()
					local w, h = self.viewport:window()
					return M.behind(M.camera_from(view.position, view.forward, math.rad(view.fov or 70)),
						{ x = p.x, y = p.y, z = p.z }, w, h)
				end)
				if ok and x then return g("Vector3")(x, y, v.z) end
			end
			return g("Vector3")(M.OFF, M.OFF, v.z)
		end
		return v
	end
	obsidian.hook("CameraManager", "world_to_screen", off_screen, env.VIEW)
	obsidian.hook("CameraManager", "world_to_viewport", off_screen, env.VIEW)

	M.asking = function() return asking > 0 end
end

return M
