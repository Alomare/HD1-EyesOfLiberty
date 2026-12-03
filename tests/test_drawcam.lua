-- The drawn camera (src/drawcam.lua): the renderer gets one of COUNT copies of the camera, in turn, so the
-- ones it may still read for the frames before are never written.
local function setup()
	local w = { spawned = {}, alive = {}, drawn = {}, updated = {} }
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
		update_unit = function(world, u) w.updated[#w.updated + 1] = world .. ":" .. u end,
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
	obsidian.module("src/drawcam").start(w.env)
	local hook
	for _, h in ipairs(HOOKS) do if h.target == "WorldManager" and h.method == "render" then hook = h end end
	w.hook = hook
	-- One frame: what the renderer is handed, as the engine would read it later.
	function w.render(fail)
		return hook.fn(function(self, extra)
			eq(self, "manager")
			eq(extra, "extra")
			local u = w.viewport.camera_unit
			w.drawn[#w.drawn + 1] = u
			if fail then error("render failed", 0) end
			return "one", nil
		end, "manager", "extra")
	end
	return w
end

local function clean()
	for _, name in ipairs({ "Unit", "World", "Camera", "CameraManager" }) do rawset(_G, name, nil) end
end

return {
	{ "the renderer gets a copy no frame of the last COUNT - 1 got, each with the view of its frame", function()
		local w = setup()
		eq(w.hook.opts.part, "view")
		local count = obsidian.module("src/drawcam").COUNT
		eq(count >= 4, true, "a renderer three frames late still reads the view of its frame")
		w.render()
		local first = w.drawn[1]
		eq(first ~= "live", true, "not the camera the game writes")
		local a = w.cams[first]
		eq(a.pos, "p1") eq(a.rot, "r1") eq(a.fov, 1.2) eq(a.near, 0.05) eq(a.far, 900)
		eq(w.updated[1], "mission:" .. first, "its world pose is brought up to date")
		-- The next frames write the game's camera while the renderer may still read the first copy.
		local seen = { [first] = true }
		for i = 2, count do
			w.live.pos, w.live.rot, w.live.fov = "p" .. i, "r" .. i, 1
			w.render()
			local u = w.drawn[i]
			eq(seen[u] == nil and u ~= "live", true, "another copy on frame " .. i)
			seen[u] = true
			eq(w.cams[u].pos, "p" .. i)
			eq(a.pos, "p1", "the first keeps its view on frame " .. i)
		end
		w.render()
		eq(w.drawn[count + 1], first, "then the first again")
		eq(#w.spawned, count, "COUNT cameras, no more")
		clean()
	end },

	{ "the game's camera is back after the render, results and errors pass through", function()
		local w = setup()
		local a, b = w.render()
		eq(a, "one") eq(b, nil)
		eq(w.viewport.camera_unit, "live")
		local ok, err = pcall(w.render, true)
		eq(ok, false)
		eq(err, "render failed")
		eq(w.viewport.camera_unit, "live")
		clean()
	end },

	{ "the top-down camera is drawn as the game draws it", function()
		local w = setup()
		w.env.state.active = false
		w.render()
		eq(w.drawn[1], "live")
		eq(#w.spawned, 0)
		w.env.state.active, w.env.view = true, nil
		w.render()
		eq(w.drawn[2], "live")
		w.env.view = { world = "mission" }
		w.viewport.destroyed = true
		w.render()
		eq(w.drawn[3], "live", "a viewport already destroyed is left alone")
		w.viewport.destroyed = nil
		w.on = false
		w.render()
		eq(w.drawn[4], "live", "nothing is spawned in a world that is off")
		w.on, w.alive.live = true, nil
		w.render()
		eq(w.drawn[5], "live", "a camera that is gone is not read")
		eq(#w.spawned, 0)
		eq(#LOGS, 0)
		clean()
	end },

	{ "another world, or a camera that went with one, gets new cameras", function()
		local w = setup()
		local count = obsidian.module("src/drawcam").COUNT
		for _ = 1, count do w.render() end
		w.alive[w.spawned[1]] = nil
		w.render()
		eq(#w.spawned, count + 1, "only the lost one is made again")
		eq(w.alive[w.drawn[count + 1]], true)
		w.world = "ship" -- env.view still holds the world before
		w.render()
		w.render()
		eq(#w.spawned, count + 3)
		eq(w.drawn[count + 2]:sub(1, 4), "ship")
		eq(w.drawn[count + 3]:sub(1, 4), "ship")
		clean()
	end },

	{ "where the cameras can't be made, the game's own is drawn, and the log says so once", function()
		local w = setup()
		w.no_spawn = true
		w.render()
		w.render()
		eq(w.drawn[1], "live")
		eq(w.drawn[2], "live")
		eq(#LOGS, 1)
		clean()
	end },
}
