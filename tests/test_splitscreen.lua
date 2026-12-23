-- Split screen: where the views sit, who gets which, and the copies of the modules.
local function layout() return obsidian.module("src/split_layout") end
local function go(there, own) return { exists = function() return there end, owned = function() return own end } end
local W, H = 1920, 1080

local function area(list)
	local a = 0
	for _, r in ipairs(list) do a = a + r.w * r.h end
	return a
end

local function apart(list)
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			local x = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
			local y = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
			assert(x < 1e-9 or y < 1e-9, "views " .. i .. " and " .. j .. " overlap")
		end
	end
end

return {
	{ "every layout fills the window with no overlap", function()
		local l = layout()
		for _, c in ipairs({ { 1, {} }, { 2, { two = "side" } }, { 2, { two = "stacked" } }, { 3, { three = "top" } },
			{ 3, { three = "bottom" } }, { 4, { four = "grid" } }, { 4, { four = "columns" } } }) do
			local r = l.rects(c[1], c[2], W, H)
			eq(#r, c[1], "views")
			near(area(r), 1, "covered", 1e-9)
			apart(r)
		end
	end },

	{ "the first of three has the large view, at the top or the bottom", function()
		local l = layout()
		local top, bottom = l.rects(3, { three = "top" }, W, H)[1], l.rects(3, { three = "bottom" }, W, H)[1]
		near(top.w, 1) near(top.y, 0.5) near(bottom.w, 1) near(bottom.y, 0)
	end },

	{ "small views have the camera farther out, the large one of three doesn't", function()
		local l = layout()
		eq(l.far(1, 1), 1) eq(l.far(1, 3), 1)
		for _, c in ipairs({ { 1, 2 }, { 2, 2 }, { 2, 3 }, { 3, 3 }, { 1, 4 }, { 4, 4 } }) do eq(l.far(c[1], c[2]), l.SMALL_FAR) end
	end },

	{ "the gap is in pixels, and bars cover what no view does", function()
		local l = layout()
		for _, c in ipairs({ { 2, { two = "side", gap = 10 } }, { 2, { two = "stacked", gap = 10 } }, { 3, { gap = 10 } }, { 4, { four = "columns", gap = 10 } } }) do
			local r = l.rects(c[1], c[2], W, H)
			apart(r)
			local bars = 0
			for _, b in ipairs(l.bars(r, W, H)) do
				near(math.min(b.w, b.h), 10, "bar width", 1e-6)
				bars = bars + b.w * b.h
			end
			assert(area(r) * W * H + bars >= W * H - 1, "something is left uncovered")
		end
		local r = l.rects(2, { two = "side", gap = 10 }, W, H)
		near((r[2].x - r[1].w) * W, 10, "gap", 1e-6)
		eq(#l.bars(l.rects(2, {}, W, H), W, H), 0, "no gap, no bars")
	end },

	{ "people are the players of this computer that aren't bots, the main player first", function()
		local l = layout()
		local players = { { player_go = go(true, false) }, { player_go = go(true, true), pad_number = 2 }, { player_go = go(true, true), pad_number = 5 },
			{ player_go = go(true, true), pad_number = 1 } }
		local got = l.humans(players, { { record = players[3], index = 3 } }, 4)
		eq(#got, 2) eq(got[1].index, 4) eq(got[2].index, 2) eq(got[2].pad, 2)
		eq(#l.humans({ { player_go = go(false, true) } }, nil, 1), 0, "an empty place")
		eq(#l.humans(players, { { index = 3, removed = true } }, 4), 3, "a removed bot doesn't count")
	end },

	{ "a player keeps the view while others come and go", function()
		local l = layout()
		local a, b, c = { index = 1 }, { index = 2 }, { index = 3 }
		local s = l.seats({ a, b, c }, { 1, 3, 2 })
		eq(s[2], c) eq(s[3], b)
		s = l.seats({ a, b, c }, { 1, 3 })
		eq(s[2], c) eq(s[3], b)
		s = l.seats({ a, c }, { 1, 2, 3 })
		eq(#s, 2) eq(s[2], c)
	end },

	{ "the mouse is the keyboard player's, or the first view's", function()
		local l = layout()
		local k, keyboard = l.mouse_seat({ { pad = 1 }, { pad = 9 } }, 9)
		eq(k, 2) eq(keyboard, true)
		k, keyboard = l.mouse_seat({ { pad = 1 }, { pad = 2 } }, 9)
		eq(k, 1) eq(keyboard, false)
	end },

	{ "the marks shrink as views are added, never under four fifths", function()
		local l = layout()
		eq(l.shrink(1, 1), 1) eq(l.shrink(1, 2), 0.9) eq(l.shrink(1, 3), 0.9) eq(l.shrink(2, 3), 0.8) eq(l.shrink(4, 4), 0.8)
		local h = l.hud(960, 540, W, H, 1, 0.8)
		near(h.scale, 1.2) near(h.x, 0) near(h.y, 0)
		near(l.hud(1920, 540, W, H, 1, 0.9).x, 0, "the margin of the card stays")
	end },

	{ "each pull of the trigger with nothing to fire counts once", function()
		local dry, t = obsidian.module("src/ammobar").dry, {}
		eq(dry(t, true, false), false, "the last round")
		eq(dry(t, true, true), false, "still held as it runs dry")
		eq(dry(t, false, true), false)
		eq(dry(t, true, true), true) eq(dry(t, true, true), false, "held")
		dry(t, false, true)
		eq(dry(t, true, true), true, "again")
	end },

	{ "the card keeps the size and the place it has alone", function()
		local l = layout()
		local solo = l.hud(W, H, W, H, 1)
		near(solo.scale, 1.5) near(solo.x, 0)
		for _, v in ipairs({ { 960, 1080 }, { 1920, 540 }, { 960, 540 } }) do
			local h = l.hud(v[1], v[2], W, H, 1)
			near(h.scale, 1.5) near(h.x, 0) near(h.y, 0)
		end
		local thin = l.hud(480, 1080, W, H, 1)
		assert(thin.x + l.CARD * thin.scale <= 480 + 1e-6, "the card fits a column")
	end },

	{ "a slot's copy of a module is apart from the mod's, and its hooks wait for the slot", function()
		local base = obsidian.module("src/slot")
		local mine = obsidian.module("src/hurt")
		local slot = base.new(2)
		local copy = slot.load("src/hurt")
		assert(copy ~= mine, "the same table")
		eq(slot.load("src/hurt"), copy, "loaded once")
		eq(obsidian.module("src/hurt"), mine, "the mod's stays")
		eq(slot.load("src/rig"), obsidian.module("src/rig"), "a shared module is shared")
		local n, ran = #HOOKS, 0
		slot.obsidian.hook("Thing", "act", function(original, ...) ran = ran + 1 return original(...) end)
		eq(#HOOKS, n + 1)
		local fn = HOOKS[#HOOKS].fn
		eq(fn(function(x) return x end, 5), 5) eq(ran, 0, "off")
		slot.on = true
		eq(fn(function(x) return x end, 5), 5) eq(ran, 1, "on")
	end },

	{ "a key goes to the player with the keyboard", function()
		local base = obsidian.module("src/slot")
		local first, second = 0, 0
		base.obsidian.keybind("ping", function() first = first + 1 end)
		local slot = base.new(2)
		slot.obsidian.keybind("ping", function() second = second + 1 end)
		KEYS.ping.fn()
		base.shared.keyboard = slot
		KEYS.ping.fn()
		base.shared.keyboard = nil
		eq(first, 1) eq(second, 1)
	end },

	{ "an open map goes on in the HUD that takes the card over, both ways", function()
		local view = obsidian.module("src/split_hud")
		local function fake(info)
			return { hud_info = { {}, info }, map_hd_gui = { "one", "two" }, destroy_all_gui_objects = function() end,
				add_extra_clip_region_materials = function(self, gui) self.show_on_map_units, self.prepared = {}, gui end }
		end
		local info, own = { last_state = "map", clip_region_set = true, player_hud_pos = "shared" }, {}
		local real, hud, slot = fake(info), fake(own), {}
		view.share_info(slot, hud, real, 2)
		eq(hud.hud_info[2], info) eq(hud.prepared, "two") eq(info.clip_region_set, false) eq(info.player_hud_pos, nil, "placed again")
		info.clip_region_set, info.player_hud_pos = true, "split"
		view.share_info(slot, hud, real, nil)
		eq(hud.hud_info[2], own) eq(real.prepared, "two") eq(info.clip_region_set, false) eq(info.player_hud_pos, nil, "placed again")
	end },

	{ "a menu runs with the slot's fields on the state, and an error puts the game's back", function()
		local menu = obsidian.module("src/split_menu")
		local state = { gui_manager = "game", viewport = "view", hud = "hud", screens = "screens" }
		local slot = { overlay = "over", hud = "mine", menus = { gui_manager = "gm", screens = { main = "main" } } }
		menu.with(slot, state, function()
			eq(state.gui_manager, "gm") eq(state.viewport, "over") eq(state.hud, "mine")
			state.active_screen = state.screens.main
			state.wants_exit = true
		end)
		eq(state.gui_manager, "game") eq(state.active_screen, nil) eq(state.wants_exit, true, "writes reach the state")
		eq(slot.menu, true) eq(slot.menus.active_screen, "main")
		eq(pcall(menu.with, slot, state, function() state.active_screen = nil error("x") end), false)
		eq(state.hud, "hud") eq(slot.menu, false) eq(menu.inside, nil)
	end },

	{ "reading the place of a unit that is gone answers nothing instead of ending the game", function()
		local E = dofile("tests/engine.lua")
		local e = E.install()
		local view = obsidian.module("src/split_hud")
		_G.Quaternion.identity = function() return "level" end
		e.units.me = { position = { x = 3, y = 0, z = 0 } }
		local before, lines = Unit.world_position, #LOGS
		view.guard(true)
		eq(Unit.world_position("me", 0).x, 3)
		for _ = 1, 3 do eq(Unit.world_position("gone", 0).x, 0) end
		eq(Unit.world_rotation("gone", 0), "level")
		eq(#LOGS - lines <= 2, true, "each place once")
		view.guard(false)
		eq(Unit.world_position, before, "given back")
		E.remove()
	end },
}
