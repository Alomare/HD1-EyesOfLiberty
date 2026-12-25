-- Compass: in third person, a strip at the top of the screen in the look of Helldivers Arcade's level
-- bar (the HUD's basicbox_01 panel, 560 design pixels wide), thinner. It scrolls with the camera's
-- heading: white letters N, E, S and W on the cardinal points, smaller NE, SE, SW and NW on the 45s, and
-- a faint short line every TICK degrees between. The heading in degrees shows
-- under the strip in the game's body font. Objectives found on the map show at their bearing from the Helldiver, at any distance, with
-- their map icon in the map's colour: white, grey once complete or while not available yet (the
-- extraction), red when failed. One still hidden in a search zone doesn't show. The places suitcases
-- and escorts go to show too, as on the map. The Helldiver who carries a suitcase or leads civilians has
-- the bunker in bright yellow, a line from the middle of the strip to it, and no icon for the suitcase in
-- hand. An artillery shell is carried like a suitcase but goes to its cannon, which is marked instead. Bearings run clockwise from north (+y), east being +x, as
-- on the game's map.
--
-- The panel, its letters and lines, and the map icons are drawn on the HUD's own gui (Hud.hd_gui, in
-- Hud.draw_plugins), as the game's map and the edge markers draw them: the canvas can't draw map icons,
-- and anything drawn by the canvas covers them (the canvas draws over the HUD's gui). The icons sit
-- over the letters, the grey and red ones under the white, and may stand out past the panel.
--
-- Options: compass (on), compass_width ("short", "medium", "wide": the strip and the degrees across it
-- grow together, so the letters keep their spacing), compass_opacity (the panel, 0 to 1, 0.8 by
-- default) and compass_angle (the heading in degrees).
--
-- Map markers: each player's marker on the map (the "map_ping" field of the player's game object, in
-- the map's own coordinates, { -1000, -1000 } for none) shows at its bearing for as long as it is on
-- the map, with the map's marker icon in the player's colour made lighter, outlined in black.
local slot = obsidian.module("src/slot")
local obsidian, g = slot.obsidian, slot.g
local radar = obsidian.module("src/radar")

local M = {}

M.W, M.H = 1920, 1080   -- design space, scaled and centred in the window
M.BOX = { w = 560, h = 30, top = 22, inset = 6 }
M.SPAN = 120            -- degrees across the strip at the medium width
M.WIDTHS = { short = 400, medium = 560, wide = 760 } -- design pixels, by the Compass width option
M.OPACITY = 0.8         -- the panel, by default
M.LETTER_SIZE = 20      -- design pixels
M.LETTER_LAYER = 468    -- the letters and lines on the HUD's gui: over the panel, under the icons
M.FONT = { path = "fonts/handel_normal", material = "handel_normal" } -- the canvas's body_large
M.TICK = 5              -- degrees between ticks
M.ICON = 31             -- objective icon, design pixels
M.TICK_SHORT = 6        -- design pixels, a line
M.LINE_LAYER = 470      -- the line to the bunker, over the letters and under the icons
M.ICON_LAYER = 471      -- the map icons on the HUD's gui, over the panel (PANEL_LAYER)
M.PANEL_LAYER = 466
M.HEADING_SIZE = 22     -- design pixels
M.TICK_COLOR = "#ffffff58"
M.LAYER = 465           -- under the hurt indicator (470)
M.TINT = "#ffffffcc"    -- the box, as the Arcade bar
M.FRAME = "#0e0e0dc0"   -- the outline
M.FRAME_W = 1           -- design pixels, the same on all four sides
M.GUIDE = { 255, 224, 32 } -- the bunker of the one who carries or leads, and the line to it
M.GUIDE_DOT, M.GUIDE_GAP, M.GUIDE_LINE = 5, 5, 2.5 -- design pixels: the dot across, the gap after it, the line's height
M.CARRY_NEAR = 6        -- metres from the Helldiver, the most the place of the suitcase in hand can be off
M.GOLD = "#ffc433"
M.WHITE = "#ffffffff"
M.LETTERS = { [0] = "N", [90] = "E", [180] = "S", [270] = "W" }
M.BETWEEN = { [45] = "NE", [135] = "SE", [225] = "SW", [315] = "NW" }
M.BETWEEN_SIZE = 16     -- design pixels, the letters between the cardinal points
M.CAP_MID = 0.35        -- the middle of a capital over the baseline, as a share of the size, unmeasured
M.BOX_UV = { 0.25, 0.15, 0.75, 0.85 } -- inside the picture's own border, which made the top look thicker
M.PING_ICON = "map_marker_ping"
M.DROP_ICON = "icon_map_objective_bunker_01"
M.CANNON_ICON = "icon_map_objective_artillery_01"
-- Hud.objective_colors, by an objective's state; pending is white (no colour). The state "hidden" is an
-- objective that isn't available yet, not one still to be found (objective_hidden_data).
M.STATE_COLORS = { complete = { 128, 128, 128 }, hidden = { 128, 128, 128 }, failed = { 220, 50, 50 } }
M.ARROW = 8             -- design pixels, a triangle at an end, from its back to its tip
M.ARROW_EDGE = 1.5      -- design pixels of black around it
M.ARROW_GAP = 5         -- design pixels from the compass to its back
M.PING = 24             -- design pixels, a map marker
M.PING_LIGHT = 0.45     -- the player's colour this far toward white
M.PING_EDGE = 1.5       -- design pixels of black around a map marker

local atan2, deg, floor = math.atan2, math.deg, math.floor

-- Pure parts ----------------------------------------------------------------------------------------

-- The bearing of a direction over the ground, degrees from 0 to 360 clockwise from north.
function M.bearing(dx, dy)
	return deg(atan2(dx, dy)) % 360
end

-- The signed gap from bearing a to bearing b, -180 to 180: positive is clockwise (to the right).
function M.gap(a, b)
	return (b - a + 180) % 360 - 180
end

-- The strip's width in design pixels and the degrees across it, for the Compass width option.
function M.size(width)
	local w = M.WIDTHS[width] or M.WIDTHS.medium
	return w, M.SPAN * w / M.WIDTHS.medium
end

-- Where a bearing sits across a trough `width` wide for a heading: pixels from the trough's middle,
-- and whether it's inside the span (degrees across, M.SPAN when left out).
function M.place(heading, bearing, width, span)
	span = span or M.SPAN
	local g = M.gap(heading, bearing)
	return g / span * width, math.abs(g) <= span / 2
end

-- The marks inside the span for a heading: { bearing, kind, label } with kind "letter", "between" (the
-- 45s between the letters, with their label) or "tick".
function M.marks(heading, span)
	span = span or M.SPAN
	local out = {}
	local first = floor((heading - span / 2) / M.TICK) * M.TICK
	for b = first, heading + span / 2 + M.TICK, M.TICK do
		local d = b % 360
		if math.abs(M.gap(heading, d)) <= span / 2 then
			if M.LETTERS[d] then out[#out + 1] = { d, "letter", M.LETTERS[d] }
			elseif M.BETWEEN[d] then out[#out + 1] = { d, "between", M.BETWEEN[d] }
			else out[#out + 1] = { d, "tick" } end
		end
	end
	return out
end

-- The objectives to show from a MissionManager's list, as Hud.draw_map has them: found (no
-- objective_hidden_data) and not kept off the map, each place once ({ x, y, icon, color, dim }). The
-- state of a place comes before the objective's. color is nil for white; dim is true for the others.
-- unbox turns a stored position into a vector.
function M.objectives(list, unbox)
	local out = {}
	for _, o in ipairs(list or {}) do
		if type(o) == "table" and o.icon and o.objective_hidden_data == nil and not o.hide and not o.hide_on_map
			and type(o.position) == "table" then
			for _, box in ipairs(o.position) do
				local ok, p = pcall(unbox, box)
				if ok and p then
					local color = M.STATE_COLORS[type(box) == "table" and box.state or o.state]
					out[#out + 1] = { x = p.x, y = p.y, icon = o.icon, color = color, dim = color and true or nil, type = o.type }
				end
			end
		end
	end
	return out
end

-- Where suitcases and escorts go, as Hud.draw_map has them, in the form of M.objectives: every drop
-- point of a mission with a carry or an escort objective, white while a suitcase is carried or an
-- escort is under way, grey otherwise. A carried thing that names where it goes (an artillery shell, to
-- its cannon) doesn't count: no bunker takes it. slaves(name): the entities of a component, unit to context.
function M.drop_points(list, slaves, alive, position)
	local wanted = false
	for _, o in ipairs(list or {}) do
		if type(o) == "table" and (o.type == "objective_carry_object" or o.type == "objective_escort") then wanted = true end
	end
	local out = {}
	if not wanted then return out end
	local function any(name, test)
		for _, ctx in pairs(slaves(name) or {}) do
			local st = type(ctx) == "table" and ctx.state
			if type(st) == "table" and st.mission_state == "pending" and test(st) then return true end
		end
		return false
	end
	local under_way = any("objective_carry_object", function(st)
		return st.carrier ~= nil and alive(st.carrier) and not (st.intended_drop_off_unit ~= nil and alive(st.intended_drop_off_unit))
	end)
		or any("objective_escort", function(st) return st.enabled end)
	local color = not under_way and M.STATE_COLORS.hidden or nil
	for unit in pairs(slaves("droppoint") or {}) do
		local p = alive(unit) and position(unit)
		if p then out[#out + 1] = { x = p.x, y = p.y, icon = M.DROP_ICON, color = color, dim = color and true or nil, unit = unit } end
	end
	return out
end

-- What `me` brings somewhere: "carry" for a suitcase or an artillery shell in hand, "lead" for civilians
-- who follow, or nil, and the unit it goes to when the game names one: the cannon, for a shell. avatars: the units of all Helldivers. Only the host
-- knows who a civilian follows; elsewhere it is the Helldiver nearest to them.
function M.burden(slaves, me, avatars, alive, position)
	for _, ctx in pairs(slaves("objective_carry_object") or {}) do
		local st = type(ctx) == "table" and ctx.state
		if type(st) == "table" and st.mission_state == "pending" and st.carrier == me then
			local to = st.intended_drop_off_unit
			return "carry", to ~= nil and alive(to) and to or nil
		end
	end
	for unit, ctx in pairs(slaves("npc_escort") or {}) do
		local st = type(ctx) == "table" and ctx.state
		if type(st) == "table" and st.following_unit and not st.in_goal and alive(unit)
			and not (st.health_state and st.health_state.is_dead) then
			local leader = st.follow_unit
			if leader == nil then
				local at, best = position(unit), nil
				for _, a in ipairs(avatars) do
					if alive(a) then
						local p = position(a)
						local d = (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2
						if not best or d < best then best, leader = d, a end
					end
				end
			end
			if leader == me then return "lead" end
		end
	end
	return nil
end

-- Marks the bunker to go to among the drop points (`to`, or the nearest to `at` when `to` is nil) and
-- answers it, or nil when it isn't one of them.
function M.guide(drops, to, at)
	local found, best = nil, nil
	for _, d in ipairs(drops) do
		local far = (d.x - at.x) ^ 2 + (d.y - at.y) ^ 2
		if to ~= nil then
			if d.unit == to then found = d break end
		elseif not best or far < best then found, best = d, far end
	end
	if found then found.color, found.dim, found.guide = M.GUIDE, nil, true end
	return found
end

-- Marks the cannon at `at`, where the shell in hand goes, among the places, and answers it. One not
-- among them (still in its search zone) is added.
function M.guide_cannon(places, at)
	local found = nil
	for _, o in ipairs(places) do
		if o.type == "objective_interact_object" and (o.x - at.x) ^ 2 + (o.y - at.y) ^ 2 <= 1 then found = o break end
	end
	if not found then
		found = { x = at.x, y = at.y, icon = M.CANNON_ICON }
		places[#places + 1] = found
	end
	found.color, found.dim, found.guide = M.GUIDE, nil, true
	return found
end

-- Takes the suitcase in hand off the places: the carry objective's one nearest to `at`.
function M.drop_carried(places, at)
	local best, index = M.CARRY_NEAR ^ 2, nil
	for i, o in ipairs(places) do
		if o.type == "objective_carry_object" and not o.dim then
			local d = (o.x - at.x) ^ 2 + (o.y - at.y) ^ 2
			if d <= best then best, index = d, i end
		end
	end
	if index then table.remove(places, index) end
end

-- The line from the middle of the strip toward an icon `off` pixels away (tw: the strip's width; the
-- other sizes in pixels): the left end and the length, or nil with the icon on the middle.
function M.guide_line(off, tw, icon, dot, gap)
	local side = off < 0 and -1 or 1
	local from, to = dot / 2 + gap, math.min(math.abs(off) - icon / 2, tw / 2)
	if to - from < 1 then return nil end
	return side < 0 and -to or from, to - from
end

-- A map marker in the map's coordinates back to the world, over the ground: the inverse of the HUD's
-- world to map turn (hud.lua fn_2): the level's middle (width and height in cells of 24 m, halved)
-- taken off, a turn of 45 degrees, then 2 * k, with k = min(350 / (map_w * 48), 350 / (map_h * 48)) at a
-- map zoom of 1. map_w and map_h: the level's map_size.
function M.ping_world(ping, level_w, level_h, map_w, map_h)
	local k = math.min(350 / (map_w * 48), 350 / (map_h * 48))
	local x, y = ping[1] / (2 * k), ping[2] / (2 * k)
	local c = math.sqrt(0.5)
	return { x = x * c + y * c + level_w * 12, y = -x * c + y * c + level_h * 12 }
end

-- The world over the ground to the map's coordinates, as the HUD turns it (for tests).
function M.ping_map(p, level_w, level_h, map_w, map_h)
	local k = math.min(350 / (map_w * 48), 350 / (map_h * 48))
	local x, y = p.x - level_w * 12, p.y - level_h * 12
	local c = math.sqrt(0.5)
	return { (x * c - y * c) * 2 * k, (x * c + y * c) * 2 * k }
end

-- Whether a stored map marker is one: { -1000, -1000 } is none.
function M.has_ping(ping)
	return type(ping) == "table" and type(ping[1]) == "number" and type(ping[2]) == "number"
		and not (ping[1] == -1000 and ping[2] == -1000)
end

-- The players' markers on the map now: { index, x, y, color (lighter), base (the player's colour),
-- ping (the map's coordinates) } each, from the HUD kept in M.hud.
function M.map_pings()
	local out = {}
	local hud = M.hud
	local level = type(hud) == "table" and (hud.generated_level or hud.custom_level)
	local V2A, GS = rawget(_G, "Vector2Aux"), rawget(_G, "GameSettings")
	if not (type(hud) == "table" and type(hud.players) == "table" and type(level) == "table" and V2A
		and type(level.width) == "number") then return out end
	local ok_m, msize = pcall(V2A.unbox, level.map_size)
	if not (ok_m and msize) then return out end
	for i, player in ipairs(hud.players) do
		local got, ping = pcall(function()
			if not player.player_go:exists() then return nil end
			return player.player_go:get("map_ping")
		end)
		if got and M.has_ping(ping) then
			local at = M.ping_world(ping, level.width, level.height, msize.x, msize.y)
			local pc = GS and GS.player_colors and GS.player_colors[i]
			local base = type(pc) == "table" and { pc.y or 255, pc.z or 255, pc.w or 255 } or { 255, 255, 255 }
			out[#out + 1] = { index = i, x = at.x, y = at.y, color = M.lighter(base, M.PING_LIGHT), base = base,
				ping = { ping[1], ping[2] } }
		end
	end
	return out
end

-- A colour { r, g, b } made lighter by `f` toward white.
function M.lighter(c, f)
	local function l(v) return math.floor(v + (255 - v) * f + 0.5) end
	return { l(c[1]), l(c[2]), l(c[3]) }
end

-- The heading as shown under the strip: whole degrees, 0 to 359. No degree sign: the game's body font
-- has none.
function M.heading_text(heading)
	return tostring(floor(heading + 0.5) % 360)
end

-- The game -----------------------------------------------------------------------------------------

-- What to draw this frame on the HUD's gui, in window pixels: the panel ({ x, y, w, h, s }) and the map icons ({ icon, x, y, size, alpha, color, edge } each: color { r, g, b } or white,
-- edge the black outline in pixels or none).
M.icons = nil
M.line = nil            -- the line to the bunker: { x, y, w, h }
M.panel = nil
M.marks_out = nil       -- the strip's letters and lines this frame: { kind, x, y, ... } each
M.hud = nil             -- the HUD, kept from Hud.draw_plugins, for the players' map markers
M.world_icons = nil     -- icons src/ping.lua puts over the level this frame, in the same form
M.WORLD_LAYER = 460     -- under the compass

-- A colour "#rrggbb" or "#rrggbbaa" as the engine's Color (alpha first).
function M.color(hex, C)
	local r, g, b = tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
	local a = #hex >= 9 and tonumber(hex:sub(8, 9), 16) or 255
	return C(a, r, g, b)
end

-- The width of a label at a size, and the height of its middle over the baseline: measured once per
-- label and size (sizes change only with the window).
local measured = {}
function M.measure(G, raw, text, size)
	local by = measured[size]
	if not by then
		by = {}
		measured[size] = by
	end
	local got = by[text]
	if got then return got[1], got[2] end
	local width, mid = size * 0.6, size * M.CAP_MID
	if G.text_extents then
		local ok, low, high = pcall(G.text_extents, raw, text, M.FONT.path, size)
		if ok and low and high then
			width = high.x - low.x
			if high.y > low.y then mid = (low.y + high.y) / 2 end
		end
	end
	by[text] = { width, mid }
	return width, mid
end

-- The letters and lines of the strip, on the HUD's gui. A letter is centred on (m.x, m.y).
local function draw_marks(gui, marks, V2, V3, C)
	local G = rawget(_G, "Gui")
	local raw = gui.gui
	for _, m in ipairs(marks) do
		if m.kind == "tick" then
			gui:rect(V3(m.x, m.y, M.LETTER_LAYER), V2(m.w, m.h), M.color(m.color, C))
		elseif raw and G and G.text then
			local width, mid = M.measure(G, raw, m.text, m.size)
			local left, base = m.x - width / 2, m.y - mid
			-- A letter crossing an end of the strip isn't drawn, as the canvas's clip dropped it.
			if not ((m.lo and left < m.lo) or (m.hi and left + width > m.hi)) then
				local d = math.max(1, floor(m.size / 14))
				G.text(raw, m.text, M.FONT.path, m.size, M.FONT.material, V3(left + d, base - d, M.LETTER_LAYER), C(192, 0, 0, 0))
				G.text(raw, m.text, M.FONT.path, m.size, M.FONT.material, V3(left, base, M.LETTER_LAYER + 1), M.color(m.color, C))
			end
		end
	end
end

-- Draws M.panel, M.marks_out and M.icons on the HUD's gui, at window pixels.
function M.draw_icons(hud)
	local list, gui, panel = M.icons, hud and hud.hd_gui, M.panel
	local extra = M.world_icons
	if not (gui and (panel or (list and #list > 0) or (extra and #extra > 0))) then return end
	local V2, V3, C = rawget(_G, "Vector2"), rawget(_G, "Vector3"), rawget(_G, "Color")
	gui:set_ignore_position_scale(true)
	gui:set_ignore_size_scale(true)
	local ok, err = pcall(function()
		if panel then
			local x, y, w, h, f = panel.x, panel.y, panel.w, panel.h, math.max(1, floor(M.FRAME_W * panel.s + 0.5))
			local fill = floor(255 * math.max(0, math.min(1, panel.opacity or M.OPACITY)) + 0.5)
			if fill > 0 then
				gui:image("basicbox_01", V3(x, y, M.PANEL_LAYER), V2(w, h), C(fill, 255, 255, 255),
					V2(M.BOX_UV[1], M.BOX_UV[2]), V2(M.BOX_UV[3], M.BOX_UV[4]))
			end
			local frame = M.color(M.FRAME, C)
			gui:rect(V3(x, y, M.PANEL_LAYER + 1), V2(w, f), frame)
			gui:rect(V3(x, y + h - f, M.PANEL_LAYER + 1), V2(w, f), frame)
			gui:rect(V3(x, y, M.PANEL_LAYER + 1), V2(f, h), frame)
			gui:rect(V3(x + w - f, y, M.PANEL_LAYER + 1), V2(f, h), frame)
			if M.marks_out then draw_marks(gui, M.marks_out, V2, V3, C) end
			local line = M.line
			if line then gui:rect(V3(line.x, line.y, M.LINE_LAYER), V2(line.w, line.h), C(255, M.GUIDE[1], M.GUIDE[2], M.GUIDE[3])) end
		end
		-- An icon cut to lo..hi across (the inside of the strip), when it has them.
		local function image(i, x, y, z, color)
			local left, w = x, i.size
			local u0, u1 = 0, 1
			if i.lo and left < i.lo then u0 = (i.lo - left) / i.size end
			if i.hi and left + w > i.hi then u1 = 1 - (left + w - i.hi) / i.size end
			if u1 - u0 <= 0.01 then return end
			gui:image(i.icon, V3(left + u0 * i.size, y, z), V2(i.size * (u1 - u0), i.size), color, V2(u0, 0), V2(u1, 1))
		end
		local function each(items, layer)
			for _, i in ipairs(items or {}) do
				local c = i.color or { 255, 255, 255 }
				local x, y = i.x - i.size / 2, i.y - i.size / 2
				local z = layer
				if i.edge then
					local black = C(i.edge_alpha or i.alpha, 0, 0, 0)
					for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 0.7, 0.7 }, { -0.7, 0.7 }, { 0.7, -0.7 }, { -0.7, -0.7 } }) do
						image(i, x + d[1] * i.edge, y + d[2] * i.edge, z, black)
					end
					z = z + 1
				end
				image(i, x, y, z, C(i.alpha, c[1], c[2], c[3]))
			end
		end
		each(list, M.ICON_LAYER)
		each(extra, M.WORLD_LAYER)
	end)
	gui:set_ignore_position_scale(false)
	gui:set_ignore_size_scale(false)
	if not ok then error(err, 0) end
end

M.WIDEST = 0.94         -- the most of a view the strip takes across

-- How many pixels a unit of the 1920 by 1080 layout is, and how far the layout stands from the top edge.
-- In split screen both come from the whole window, times the size of the view's marks (split_layout.shrink).
function M.scale(w, h)
	if slot.on then
		local W, H = g("Application").resolution()
		if type(W) == "number" and type(H) == "number" and W > 0 and H > 0 then w, h = W, H end
	end
	local s = math.min(w / M.W, h / M.H)
	return s * (slot.small or 1), (h - M.H * s) / 2
end

-- Whether the HUD shows: not paused, no menu over it, the map shut, no photo being taken. The pings
-- (src/ping.lua) ask the same.
function M.shown(api)
	local ui = obsidian.ui
	if radar.paused and radar.paused(api) then return false end
	if type(ui) == "table" and ui.current then
		local ok, cur = pcall(ui.current)
		if ok and type(cur) == "table" and cur.screen ~= "hud" then return false end
	end
	if radar.map_hides(api, M.config) then return false end
	if api.capture and api.capture.busy then
		local ok, busy = pcall(api.capture.busy)
		if ok and busy then return false end
	end
	return true
end

function M.start(env)
	M.config = env.config
	local ui = obsidian.ui
	if type(ui) ~= "table" or type(ui.canvas) ~= "function" then return end
	local kit = ui.canvas("eyesofliberty_compass", { layer = M.LAYER })
	if not kit then return end
	local on = env.config.get("compass") ~= false
	if env.config.on_change then env.config.on_change("compass", function(v) on = v ~= false end) end


	local p0 = nil
	local function draw(api)
		local view = env.view
		local cm = g("CameraManager")
		if not (view and view.forward and cm and cm.viewport) then return end
		-- The HUD's gui counts from the corner of the view, the canvas from the window's (x0, y0).
		local w, h, x0, y0 = cm.viewport:window()
		if not (w and h and w > 0 and h > 0) then return end
		x0, y0 = x0 or 0, y0 or 0
		local s, room = M.scale(w, h)
		local B = M.BOX
		local config = env.config
		local box_w, span = M.size(config.get("compass_width"))
		-- A view too narrow for the strip shows less of it, at the same size.
		local most = w * M.WIDEST / s
		if box_w > most then box_w, span = most, span * most / box_w end
		local opacity = tonumber(config.get("compass_opacity")) or M.OPACITY
		local bw, bh = box_w * s, B.h * s
		local x, y = (w - bw) / 2, h - room - (B.top + B.h) * s
		-- Whole pixels, so the outline is as thick on every side.
		x, y, bw, bh = floor(x + 0.5), floor(y + 0.5), floor(bw + 0.5), floor(bh + 0.5)
		M.panel = { x = x, y = y, w = bw, h = bh, s = s, opacity = opacity }
		local tx, tw = x + B.inset * s, bw - 2 * B.inset * s
		local mid, cy = tx + tw / 2, y + bh / 2
		local heading = M.bearing(view.forward.x, view.forward.y)

		local marks = {}
		for _, m in ipairs(M.marks(heading, span)) do
			local px = mid + M.place(heading, m[1], tw, span)
			if m[2] == "letter" or m[2] == "between" then
				local size = (m[2] == "letter" and M.LETTER_SIZE or M.BETWEEN_SIZE) * s
				marks[#marks + 1] = { kind = "letter", text = m[3], x = px, y = cy, size = size, color = M.WHITE, lo = tx, hi = tx + tw }
			elseif px - s >= tx and px + s <= tx + tw then
				local len = M.TICK_SHORT * s
				marks[#marks + 1] = { kind = "tick", x = px - s, y = cy - len / 2, w = 2 * s, h = len, color = M.TICK_COLOR }
			end
		end
		M.marks_out = marks

		-- Objectives and map markers at their bearing. Near an end of the strip an icon slides out of it,
		-- cut at the inside of the frame; one past the end isn't drawn, and a small white triangle outside
		-- the compass on that side points the way. The grey and red ones don't light it: there are
		-- always some once an objective is done.
		local me = api.game.my_unit and api.game.my_unit()
		local st = api.game.state and api.game.state()
		local mm = type(st) == "table" and st.mission_manager
		local V3A = g("Vector3Aux")
		local icons = {}
		local out_left, out_right = false, false
		local guide_off = nil
		local function add(icon, at, size, color, edge_px)
			local off, inside = M.place(heading, M.bearing(at.x - p0.x, at.y - p0.y), tw, span)
			if not inside and not at.dim then
				local how = at.guide and "guide" or true
				if off < 0 then out_left = out_left == "guide" and out_left or how else out_right = out_right == "guide" and out_right or how end
			end
			if at.guide then guide_off = off end
			if math.abs(off) < tw / 2 + size / 2 then
				icons[#icons + 1] = { icon = icon, x = mid + off, y = cy, size = size, alpha = 255, color = color, edge = edge_px,
					lo = tx, hi = tx + tw }
			end
		end
		if me then
			p0 = g("Unit").world_position(me, 0)
			if mm and mm.get_objectives and V3A then
				local U = g("Unit")
				local list = mm:get_objectives()
				local places = M.objectives(list, V3A.unbox)
				local function slaves(name) return api.game.slaves and api.game.slaves(name) end
				local alive, position = function(u) return U.alive(u) end, function(u) return U.world_position(u, 0) end
				local ok, drops = pcall(M.drop_points, list, slaves, alive, position)
				-- Shells aren't objectives, so a mission with a cannon may have no drop points.
				if ok and (#drops > 0 or next(slaves("objective_carry_object") or {}) ~= nil) then
					local avatars = {}
					for i, a in ipairs(api.game.all_avatars and api.game.all_avatars() or {}) do avatars[i] = a.unit end
					local got, burden, to = pcall(M.burden, slaves, me, avatars, alive, position)
					if got and burden and not M.guide(drops, to, p0) and to then M.guide_cannon(places, position(to)) end
					if got and burden == "carry" and not to then M.drop_carried(places, p0) end
				end
				for _, d in ipairs(ok and drops or {}) do places[#places + 1] = d end
				-- The grey and red ones first, the bunker to go to last.
				for pass = 1, 3 do
					for _, o in ipairs(places) do
						if (o.guide and 3 or o.dim and 1 or 2) == pass then add(o.icon, o, M.ICON * s, o.color) end
					end
				end
			end
			for _, mp in ipairs(M.map_pings()) do
				add(M.PING_ICON, mp, M.PING * s, mp.color, math.max(1, M.PING_EDGE * s))
			end
		end
		M.icons = icons
		if guide_off then
			local dot = M.GUIDE_DOT * s
			local from, long = M.guide_line(guide_off, tw, M.ICON * s, dot, M.GUIDE_GAP * s)
			if from then
				local thick = math.max(1, floor(M.GUIDE_LINE * s + 0.5))
				M.line = { x = mid + from, y = cy - thick / 2, w = long, h = thick }
				local pts, r = {}, dot / 2
				for i = 0, 11 do
					local a = i * math.pi / 6
					pts[#pts + 1], pts[#pts + 2] = x0 + mid + math.cos(a) * r, y0 + cy + math.sin(a) * r
				end
				kit:layer(M.LAYER + 4)
				kit:poly(pts, { M.GUIDE[1], M.GUIDE[2], M.GUIDE[3], 255 })
			end
		end

		-- A triangle outside each end of the compass with something past it, pointing out.
		kit:layer(M.LAYER + 4)
		local ts, te = M.ARROW * s, math.max(1, M.ARROW_EDGE * s)
		local sides = {}
		if out_left then sides[#sides + 1] = -1 end
		if out_right then sides[#sides + 1] = 1 end
		for _, side in ipairs(sides) do
			local guiding = (side < 0 and out_left or side > 0 and out_right) == "guide"
			local ax = x0 + (side < 0 and x - M.ARROW_GAP * s or x + bw + M.ARROW_GAP * s)
			local ay = y0 + cy
			local tip, back = ax + side * ts, ax
			local big = { tip + side * te * 1.6, ay, back - side * te, ay + ts * 0.8 + te * 1.6, back - side * te, ay - ts * 0.8 - te * 1.6 }
			local small = { tip, ay, back, ay + ts * 0.8, back, ay - ts * 0.8 }
			kit:poly(big, "#000000ff")
			kit:poly(small, guiding and { M.GUIDE[1], M.GUIDE[2], M.GUIDE[3], 255 } or M.WHITE)
		end
		-- The heading under the strip, left out with the Show view angle option off.
		if config.get("compass_angle") == false then return end
		kit:layer(M.LAYER + 4)
		local mx = x0 + mid
		local hs = M.HEADING_SIZE * s
		local d = math.max(1, floor(hs / 20))
		kit:text(M.heading_text(heading), mx + d, y0 + y - 6 * s - hs * 0.8 - d, { font = "body", size = hs, align = "center", color = "#000000c0" })
		kit:text(M.heading_text(heading), mx, y0 + y - 6 * s - hs * 0.8, { font = "body", size = hs, align = "center", color = M.WHITE })
	end

	obsidian.hook("Hud", "draw_plugins", function(original, self, ...)
		M.hud = self
		original(self, ...)
		if M.icons or M.world_icons then pcall(M.draw_icons, self) end
	end, env.VIEW)

	local warned, wait = false, 0
	obsidian.on_frame(function()
		M.icons, M.panel, M.marks_out, M.line = nil, nil, nil, nil
		if wait > 0 then wait = wait - 1 return end
		if not on or not env.state.active then return end
		local api = env.api
		if not (api and api.game and api.game.in_mission and api.game.in_mission()) then M.hud = nil return end
		if not M.shown(api) then return end
		local ok, err = pcall(draw, api)
		if not ok then
			M.icons, M.panel, M.marks_out, M.line = nil, nil, nil, nil
			wait = 300
			if not warned then
				warned = true
				env.log("Eyes of Liberty: compass: " .. tostring(err))
			end
		end
	end, env.VIEW)
end

return M
