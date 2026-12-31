-- Where each view of split screen sits, and who sits in front of the screen. Nothing here calls the
-- game, so the tests run it as it is.
local M = {}

-- The views of n players on a window of W by H pixels: { x, y, w, h } each, as parts of the window from
-- 0 to 1, y from the bottom. opts: two "side" or "stacked"; three "top" or "bottom", the half of the
-- large view; four "grid" or "columns"; gap, the pixels between two views. One player has the window.
function M.rects(n, opts, W, H)
	opts = opts or {}
	local gap = math.max(0, tonumber(opts.gap) or 0)
	local gx, gy = (W and W > 0) and gap / W or 0, (H and H > 0) and gap / H or 0
	local hw, hh = (1 - gx) / 2, (1 - gy) / 2
	local right, top = hw + gx, hh + gy
	local function r(x, y, w, h) return { x = x, y = y, w = w, h = h } end
	if n <= 1 then return { r(0, 0, 1, 1) } end
	if n == 2 then
		if opts.two == "stacked" then return { r(0, top, 1, hh), r(0, 0, 1, hh) } end
		return { r(0, 0, hw, 1), r(right, 0, hw, 1) }
	end
	if n == 3 then
		if opts.three == "bottom" then return { r(0, 0, 1, hh), r(0, top, hw, hh), r(right, top, hw, hh) } end
		return { r(0, top, 1, hh), r(0, 0, hw, hh), r(right, 0, hw, hh) }
	end
	if opts.four == "columns" then
		local w, out = (1 - 3 * gx) / 4, {}
		for i = 1, 4 do out[i] = r((i - 1) * (w + gx), 0, w, 1) end
		return out
	end
	return { r(0, top, hw, hh), r(right, top, hw, hh), r(0, 0, hw, hh), r(right, 0, hw, hh) }
end

-- How much farther the camera of view k of n sits: the small views show little around the Helldiver. The
-- large view of three keeps the distance of the options.
M.SMALL_FAR = 1.4
function M.far(k, n)
	if n < 2 or (n == 3 and k == 1) then return 1 end
	return M.SMALL_FAR
end

-- The size of the HUD marks of view k of n, as a share of the size with one view: smaller as views are
-- added, never under SMALL (the user, 2026-12-23). The large view of three keeps the size of two views.
M.HALF, M.SMALL = 0.9, 0.8
function M.shrink(k, n)
	if n < 2 then return 1 end
	if n == 2 or (n == 3 and k == 1) then return M.HALF end
	return M.SMALL
end

-- How the game's menus sit in a view of w by h pixels: the scale, and where the row of buttons starts, in layout
-- units from the middle. The game fits 1280 by 720 in, which left the menu half its size in a view half as wide.
-- What a menu draws is less: MENU_WIDE across for the pages with panels, MENU_NARROW for the lists (the
-- pause menu, the options), and MENU_TALL, as nothing is in the 86 units over and under them. solo: the scale
-- of a menu over the whole window, never passed.
M.MENU_WIDE, M.MENU_NARROW, M.MENU_TALL, M.BUTTONS = 1112, 740, 610, 544
function M.menu(w, h, wide, solo)
	local across = wide and M.MENU_WIDE or M.MENU_NARROW
	local s = math.min(w / across, h / M.MENU_TALL, solo or math.huge)
	return s, -math.min(M.BUTTONS, w / s / 2 - 12)
end

-- The bars between the views, in pixels of the window: { x, y, w, h } from the bottom left. What no view
-- covers keeps the picture of an older frame, so they are painted.
function M.bars(rects, W, H)
	local xs, ys, out = {}, {}, {}
	for _, r in ipairs(rects) do
		xs[#xs + 1], ys[#ys + 1] = { r.x * W, (r.x + r.w) * W, r }, { r.y * H, (r.y + r.h) * H, r }
	end
	local function covered(a0, a1, b0, b1) return math.min(a1, b1) - math.max(a0, b0) > 1 end
	for i = 1, #rects do
		for j = 1, #rects do
			if i ~= j then
				local dx = xs[j][1] - xs[i][2]
				if dx > 0.01 and dx <= 41 and covered(ys[i][1], ys[i][2], ys[j][1], ys[j][2]) then
					out[#out + 1] = { x = xs[i][2], y = math.min(ys[i][1], ys[j][1]), w = dx, h = math.max(ys[i][2], ys[j][2]) - math.min(ys[i][1], ys[j][1]) }
				end
				local dy = ys[j][1] - ys[i][2]
				if dy > 0.01 and dy <= 41 and covered(xs[i][1], xs[i][2], xs[j][1], xs[j][2]) then
					local x0, x1 = math.min(xs[i][1], xs[j][1]), math.max(xs[i][2], xs[j][2])
					out[#out + 1] = { x = x0, y = ys[i][2], w = x1 - x0, h = dy }
				end
			end
		end
	end
	return out
end

-- The people on this computer, from the players of the session: { index, record, pad } in player order,
-- the main player first. bots: Obsidian API's bots, which are players of this computer too. me: the
-- index of the main player.
function M.humans(players, bots, me)
	local bot = {}
	for _, b in ipairs(bots or {}) do
		if not b.removed then
			if b.record then bot[b.record] = true end
			if b.index then bot[b.index] = true end
		end
	end
	local out = {}
	for i, p in ipairs(players or {}) do
		local go = p.player_go
		if go and go:exists() and go:owned() and not (bot[p] or bot[i]) then
			local h = { index = i, record = p, pad = p.pad_number }
			if i == me then table.insert(out, 1, h) else out[#out + 1] = h end
		end
	end
	return out
end

-- Which player each view shows: seats[k] = the person in view k. was: the player index each view had, so
-- a player keeps the view while others come and go. View 1 is the main player's.
function M.seats(humans, was)
	local out, placed, n = {}, {}, #humans
	if n == 0 then return out end
	out[1] = humans[1]
	placed[humans[1]] = true
	for k = 2, n do
		for _, h in ipairs(humans) do
			if not placed[h] and was and was[k] == h.index then out[k], placed[h] = h, true break end
		end
	end
	for k = 2, n do
		if not out[k] then
			for _, h in ipairs(humans) do
				if not placed[h] then out[k], placed[h] = h, true break end
			end
		end
	end
	return out
end

-- Which view the mouse turns: the one whose player has the keyboard pad, or the first when nobody does.
function M.mouse_seat(seats, kbm)
	for k, h in ipairs(seats) do
		if kbm ~= nil and h.pad == kbm then return k, true end
	end
	return 1, false
end

-- How the game's HUD sits in a view of w by h on a window of W by H, scaled as if the view were the
-- window: scale, the offset of the 1280 by 720 layout for what counts from the left and the bottom (the
-- card of the player). shrink: the size of the view's marks (M.shrink); the card keeps the margin it has
-- without it. CARD: how far the card reaches from the left edge in the layout's units.
M.CARD = 96 + 248 + 8
function M.hud(w, h, W, H, user, shrink)
	user = user or 1
	local by_window = math.min(W / 1280, H / 720)
	local s = by_window * user
	local solo_x = (W - 1280 * s) / 2
	local x = math.min(solo_x, math.max(0, (w - 1280 * s) / 2))
	s = s * (shrink or 1)
	if x + M.CARD * s > w then x = w - M.CARD * s end
	return { by_window = by_window, scale = s, x = x, y = (H - 720 * by_window) / 2 }
end

return M
