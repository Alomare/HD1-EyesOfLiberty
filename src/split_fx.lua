-- The effects the game puts on the camera (weather, the red of an alarm), in every view of split screen.
-- The game hangs one of each on its camera (CameraManager.camera_particles), so only the first view had
-- rain, snow, wind and embers. Each other view gets a copy on its camera, kept while the game keeps the
-- first; the camera of the view (src/camera.lua, fit_particles) sizes it like the first view's.
local M = {}

local g = function(name) return rawget(_G, name) end

-- cm: the game's camera manager. one: the first view's camera module, which notes every effect by name.
-- slots: the slots by view.
function M.follow(cm, one, slots)
	local live = cm.camera_particles
	if type(live) ~= "table" then return end
	for k = 2, #slots do
		local slot = slots[k]
		local own, W = slot.cm.camera_particles, g("World")
		for name, info in pairs(one.particles) do
			if live[name] and not own[name] and info.effect then
				own[name] = W.create_particles(slot.view_proxy:get_world(), info.effect, g("Unit").world_position(slot.view.camera_unit, 0))
				local w, h = slot.view:window()
				slot.camera.particles[name] = { aspect = info.stretch and h > 0 and w / h / 1.777778 or 1, scale = 1, alarm = info.alarm }
				slot.camera.link_particle(slot.cm, name)
			end
		end
		for name, id in pairs(own) do
			if not live[name] then
				own[name], slot.camera.particles[name] = nil, nil
				W.stop_spawning_particles(slot.view_proxy:get_world(), id)
			end
		end
	end
end

-- A view closes: its copies go with its camera, which they are linked to.
function M.forget(slot)
	if slot.k > 1 and slot.camera then
		for name in pairs(slot.camera.particles) do slot.camera.particles[name] = nil end
	end
end

return M
