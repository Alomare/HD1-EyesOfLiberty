-- The drawn camera (src/drawcam.lua): before the scene update of a frame, one of COUNT copies of the
-- camera gets the view of that frame, and the render of that frame draws it. The copies the renderer may
-- still read for the frames before are never written.
local function setup()
	local w = { spawned = {}, alive = {}, drawn = {}, updated = {}, log = {} }
	local live = { unit = "live", pos = "p1", rot = "r1", fov = 1.2, near = 0.05, far = 900 }
	w.live = live
	w.cams = { live = live }
	rawset(_G, "Unit", {
		alive = function(u) return w.alive[u] == true end,
		camera = function(u, name)
			eq(name, "camera")
			return w.cams[u]
		end,
	})
	w.alive.live = true
	rawset(_G, "World", {
		spawn_unit = function(world, path)
			eq(path, "core/units/camera")
			if w.no_spawn then error("no unit") end
			local u = world .. "-cam" .. (#w.spawned + 1)
			w.spawned[#w.spawned + 1] = u
			w.alive[u], w.cams[u] = true, { unit = u }
			return u
		end,
		update_unit = function(world, u)
			w.updated[#w.updated + 1] = world .. ":" .. u
			w.log[#w.log + 1] = "update_unit " .. u
		end,
	})
	rawset(_G, "Camera", {
		world_position = function(c) return c.pos end,
		world_rotation = function(c) return c.rot end,
		vertical_fov = function(c) return c.fov end,
		near_range = function(c) return c.near end,
		far_range = function(c) return c.far end,
		set_local_position = function(c, u, v) eq(c.unit, u) c.pos = v end,
		set_local_rotation = function(c, u, v) eq(c.unit, u) c.rot = v end,
		set_vertical_fov = function(c, v) c.fov = v end,
		set_near_range = function(c, v) c.near = v end,
		set_far_range = function(c, v) c.far = v end,
	})
	w.world, w.on = "mission", true
	w.viewport = { camera_unit = "live", is_active = function() return w.on end,
		get_world_proxy = function() return { get_world = function() return w.world end, is_active = function() return w.on end } end }
	rawset(_G, "CameraManager", { viewport = w.viewport })
	w.env = { state = { active = true }, view = { world = "mission" }, VIEW = { part = "view" },
		log = function(s) LOGS[#LOGS + 1] = s end }
	local dc = obsidian.module("src/drawcam")
	dc.world, dc.units, dc.turn, dc.ready = nil, {}, 0, nil
	dc.start(w.env)
	for _, h in ipairs(HOOKS) do
		if h.target == "WorldManager" and h.method == "render" then w.render_hook = h end
		if h.target == "World" and h.method == "update_scene" then w.scene_hook = h end
	end
	-- The scene update of a world: what each copy holds then is what the renderer will draw it with.
	function w.scene(world)
		world = world or w.world
		return w.scene_hook.fn(function(wd)
			eq(wd, world)
			w.log[#w.log + 1] = "scene " .. wd
			w.given = {}
			for u, c in pairs(w.cams) do w.given[u] = c.pos end
			return "scened"
		end, world)
	end
	-- The render: which camera the renderer is handed, and the pose the scene update gave it.
	function w.render(fail)
		return w.render_hook.fn(function(self, extra)
			eq(self, "manager")
			eq(extra, "extra")
			local u = w.viewport.camera_unit
			w.drawn[#w.drawn + 1] = u
			w.drawn_pos = w.given and w.given[u]
			if fail then error("render failed", 0) end
			return "one", nil
		end, "manager", "extra")
	end
	function w.frame(i)
		w.live.pos, w.live.rot = "p" .. i, "r" .. i
		w.scene()
		w.render()
	end
	return w
end

local function clean()
	for _, name in ipairs({ "Unit", "World", "Camera", "CameraManager" }) do rawset(_G, name, nil) end
end

return {
	{ "each frame draws a copy that the scene update of that frame gave the view of that frame", function()
		local w = setup()
		eq(w.render_hook.opts.part, "view")
		eq(w.scene_hook.opts.part, "view")
		local count = obsidian.module("src/drawcam").COUNT
		eq(count >= 2, true)
		local seen = {}
		for i = 1, count do
			w.frame(i)
			local u = w.drawn[i]
			eq(u ~= "live", true, "not the camera the game writes, frame " .. i)
			eq(seen[u], nil, "another copy on frame " .. i)
			seen[u] = true
			eq(w.drawn_pos, "p" .. i, "drawn with the view of its own frame, " .. i)
			eq(w.cams[u].rot, "r" .. i)
		end
		local first = w.drawn[1]
		eq(w.cams[first].pos, "p1", "the first copy keeps its view for COUNT - 1 frames")
		w.frame(count + 1)
		eq(w.drawn[count + 1], first, "then the first again")
		eq(w.drawn_pos, "p" .. (count + 1))
		eq(#w.spawned, count, "COUNT cameras, no more")
		eq(w.cams[first].fov, 1.2) eq(w.cams[first].near, 0.05) eq(w.cams[first].far, 900)
		clean()
	end },

	{ "the copy is written before the scene update, after the game's camera is brought up to date", function()
		local w = setup()
		w.frame(1)
		local u = w.drawn[1]
		eq(table.concat(w.log, ","), "update_unit live,update_unit " .. u .. ",scene mission")
		clean()
	end },

	{ "a second scene update in one frame writes the same copy again", function()
		local w = setup()
		w.live.pos = "p1"
		w.scene()
		w.live.pos = "p1b"
		w.scene()
		w.render()
		eq(#w.spawned, 1)
		eq(w.drawn_pos, "p1b")
		clean()
	end },

	{ "the scene update of another world, or a render with no scene update, draws the game's camera", function()
		local w = setup()
		w.scene("ship")
		w.render()
		eq(w.drawn[1], "live", "another world writes nothing")
		eq(#w.spawned, 0)
		w.frame(2)
		eq(w.drawn[2] ~= "live", true)
		w.render()
		eq(w.drawn[3], "live", "a copy is drawn once, by the render of its frame")
		clean()
	end },

	{ "the game's camera is back after the render, results and errors pass through", function()
		local w = setup()
		eq(w.scene(), "scened")
		local a, b = w.render()
		eq(a, "one") eq(b, nil)
		eq(w.viewport.camera_unit, "live")
		w.scene()
		local ok, err = pcall(w.render, true)
		eq(ok, false)
		eq(err, "render failed")
		eq(w.viewport.camera_unit, "live")
		clean()
	end },

	{ "the top-down camera is drawn as the game draws it", function()
		local w = setup()
		w.env.state.active = false
		w.frame(1)
		eq(w.drawn[1], "live")
		eq(#w.spawned, 0)
		w.env.state.active, w.env.view = true, nil
		w.frame(2)
		eq(w.drawn[2], "live")
		w.env.view = { world = "mission" }
		w.viewport.destroyed = true
		w.frame(3)
		eq(w.drawn[3], "live", "a viewport already destroyed is left alone")
		w.viewport.destroyed = nil
		w.on = false
		w.frame(4)
		eq(w.drawn[4], "live", "nothing is spawned in a world that is off")
		w.on, w.alive.live = true, nil
		w.frame(5)
		eq(w.drawn[5], "live", "a camera that is gone is not read")
		eq(#w.spawned, 0)
		eq(#LOGS, 0)
		clean()
	end },

	{ "the view switched off between the scene update and the render draws the game's camera", function()
		local w = setup()
		w.scene()
		w.env.state.active = false
		w.render()
		eq(w.drawn[1], "live")
		w.env.state.active = true
		w.render()
		eq(w.drawn[2], "live", "the copy of an earlier frame is not drawn later")
		clean()
	end },

	{ "another world, or a camera that went with one, gets new cameras", function()
		local w = setup()
		local count = obsidian.module("src/drawcam").COUNT
		for i = 1, count do w.frame(i) end
		w.alive[w.spawned[1]] = nil
		w.frame(count + 1)
		eq(#w.spawned, count + 1, "only the lost one is made again")
		eq(w.alive[w.drawn[count + 1]], true)
		w.world = "ship"
		w.frame(count + 2)
		w.frame(count + 3)
		eq(#w.spawned, count + 3)
		eq(w.drawn[count + 2]:sub(1, 4), "ship")
		eq(w.drawn[count + 3]:sub(1, 4), "ship")
		clean()
	end },

	{ "where the cameras can't be made, the game's own is drawn, and the log says so once", function()
		local w = setup()
		w.no_spawn = true
		w.frame(1)
		w.frame(2)
		eq(w.drawn[1], "live")
		eq(w.drawn[2], "live")
		eq(#LOGS, 1)
		clean()
	end },
}
