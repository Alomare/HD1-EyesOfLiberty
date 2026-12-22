-- The drawn camera. The renderer runs a frame behind the game, and reads the camera as it starts to
-- draw. With the frame rate capped, it often starts on frame N just as the game updates frame N+1, so
-- now and then frame N was drawn from the camera of N+1: for one frame the view was a step ahead, and
-- the Helldiver seemed to slip back and catch up. While sprinting at 30 FPS, recordings of the window
-- held 9 and 20 such frames in 50 seconds (probes 2026-11-30). Lua itself never saw it: the camera, the
-- mover and the drawn body always agreed. The flicker to the top-down view that 0.1.1 fixed
-- (camera.lua quiet_update) was the same read.
--
-- So the renderer gets a copy of the camera that the game and the mods never write, one of COUNT in
-- turn: a renderer running late still finds the view of its own frame there.
--
-- When the copy is written matters. The pose of a camera unit goes to the renderer with the scene, at
-- World.update_scene, not when the renderer starts. 1.2.3 and 1.2.4 wrote the copy at WorldManager.render,
-- after the scene update, so the renderer drew each copy with the pose it had been given COUNT frames
-- before: the world lagged the mouse by COUNT frames, while the HUD, drawn with the game's camera, ran
-- ahead of it. Now the copy is written just before the scene update of the frame that draws it (the
-- game's camera is final by then: CameraManager.update runs in the state update, before WorldManager), and
-- WorldManager.render hands it to the renderer.
--
-- Everything else (the HUD, the aim, camera particles, other mods) keeps the game's camera. Off in the
-- top-down view.
local slot = obsidian.module("src/slot")
local obsidian, g = slot.obsidian, slot.g
local scoped = obsidian.module("src/scoped")

local M = {}

M.UNIT = "core/units/camera" -- what ViewportProxy.init spawns
M.COUNT = 3                  -- copies drawn in turn
M.world = nil                -- the world the cameras are in
M.units = {}
M.turn = 0
M.ready = nil                -- the copy written for this frame, until the render takes it

-- The viewport, its live camera and its world, or nil when it draws nothing or is being taken down. The
-- world is the viewport's: env.view can still hold one that was just destroyed.
function M.target(viewport)
	if type(viewport) ~= "table" or rawget(viewport, "destroyed") then return nil end
	local live = viewport.camera_unit
	if not (live and g("Unit").alive(live)) or not viewport:is_active() then return nil end
	local proxy = viewport:get_world_proxy()
	if not (proxy and proxy:is_active()) then return nil end
	return live, proxy:get_world()
end

-- Writes the view of `live` into `unit`, a camera of `world`.
local function write(world, unit, live)
	local U, C, W = g("Unit"), g("Camera"), g("World")
	-- The game's camera as this frame left it (its world pose is brought up to date first).
	W.update_unit(world, live)
	local from, to = U.camera(live, "camera"), U.camera(unit, "camera")
	C.set_local_position(to, unit, C.world_position(from))
	C.set_local_rotation(to, unit, C.world_rotation(from))
	C.set_vertical_fov(to, C.vertical_fov(from))
	C.set_near_range(to, C.near_range(from))
	C.set_far_range(to, C.far_range(from))
	W.update_unit(world, unit)
end

-- Before the scene update of `world`: the next copy in turn gets this frame's view. A second scene update
-- in the same frame writes the same copy again.
function M.prepare(world, viewport)
	local live, vworld = M.target(viewport)
	if not live or vworld ~= world then return end
	local U, W = g("Unit"), g("World")
	-- The cameras of a world that is gone went with it.
	if M.world ~= world then M.world, M.units, M.ready = world, {}, nil end
	local unit = M.ready
	if not (unit and U.alive(unit)) then
		M.turn = M.turn % M.COUNT + 1
		unit = M.units[M.turn]
		if not (unit and U.alive(unit)) then
			unit = W.spawn_unit(world, M.UNIT)
			M.units[M.turn] = unit
		end
	end
	write(world, unit, live)
	M.ready = unit
end

-- At the render: the copy written for this frame, or nil (the game's camera is drawn). Taken once.
function M.take(viewport)
	local unit = M.ready
	M.ready = nil
	if not unit then return nil end
	local live, world = M.target(viewport)
	if not live or world ~= M.world or not g("Unit").alive(unit) then return nil end
	return unit
end

function M.start(env)
	local warned, wait = false, 0
	local function stop(err)
		wait, M.ready = 300, nil
		if warned then return end
		warned = true
		env.log("Eyes of Liberty: drawn camera: " .. tostring(err))
	end
	local function viewport()
		local cm = g("CameraManager")
		return type(cm) == "table" and cm.viewport
	end
	obsidian.hook("World", "update_scene", function(original, world, ...)
		if wait == 0 and env.state.active and env.view then
			local ok, err = pcall(M.prepare, world, viewport())
			if not ok then stop(err) end
		end
		return original(world, ...)
	end, env.VIEW)
	obsidian.hook("WorldManager", "render", function(original, ...)
		if wait > 0 then wait = wait - 1 end
		if wait > 0 or not (env.state.active and env.view) then
			M.ready = nil
			return original(...)
		end
		local vp = viewport()
		local ok, unit = pcall(M.take, vp)
		if not ok then
			stop(unit)
			return original(...)
		end
		if not unit then return original(...) end
		return scoped.swap(vp, "camera_unit", unit, original, ...)
	end, env.VIEW)
end

return M
