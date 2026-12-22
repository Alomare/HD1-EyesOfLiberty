-- Alarm: while an alarm is up, the game puts a red overlay on the camera (the camera particle
-- "effects/camera_alarm", from the flow callback camera_particles_start, on every machine). The
-- particle is sized for the top-down view, and widened for the shoulder view (src/camera.lua) it
-- still came out shrunk now and then. So in third person the game's overlay is kept out of sight
-- (linked at a scale of nothing, put back as it was in the top-down view) and this one shows instead:
--   - the screen edges pulse red once ("eol_hurt" of the mod's art) as the alarm sounds, and fade
--     off over PULSE_FADE seconds;
--   - broad red hazard stripes run up each side of the screen, strongest at the edge and fading out
--     toward the middle: at full strength as the alarm sounds, down to REST of it over SETTLE seconds.
-- It fades in over FADE_IN seconds when the alarm starts and out over FADE_OUT when it ends.
-- The overlay is the Alarm effect option; off, the game's own overlay shows as before. In split screen
-- it shows once, over the whole window.
local slot = obsidian.module("src/slot")
local obsidian, g = slot.obsidian, slot.g
local art = obsidian.module("src/art")

local M = {}

M.COLOR = { 205, 18, 12 }     -- the pulse at the edges
M.STRIPE = { 200, 18, 12 }    -- the hazard stripes
M.STRIPE_ALPHA = 200          -- out of 255, a stripe at the screen edge at full strength
M.ATTACK = 0.12               -- seconds the pulse takes to rise
M.PULSE_FADE = 3              -- seconds the pulse takes to fade off after
M.EDGE = 220                  -- alpha of the edges at the height of the pulse, out of 255
M.BAND = 120                  -- design pixels, how far in from the edge the stripes reach
M.SLICES = 10                 -- steps of the fade from the edge to the inside of a band
M.PERIOD = 64                 -- design pixels from one stripe to the next
M.WIDTH = 29                  -- design pixels, a stripe
M.SCROLL = 40                 -- design pixels a second the stripes move
M.REST, M.SETTLE = 0.2, 3     -- the stripes settle to REST of full strength over SETTLE seconds
M.FADE_IN, M.FADE_OUT = 0.1, 0.8
M.EDGE_LAYER = 57             -- the art gui, under the hurt flash (60)
M.LAYER = 450                 -- the bands, on the canvas under the compass (465)
M.H = 1080

M.level = 0                   -- 0 to 1: how far the effect has faded in
M.clock = 0
M.since = 0                   -- seconds since the alarm sounded
M.was_up = false

-- Whether a camera particle's effect is the alarm.
function M.is_alarm(effect)
	return type(effect) == "string" and effect:find("alarm", 1, true) ~= nil
end

-- Whether a camera particle of the alarm is up: src/camera.lua marks them in camera.particles, and the
-- game's CameraManager keeps the live ones in camera_particles (dropping one that stopped playing).
function M.up(particles, live)
	for name, info in pairs(particles or {}) do
		if info.alarm and (live == nil or live[name] ~= nil) then return true end
	end
	return false
end

-- The pulse of the edges `t` seconds after the alarm sounded, 0 to 1: a quick rise, then a fall to
-- nothing over PULSE_FADE seconds.
function M.pulse(t)
	if t < 0 then return 0 end
	if t < M.ATTACK then return t / M.ATTACK end
	local d = math.max(0, 1 - (t - M.ATTACK) / M.PULSE_FADE)
	return d * d
end

-- The level eased toward on (1) or off (0) by dt.
function M.ease(level, on, dt)
	if on then return math.min(1, level + dt / M.FADE_IN) end
	return math.max(0, level - dt / M.FADE_OUT)
end

-- How strong the stripes show `since` seconds after the alarm sounded: 1, down to REST over SETTLE.
function M.stripe_strength(since)
	local t = math.max(0, math.min(1, (since or 0) / M.SETTLE))
	return 1 - (1 - M.REST) * t
end

-- The share of the stripe alpha in slice i of n, counted from the screen edge: from nearly 1 at the edge
-- down to nearly 0 at the inside of the band.
function M.slice_alpha(i, n)
	return 1 - (i - 0.5) / n
end

-- Clips a convex polygon { x1, y1, ... } to the box x0..x1, y0..y1 (Sutherland-Hodgman).
function M.clip(pts, x0, y0, x1, y1)
	local function pass(input, inside, cross)
		local out = {}
		local n = #input / 2
		if n == 0 then return out end
		local px, py = input[n * 2 - 1], input[n * 2]
		local pin = inside(px, py)
		for i = 1, n do
			local x, y = input[i * 2 - 1], input[i * 2]
			local cin = inside(x, y)
			if cin then
				if not pin then local ix, iy = cross(px, py, x, y) out[#out + 1] = ix out[#out + 1] = iy end
				out[#out + 1] = x out[#out + 1] = y
			elseif pin then
				local ix, iy = cross(px, py, x, y) out[#out + 1] = ix out[#out + 1] = iy
			end
			px, py, pin = x, y, cin
		end
		return out
	end
	local function at_x(e) return function(ax, ay, bx, by) local t = (e - ax) / (bx - ax) return e, ay + (by - ay) * t end end
	local function at_y(e) return function(ax, ay, bx, by) local t = (e - ay) / (by - ay) return ax + (bx - ax) * t, e end end
	local p = pass(pts, function(x) return x >= x0 end, at_x(x0))
	p = pass(p, function(x) return x <= x1 end, at_x(x1))
	p = pass(p, function(_, y) return y >= y0 end, at_y(y0))
	p = pass(p, function(_, y) return y <= y1 end, at_y(y1))
	return p
end

-- The stripes over the box (x, y, w, h), slanted 45 degrees, `period` apart and `width` wide, moved
-- along by `offset`: convex polygons { x1, y1, ... } clipped to the box.
function M.stripes(x, y, w, h, period, width, offset)
	local out = {}
	local start = (offset % period) - period - h
	for s = start, w + period, period do
		local poly = { x + s, y, x + s + width, y, x + s + width + h, y + h, x + s + h, y + h }
		local c = M.clip(poly, x, y, x + w, y + h)
		if #c >= 6 then out[#out + 1] = c end
	end
	return out
end

function M.start(env)
	local camera = obsidian.module("src/camera")
	local config = env.config
	local on = config.get("alarm_effect") ~= false
	camera.hide_alarm = on
	if config.on_change then
		config.on_change("alarm_effect", function(v)
			on = v ~= false
			camera.hide_alarm = on
		end)
	end
	local ui = obsidian.ui
	local kit = type(ui) == "table" and type(ui.canvas) == "function" and ui.canvas("eyesofliberty_alarm", { layer = M.LAYER }) or nil

	local function shown(api)
		if not (api and api.game and api.game.in_mission and api.game.in_mission()) then return false end
		-- In split screen it's everybody's: one player's map or menu doesn't take it away.
		if slot.on then
			local ok, busy = pcall(function() return api.capture and api.capture.busy and api.capture.busy() end)
			return not (ok and busy)
		end
		return obsidian.module("src/compass").shown(api)
	end

	local quad = { 0, 0, 0, 0, 0, 0, 0, 0 }
	local function draw(api, dt)
		local cm = g("CameraManager")
		if not (cm and cm.viewport) then return end
		local w, h, x0, y0
		if slot.on then w, h = g("Application").resolution() else w, h, x0, y0 = cm.viewport:window() end
		if not (w and h and w > 0 and h > 0) then return end
		x0, y0 = x0 or 0, y0 or 0
		local s = h / M.H
		local pulse = M.pulse(M.since)
		local level = M.level
		-- The edges pulse once.
		local gui = slot.on and art.whole_gui() or not slot.on and art.gui()
		if gui and pulse > 0.004 then
			local a = M.EDGE * pulse * level
			local c = M.COLOR
			art.draw(gui, "eol_hurt", x0, y0, w, h, M.EDGE_LAYER, math.floor(a + 0.5), c[1], c[2], c[3])
		end
		if not kit then return end
		-- Red stripes up each side, moving up, cut into slices that fade from the edge inward.
		local band = M.BAND * s
		local strength = M.STRIPE_ALPHA * M.stripe_strength(M.since) * level
		if strength < 1 then return end
		local offset = M.clock * M.SCROLL * s
		local n, piece = M.SLICES, band / M.SLICES
		local color = { M.STRIPE[1], M.STRIPE[2], M.STRIPE[3], 0 }
		kit:layer(M.LAYER)
		for side = 0, 1 do
			local bx = side == 0 and x0 or x0 + w - band
			local period, width = M.PERIOD * s, M.WIDTH * s
			local first = ((side == 0 and offset or -offset) % period) - period - h
			for i = 1, n do
				color[4] = math.floor(strength * M.slice_alpha(i, n) + 0.5)
				if color[4] > 0 then
					local sx0 = side == 0 and bx + (i - 1) * piece or bx + band - i * piece
					local sx1 = sx0 + piece
					-- A 45 degree stripe inside a slice is a parallelogram; only the ones across the top or the
					-- bottom of the view need clipping, which makes tables.
					for at = first, band + period, period do
						local a = sx0 - bx - at
						local b = a + piece
						if b > 0 and a - width < h then
							quad[1], quad[2], quad[3], quad[4] = sx0, y0 + a - width, sx1, y0 + b - width
							quad[5], quad[6], quad[7], quad[8] = sx1, y0 + b, sx0, y0 + a
							if a - width >= 0 and b <= h then
								kit:poly(quad, color)
							else
								local c = M.clip(quad, sx0, y0, sx1, y0 + h)
								if #c >= 6 then kit:poly(c, color) end
							end
						end
					end
				end
			end
		end
	end

	-- Whether somebody plays in third person here, whatever view it is.
	local function playing()
		if env.state.active and not env.state.watching then return true end
		for _, e in ipairs(slot.on and env.others or {}) do
			if e.state.active and not e.state.watching then return true end
		end
		return false
	end

	local warned = false
	obsidian.on_frame(function()
		-- The first view's copy draws for all of them.
		if slot.k > 1 then return end
		local dt = rawget(_G, "ENGINE_DT")
		dt = type(dt) == "number" and dt > 0 and math.min(dt, 0.1) or 1 / 60
		local active = on and playing()
		local cm = g("CameraManager")
		local live = type(cm) == "table" and type(cm.camera_particles) == "table" and cm.camera_particles or nil
		local up = active and M.up(camera.particles, live)
		if up and not M.was_up then M.since = 0 end
		M.was_up = up and true or false
		M.level = M.ease(M.level, up, dt)
		if M.level <= 0 then M.clock = 0 return end
		M.clock = M.clock + dt
		M.since = M.since + dt
		local api = env.api
		if not active or not shown(api) then return end
		local ok, err = pcall(draw, api, dt)
		if not ok and not warned then
			warned = true
			env.log("Eyes of Liberty: alarm effect: " .. tostring(err))
		end
	end, env.VIEW)
	table.insert(env.on_release, function() M.level, M.clock, M.since, M.was_up = 0, 0, 0, false end)
end

return M
