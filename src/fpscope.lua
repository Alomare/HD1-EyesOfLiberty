-- The scope of first person: with a weapon whose model has one aimed, the view zooms and the tube and its marks are drawn over
-- it. The scopes of the game's models are solid, so there is nothing to look through. The weapon sinks out of the picture
-- meanwhile (src/viewmodel.lua), and the marks sit where the shots go. src/camera.lua works out how far in it is (state.scoped).
local slot = obsidian.module("src/slot")
local obsidian, g = slot.obsidian, slot.g
local art = obsidian.module("src/art")
local M = {}

M.LAYER = 58           -- under the hurt edges (60) and the crosshair
M.SIZE = 0.94          -- of the height of the view: the clear circle
M.CLEAR = 0.80         -- of the image's width: its clear circle (tools/build_hud.py)
M.FOLLOW = 0.55        -- share of the way to the marks that the tube follows

-- The lines of each reticle: { x, y, w, h } from the marks, in heights of the view, and dots: { x, y, size }.
function M.lines(kind)
	local out = {}
	local function line(x, y, w, h) out[#out + 1] = { x = x, y = y, w = w, h = h } end
	if kind == "mil" then
		local far, thin = 0.47, 0.0016
		line(-far, 0, far - 0.012, thin) line(0.012, 0, far - 0.012, thin)
		line(0, -far, thin, far - 0.012) line(0, 0.012, thin, far - 0.012)
		for i = 1, 6 do
			local at, long = i * 0.045, i % 2 == 0 and 0.020 or 0.011
			line(at, 0, thin, long) line(-at, 0, thin, long)
			line(0, -at, long, thin)
			if i <= 3 then line(0, at, long, thin) end
		end
		line(-far, 0, 0.14, 0.007) line(far - 0.14, 0, 0.14, 0.007) line(0, -far, 0.007, 0.14)
	else
		local far, thick = 0.47, 0.0055
		line(-far, 0, far - 0.085, thick) line(0.085, 0, far - 0.085, thick) line(0, -far, thick, far - 0.085)
		line(-0.085, 0, 0.055, 0.0018) line(0.030, 0, 0.055, 0.0018) line(0, -0.085, 0.0018, 0.055)
	end
	return out
end
M.MARKS = { tube = M.lines("tube"), mil = M.lines("mil") }

-- Each piece of the picture for a view at (x0, y0), w by h, in at `k` (0 to 1): calls put(sprite, x, y, w, h, alpha, r, g, b).
function M.draw(put, kind, k, x0, y0, w, h, at)
	local a = math.floor(255 * math.min(1, k) + 0.5)
	local cx, cy = x0 + w / 2, y0 + h / 2
	local mx, my = at and at.x or cx, at and at.y or cy
	local tx, ty = cx + (mx - cx) * M.FOLLOW, cy + (my - cy) * M.FOLLOW
	-- It closes in from the sides as the eye comes to it.
	local size = h * M.SIZE / M.CLEAR * (1 + 0.35 * (1 - k))
	local left, bottom = tx - size / 2, ty - size / 2
	put("eol_scope", left, bottom, size, size, a, 0, 0, 0)
	local function fill(x, y, fw, fh) if fw > 0 and fh > 0 then put("eol_solid", x, y, fw, fh, a, 0, 0, 0) end end
	fill(x0, y0, left - x0 + 1, h)
	fill(left + size - 1, y0, x0 + w - left - size + 1, h)
	fill(left, bottom + size - 1, size, y0 + h - bottom - size + 1)
	fill(left, y0, size, bottom - y0 + 1)
	-- The marks, out of the tube's reach: none past its edge.
	local reach = h * M.SIZE / 2
	for _, l in ipairs(M.MARKS[kind] or M.MARKS.tube) do
		local lw, lh = math.max(1, l.w * h), math.max(1, l.h * h)
		-- x and y is where a line starts along its length, and its middle across it.
		local x = mx + l.x * h - (l.w <= l.h and lw / 2 or 0)
		local y = my + l.y * h - (l.h <= l.w and lh / 2 or 0)
		if l.w > l.h and l.x == 0 then x = mx - lw / 2 end
		if l.h > l.w and l.y == 0 then y = my - lh / 2 end
		local ex = math.max(math.abs(x - tx), math.abs(x + lw - tx))
		local ey = math.max(math.abs(y - ty), math.abs(y + lh - ty))
		if ex * ex + ey * ey < reach * reach * 1.1 then put("eol_solid", x, y, lw, lh, math.floor(a * 0.92), 8, 10, 10) end
	end
	local dot = math.max(3, h * (kind == "mil" and 0.0045 or 0.0075))
	put("eol_dot", mx - dot / 2, my - dot / 2, dot, dot, a, 255, 52, 30)
end

function M.start(env)
	local wait, warned = 0, false
	table.insert(env.on_pose, function(view, cm)
		local k = env.state.scoped or 0
		if k <= 0.01 or not view.first then return end
		if wait > 0 then wait = wait - 1 return end
		local ok, err = pcall(function()
			local gui = art.gui()
			local fp = env.camera.fp
			if not gui or not fp.weapon then return end
			local w, h, x0, y0 = cm.viewport:window()
			M.draw(function(sprite, x, y, sw, sh, a, r, gr, b) art.draw(gui, sprite, x, y, sw, sh, M.LAYER, a, r, gr, b) end,
				fp.weapon.scope, k, x0 or 0, y0 or 0, w, h, env.state.crosshair)
		end)
		if not ok then
			wait = 300
			if not warned then
				warned = true
				env.log("Eyes of Liberty: scope: " .. tostring(err))
			end
		end
	end)
end

return M
