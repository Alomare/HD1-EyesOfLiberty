-- Carried objectives (briefcases, artillery shells, crates) without the grey shape the game draws of them
-- through walls. It is the "silhouette" shader pass, which ObjectiveCarryObjectComponent.setup_slave turns
-- on for each: needed from above, where a wall can cover them, but from behind the shoulder it shows what
-- the Helldiver can't see. The top-down camera gives it back.
local M = {}

local function g(name) return rawget(_G, name) end

M.COMPONENT = "objective_carry_object"
M.hidden = {} -- unit -> true once its silhouette is off

local function silhouette(unit, on)
	g("MaterialAux").set_shader_pass_flag(unit, nil, nil, "silhouette", on, true)
end

function M.hide(slaves)
	local alive = g("Unit").alive
	for unit in pairs(M.hidden) do
		if not alive(unit) then M.hidden[unit] = nil end
	end
	for unit in pairs(slaves) do
		if not M.hidden[unit] and alive(unit) then
			M.hidden[unit] = true
			silhouette(unit, false)
		end
	end
end

-- The game itself turns it off on a delivered (pickup state 1) or lost object: those stay without.
function M.give_back(slaves)
	local hidden = M.hidden
	M.hidden = {}
	for unit, ctx in pairs(slaves) do
		local st = ctx.state
		if hidden[unit] and g("Unit").alive(unit) and st.mission_state ~= "failed" and st.last_pickup_state ~= 1 then
			silhouette(unit, true)
		end
	end
end

function M.start(env)
	local function slaves() return env.api.game.slaves(M.COMPONENT) or {} end
	obsidian.hook("ObjectiveCarryObjectComponent", "setup_slave", function(original, self, unit, ...)
		M.hidden[unit] = nil
		return original(self, unit, ...)
	end, env.VIEW)
	table.insert(env.on_pose, function() M.hide(slaves()) end)
	table.insert(env.on_release, function() M.give_back(slaves()) end)
end

return M
