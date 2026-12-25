-- Compass: bearings, the marks across the span, and which objectives show.
local E = dofile("tests/engine.lua")

local function compass() return obsidian.module("src/compass") end

-- A kit that records what it draws.
local function recorder()
	local calls = {}
	local kit = setmetatable({}, { __index = function(_, name)
		return function(_, ...)
			calls[#calls + 1] = { name, ... }
			if name == "icon" then return true end
		end
	end })
	kit.clip = function(_, x, y, w, h, fn) calls[#calls + 1] = { "clip", x, y, w, h } fn(kit) end
	return kit, calls
end

return {
	{ "bearings run clockwise from north, and gaps take the short way round", function()
		local c = compass()
		eq(c.bearing(0, 1), 0, "north")
		eq(c.bearing(1, 0), 90, "east")
		eq(c.bearing(0, -1), 180, "south")
		eq(c.bearing(-1, 0), 270, "west")
		eq(c.gap(350, 10), 20, "past north to the right")
		eq(c.gap(10, 350), -20, "past north to the left")
	end },

	{ "a letter is centred on the strip by its measured middle, measured once per size", function()
		local c = compass()
		local asked = 0
		local G = { text_extents = function(_, text, _, size)
			asked = asked + 1
			return { x = 0, y = -2 }, { x = 10, y = 12 }
		end }
		local w, mid = c.measure(G, "raw", "N", 19.5)
		eq(w, 10) eq(mid, 5)
		c.measure(G, "raw", "N", 19.5)
		eq(asked, 1, "kept")
		local _, guess = c.measure({}, "raw", "NE", 30)
		eq(guess, 30 * c.CAP_MID, "unmeasured: a share of the size")
		eq(c.BETWEEN_SIZE < c.LETTER_SIZE, true, "the letters between are smaller")
	end },

	{ "letters on the cardinal points, two-letter ones on the 45s between, short lines on the rest", function()
		local c = compass()
		local by = {}
		for _, m in ipairs(c.marks(0)) do by[m[1]] = m end
		eq(by[0][3], "N")
		eq(by[45][2], "between") eq(by[45][3], "NE")
		eq(by[315][2], "between") eq(by[315][3], "NW")
		eq(by[15][2], "tick")
		eq(by[90], nil, "east is past the edge of a 120 degree span")
		local east = {}
		for _, m in ipairs(c.marks(90)) do east[m[1]] = m end
		eq(east[90][3], "E")
		eq(east[135][3], "SE")
		eq(c.heading_text(359.7), "0", "whole degrees, 360 is 0")
		eq(c.heading_text(87.2), "87")
		eq(by[5][2], "tick", "a short line every 5 degrees")
		local x, inside = c.place(0, 30, 480)
		eq(x, 120, "30 degrees right is a quarter of the trough right of the middle")
		eq(inside, true)
	end },

	{ "objectives show in the map's colours, each place once, and one not found yet stays hidden", function()
		local c = compass()
		local list = {
			{ icon = "a", state = "pending", position = { { x = 1, y = 2 } } },
			{ icon = "secret", state = "pending", position = { { x = 3, y = 4 } }, objective_hidden_data = { radius = 30 } },
			{ icon = "done", state = "complete", position = { { x = 5, y = 6 } } },
			{ icon = "d", state = "pending", position = { { x = 7, y = 8 }, { x = 9, y = 10, state = "complete" } } },
			{ icon = "shuttle", name = "mission_objective_extract", state = "hidden", position = { { x = 11, y = 12 } } },
			{ icon = "lost", state = "failed", position = { { x = 13, y = 14 } } },
			{ icon = "off", state = "pending", hide = true, position = { { x = 15, y = 16 } } },
			{ icon = "off map", state = "pending", hide_on_map = true, position = { { x = 17, y = 18 } } },
			{ icon = "nowhere", state = "pending" },
		}
		local by = {}
		local shown = c.objectives(list, function(b) return b end)
		for _, o in ipairs(shown) do by[o.icon .. o.x] = o end
		eq(#shown, 6, "a, done, both places of d, the extraction, lost")
		eq(by.a1.color, nil, "white")
		eq(by.a1.dim, nil)
		eq(table.concat(by.done5.color, ","), "128,128,128")
		eq(by.done5.dim, true)
		eq(by.d7.color, nil)
		eq(table.concat(by.d9.color, ","), "128,128,128", "a place's state comes before the objective's")
		eq(table.concat(by.shuttle11.color, ","), "128,128,128", "the extraction before it can be called")
		eq(table.concat(by.lost13.color, ","), "220,50,50")
		list[5].state = "pending"
		for _, o in ipairs(c.objectives(list, function(b) return b end)) do
			if o.icon == "shuttle" then eq(o.color, nil, "white once it can be called") end
		end
	end },

	{ "where a suitcase goes shows as on the map: grey until one is carried or an escort is under way", function()
		local c = compass()
		local at = { base = { x = 10, y = 20 }, other = { x = 30, y = 40 } }
		local alive = { base = true, other = true, gone = false, me = true }
		local slaves = {
			droppoint = { base = { state = {} }, other = { state = {} }, gone = { state = {} } },
			objective_carry_object = { case = { state = { mission_state = "pending" } } },
			objective_escort = {},
		}
		local function drops(list)
			return c.drop_points(list, function(n) return slaves[n] end, function(u) return alive[u] == true end, function(u) return at[u] end)
		end
		eq(#drops({ { type = "objective_kill", state = "pending" } }), 0, "a mission with neither")
		local carry = { { type = "objective_carry_object", state = "pending" } }
		local shown = drops(carry)
		eq(#shown, 2, "each destination that exists")
		for _, d in ipairs(shown) do
			eq(d.icon, "icon_map_objective_bunker_01")
			eq(table.concat(d.color, ","), "128,128,128")
			eq(d.dim, true)
		end
		slaves.objective_carry_object.case.state.carrier = "me"
		for _, d in ipairs(drops(carry)) do eq(d.color, nil, "carried: white") eq(d.dim, nil) end
		slaves.objective_carry_object.case.state.carrier = "gone"
		eq(drops(carry)[1].dim, true, "its carrier is gone")
		slaves.objective_carry_object.case.state = { carrier = "me", mission_state = "complete" }
		eq(drops({ { type = "objective_carry_object", state = "complete" } })[1].dim, true, "delivered: still on the map, grey")
		slaves.objective_escort = { vip = { state = { enabled = false, mission_state = "pending" } } }
		eq(drops({ { type = "objective_escort" } })[1].dim, true)
		slaves.objective_escort.vip.state.enabled = true
		eq(drops({ { type = "objective_escort" } })[1].dim, nil, "an escort under way")
		slaves.droppoint = nil
		eq(#drops(carry), 0)
	end },

	{ "grey icons sit under white ones, and only white ones light the arrows at the ends", function()
		local e = E.install()
		local kit, calls = recorder()
		obsidian.ui = { canvas = function() return kit end }
		e.units.me = { position = { x = 0, y = 0, z = 0 } }
		e.units.base = { position = { x = 100, y = 5, z = 0 } }
		local list = {
			{ icon = "white", state = "pending", type = "objective_carry_object", position = { { x = 100, y = 0, z = 0 } } },
			{ icon = "grey", state = "complete", position = { { x = 100, y = 1, z = 0 } } },
			{ icon = "behind", state = "complete", position = { { x = -100, y = -5, z = 0 } } },
		}
		local mm = { get_objectives = function() return list end }
		local api = { game = { in_mission = function() return true end, my_unit = function() return "me" end,
			state = function() return { mission_manager = mm } end,
			slaves = function(n) return n == "droppoint" and { base = { state = {} } } or {} end } }
		local env = E.env(api)
		env.config.get = function() return nil end
		env.view = { forward = { x = 1, y = 0, z = 0 } }
		compass().start(env)
		env.state.active = true
		local function arrows()
			for i = #calls, 1, -1 do calls[i] = nil end
			for _, f in ipairs(FRAMES) do f.fn() end
			local n = 0
			for _, call in ipairs(calls) do if call[1] == "poly" then n = n + 1 end end
			return n
		end
		eq(arrows(), 0, "nothing but a finished objective past the ends")
		local order = {}
		for i, icon in ipairs(compass().icons) do order[icon.icon] = i end
		assert(order.grey < order.white, "under the white one")
		assert(order.icon_map_objective_bunker_01 < order.white, "the destination, grey for now, too")
		eq(compass().icons[order.grey].color[1], 128)
		eq(compass().icons[order.white].color, nil)
		list[3].state = "pending"
		eq(arrows(), 2, "one triangle and its outline")
		obsidian.ui = nil
		E.remove()
	end },

	{ "the strip draws in third person in a mission and shows an objective at its bearing", function()
		local e = E.install()
		local kit, calls = recorder()
		obsidian.ui = { canvas = function() return kit end }
		e.units.me = { position = { x = 0, y = 0, z = 0 } }
		local mm = { get_objectives = function() return { { icon = "icon_obj", state = "pending", position = { { x = 100, y = 0, z = 0 } } } } end }
		local api = { game = { in_mission = function() return true end, my_unit = function() return "me" end, state = function() return { mission_manager = mm } end } }
		local env = E.env(api)
		env.config.get = function() return nil end
		env.view = { forward = { x = 1, y = 0, z = 0 } }
		compass().start(env)
		local function frame() for _, f in ipairs(FRAMES) do f.fn() end end
		frame()
		eq(#calls, 0, "top-down: nothing")
		env.state.active = true
		frame()
		local letters = {}
		for _, call in ipairs(calls) do
			if call[1] == "text" then letters[call[2]] = true end
		end
		local icon = compass().icons[1]
		assert(icon and icon.icon == "icon_obj", "the objective's map icon, for the HUD to draw")
		near(icon.x, 960, "east of the Helldiver while facing east: the middle of the screen")
		assert(letters["90"], "the heading under the strip, on the canvas")
		assert(not letters["45"] and not letters.E, "no numbers on the strip, and the letters not on the canvas")
		local drawn, texts = {}, {}
		local gui = setmetatable({ gui = "raw" }, { __index = function(_, name) return function(_, ...) drawn[#drawn + 1] = { name, ... } end end })
		Vector2, Color = function(a, b) return { a, b } end, function(...) return { ... } end
		Gui = { text = function(raw, str, font, size, material, pos) texts[#texts + 1] = { raw = raw, str = str, z = pos.z } end }
		compass().draw_icons({ hd_gui = gui })
		local east = nil
		for _, t in ipairs(texts) do if t.str == "E" then east = t end end
		assert(east and east.raw == "raw", "E on the HUD's gui")
		eq(east.z < compass().ICON_LAYER, true, "under the icons")
		Gui = nil
		local image
		for _, d in ipairs(drawn) do if d[1] == "image" then image = d end end
		eq(image[2], "icon_obj", "on the HUD's gui")
		eq(drawn[3][1], "image") eq(drawn[3][2], "basicbox_01", "the panel first, under the icons")
		eq(drawn[#drawn][1], "set_ignore_size_scale", "the gui's scales are given back")
		Vector2, Color = nil, nil
		obsidian.ui = nil
		E.remove()
	end },

	{ "the one who carries or leads is told from the others", function()
		local c = compass()
		local at = { me = { x = 0, y = 0 }, pal = { x = 50, y = 0 }, civilian = { x = 45, y = 0 }, near = { x = 10, y = 0 }, far = { x = 90, y = 0 } }
		local slaves = { objective_carry_object = { case = { state = { mission_state = "pending", carrier = "me", intended_drop_off_unit = "far" } } } }
		local function burden(who)
			return c.burden(function(n) return slaves[n] end, who, { "me", "pal" }, function(u) return at[u] ~= nil end, function(u) return at[u] end)
		end
		local what, to = burden("me")
		eq(what, "carry") eq(to, "far", "the bunker the game names")
		eq(burden("pal"), nil)
		slaves = { npc_escort = { civilian = { state = { following_unit = true } } } }
		eq(burden("pal"), "lead", "the nearest leads, as only the host knows who does") eq(burden("me"), nil)
		slaves.npc_escort.civilian.state.follow_unit = "me"
		eq(burden("me"), "lead") eq(burden("pal"), nil)
		slaves.npc_escort.civilian.state.in_goal = true
		eq(burden("me"), nil, "in the bunker")
		local drops = { { x = 90, y = 0, unit = "far", dim = true }, { x = 10, y = 0, unit = "near", dim = true } }
		eq(c.guide(drops, nil, at.me).unit, "near", "none named: the nearest")
		eq(drops[2].color, c.GUIDE) eq(drops[2].dim, nil)
		eq(c.guide(drops, "far", at.me).unit, "far")
	end },

	{ "an artillery shell goes to its cannon, not to a bunker", function()
		local e = E.install()
		local kit = recorder()
		obsidian.ui = { canvas = function() return kit end }
		e.units.me = { position = { x = 0, y = 0, z = 0 } }
		e.units.pal = { position = { x = 3, y = 0, z = 0 } }
		e.units.base = { position = { x = 20, y = 5, z = 0 } }
		e.units.cannon = { position = { x = 100, y = 0, z = 0 } }
		local cannon = { icon = "cannon", state = "pending", type = "objective_interact_object", position = { { x = 100, y = 0, z = 0 } } }
		local case = { icon = "case", state = "pending", type = "objective_carry_object", position = { { x = 2, y = 0, z = 0 } } }
		local list = { cannon, case }
		local shell = { mission_state = "pending", carrier = "me", intended_drop_off_unit = "cannon" }
		local slaves = { droppoint = { base = { state = {} } }, objective_carry_object = { shell = { state = shell } } }
		local mm = { get_objectives = function() return list end }
		local env = E.env({ game = { in_mission = function() return true end, my_unit = function() return "me" end,
			state = function() return { mission_manager = mm } end, slaves = function(n) return slaves[n] or {} end } })
		env.config.get = function() return nil end
		env.view = { forward = { x = 1, y = 0, z = 0 } }
		local c = compass()
		c.start(env)
		env.state.active = true
		local function icons()
			for _, f in ipairs(FRAMES) do f.fn() end
			local out = {}
			for _, i in ipairs(c.icons) do out[i.icon] = i end
			return out
		end
		local seen = icons()
		eq(seen.cannon.color, c.GUIDE, "the cannon in yellow")
		eq(seen[c.DROP_ICON].color[1], 128, "the bunker stays grey")
		assert(seen.case, "a suitcase lying near stays on the compass")
		list = { cannon }
		slaves.droppoint = nil
		eq(icons().cannon.color, c.GUIDE, "a mission without a bunker")
		cannon.objective_hidden_data = {}
		seen = icons()
		eq(seen.cannon, nil) eq(seen[c.CANNON_ICON].color, c.GUIDE, "a cannon not found yet")
		cannon.objective_hidden_data = nil
		shell.carrier = "pal"
		eq(icons().cannon.color, nil, "in another's hands: white")
		-- A suitcase names no place to go: the bunker, as before.
		list, slaves.droppoint = { cannon, case }, { base = { state = {} } }
		shell.carrier, shell.intended_drop_off_unit = "me", nil
		seen = icons()
		eq(seen[c.DROP_ICON].color, c.GUIDE) eq(seen.cannon.color, nil) eq(seen.case, nil, "the suitcase in hand")
		obsidian.ui = nil
		E.remove()
	end },

	{ "the suitcase in hand leaves the compass, another one stays", function()
		local c = compass()
		local places = { { x = 80, y = 0, type = "objective_carry_object" }, { x = 1, y = 1, type = "objective_carry_object" }, { x = 0, y = 0, type = "objective_kill" } }
		c.drop_carried(places, { x = 0, y = 0 })
		eq(#places, 2) eq(places[1].x, 80) eq(places[2].type, "objective_kill")
		c.drop_carried(places, { x = 0, y = 0 })
		eq(#places, 2, "none near: nothing leaves")
	end },

	{ "the line to the bunker goes from past the dot to the icon, or to the end of the strip", function()
		local c = compass()
		local from, long = c.guide_line(100, 500, 30, 4, 5)
		eq(from, 7) eq(long, 78)
		from, long = c.guide_line(-100, 500, 30, 4, 5)
		eq(from, -85) eq(long, 78)
		from, long = c.guide_line(900, 500, 30, 4, 5)
		eq(from + long, 250, "the end of the strip")
		eq(c.guide_line(10, 500, 30, 4, 5), nil, "looking at it")
	end },
}
