-- Carried objectives (src/carried.lua): not drawn through walls while third person is on.
local function start()
	local w = { shown = { case = true, shell = true }, alive = { case = true, shell = true }, calls = 0,
		slaves = { case = { state = { mission_state = "pending" } }, shell = { state = { mission_state = "pending" } } } }
	rawset(_G, "Unit", { alive = function(u) return w.alive[u] == true end })
	rawset(_G, "MaterialAux", { set_shader_pass_flag = function(unit, _, _, flag, on, children)
		eq(flag, "silhouette")
		eq(children, true)
		w.shown[unit], w.calls = on, w.calls + 1
	end })
	local env = { VIEW = { part = "view" }, on_pose = {}, on_release = {}, log = function(s) error(s) end,
		api = { game = { slaves = function(name) eq(name, "objective_carry_object") return w.slaves end } } }
	obsidian.module("src/carried").start(env)
	w.pose, w.release = env.on_pose[1], env.on_release[1]
	return w
end

return {
	{ "carried objectives lose the silhouette in third person and get it back in top-down", function()
		local w = start()
		w.pose()
		eq(w.shown.case, false)
		eq(w.shown.shell, false)
		w.pose()
		eq(w.calls, 2, "once per object")
		w.release()
		eq(w.shown.case, true)
		eq(w.shown.shell, true)
		w.pose()
		eq(w.shown.case, false, "third person again")
	end },

	{ "an object the game sets up again is hidden again", function()
		local w = start()
		w.pose()
		local h = HOOKS[1]
		eq(h.target .. "." .. h.method, "ObjectiveCarryObjectComponent.setup_slave")
		h.fn(function(_, unit) w.shown[unit] = true end, {}, "case", w.slaves.case)
		w.pose()
		eq(w.shown.case, false)
	end },

	{ "delivered, lost and gone objects don't get it back", function()
		local w = start()
		w.slaves.wreck, w.alive.wreck = { state = { mission_state = "failed" } }, true
		w.pose()
		w.slaves.case.state.last_pickup_state = 1
		w.alive.shell, w.slaves.shell = nil, nil
		w.release()
		eq(w.shown.case, false, "delivered")
		eq(w.shown.wreck, false, "lost")
		eq(w.shown.shell, false, "gone")
	end },
}
