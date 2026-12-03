-- The drawn camera. The renderer runs a frame behind the game, and reads the camera as it starts to
-- draw, not as the frame is handed over (World units are handed over, the camera is not). With the
-- frame rate capped, it often starts on frame N just as the game updates frame N+1, so now and then
-- frame N was drawn from the camera of N+1: for one frame the view was a step ahead, and the Helldiver
-- seemed to slip back and catch up. While sprinting at 30 FPS, recordings of the window held 9 and 20
-- such frames in 50 seconds, always one frame of movement; with two cameras in turn, none (probes
-- 2026-11-30). Lua itself never saw it: the camera, the mover and the drawn body always agreed.
-- The flicker to the top-down view that 0.1.1 fixed (camera.lua quiet_update) was the same read.
--
-- Two copies were not enough at a low frame rate: with the renderer the slower side, it can start a
-- frame two or more game frames late, and a copy written again by then drew the view of a later
-- frame. The view then stepped ahead and back while moving, a step as long as a frame of movement,
-- so the screen shook harder the lower the frame rate went. COUNT copies in turn leave each one
-- untouched for COUNT - 1 frames after it is handed over.
--
-- So the camera the game and the mods write is never the one drawn. ViewportProxy.render hands the
-- renderer the camera of viewport.camera_unit; around WorldManager.render that is one of COUNT copies,
-- in turn, set just before. Everything else (the HUD, the aim, camera particles, other mods) keeps the
-- game's camera, with the view of this frame. Off in the top-down view.
local scoped = obsidian.module("src/scoped")

local M = {}

local function g(name) return rawget(_G, name) end

M.UNIT = "core/units/camera" -- what ViewportProxy.init spawns
M.COUNT = 4                  -- copies drawn in turn
M.world = nil                -- the world the cameras are in
M.units = {}
M.turn = 0

-- The camera to draw this frame in `world`, set to the view of `live`.
function M.copy(world, live)
	local U, C, W = g("Unit"), g("Camera"), g("World")
	-- The cameras of a world that is gone went with it.
	if M.world ~= world then M.world, M.units = world, {} end
	M.turn = M.turn % M.COUNT + 1
	local unit = M.units[M.turn]
	if not (unit and U.alive(unit)) then
		unit = W.spawn_unit(world, M.UNIT)
		M.units[M.turn] = unit
	end
	local from, to = U.camera(live, "camera"), U.camera(unit, "camera")
	C.set_local_position(to, unit, C.world_position(from))
	C.set_local_rotation(to, unit, C.world_rotation(from))
	C.set_vertical_fov(to, C.vertical_fov(from))
	C.set_near_range(to, C.near_range(from))
	C.set_far_range(to, C.far_range(from))
	W.update_unit(world, unit)
	return unit
end

-- The camera to draw this frame for a viewport, nil when it draws nothing or is being taken down. The
-- world is the viewport's: env.view can still hold one that was just destroyed.
function M.next(viewport)
	if type(viewport) ~= "table" or rawget(viewport, "destroyed") then return nil end
	local live = viewport.camera_unit
	if not (live and g("Unit").alive(live)) or not viewport:is_active() then return nil end
	local proxy = viewport:get_world_proxy()
	if not (proxy and proxy:is_active()) then return nil end
	return M.copy(proxy:get_world(), live)
end

function M.start(env)
	local failed = false
	obsidian.hook("WorldManager", "render", function(original, ...)
		if failed or not (env.state.active and env.view) then return original(...) end
		local cm = g("CameraManager")
		local viewport = type(cm) == "table" and cm.viewport
		local ok, unit = pcall(M.next, viewport)
		if ok and not unit then return original(...) end
		if not ok then
			failed = true
			env.log("Eyes of Liberty: drawn camera stopped: " .. tostring(unit))
			return original(...)
		end
		return scoped.swap(viewport, "camera_unit", unit, original, ...)
	end, env.VIEW)
end

return M
