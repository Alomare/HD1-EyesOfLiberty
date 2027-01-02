-- The sound of split screen: heard from every view. The game listens from one place, its camera's, so a
-- player away from the first one heard nothing of what happened around them. The engine hears a sound from the
-- listener nearest to it. Listener 0 stays the game's (src/camera.lua moves it with the first view).
local M = {}

local g = function(name) return rawget(_G, name) end

local held = nil        -- { world, n }: the sound world with more than one listener, and how many

-- One listener per view. world: the sound world of the mission; poses: where each view stands, the first one's unused.
function M.views(world, poses)
	local T, n = g("TimpaniWorld"), #poses
	if held and held.world ~= world then held = nil end
	if not held or held.n ~= n then
		for i = (held and held.n or 1), n - 1 do T.set_listener_mode(world, i, T.LISTENER_3D) end
		local ids = {}
		for i = 1, n do ids[i] = i - 1 end
		T.set_listeners(world, unpack(ids))
		held = { world = world, n = n }
	end
	for i = 2, n do T.set_listener(world, i - 1, poses[i]) end
end

-- Back to the game's own listener.
function M.stop(alive)
	if not held then return end
	local world = held.world
	held = nil
	if alive ~= false then g("TimpaniWorld").set_listeners(world, 0) end
end

return M
