-- Eagle-1 in third person: an aircraft flies over each Eagle attack. Contributed by carloscavalo
-- (https://github.com/carloscavalo): the model (made from the game's Pelican, res/eagle_01.unit), the
-- engine flames and the flight. Drawn only: damage, aim and timing of the attacks stay the game's.
--
-- An attack is an entity with one of three components, whose setup_slave runs once on every machine of
-- the lobby with the place and turn of the attack: AirstrikeComponent (airstrike, dive bomb),
-- NapalmstrikeComponent and StrafingrunComponent (both strafing runs, close air support). A strafing
-- run gets its aircraft when the guns stop, the bombs get it at once.
--
-- The unit's own particles are named to res/engine_silent.*, which draws nothing, so that the flames
-- here (engine_fx, one at each nozzle) are the only ones.
local radar = obsidian.module("src/radar")

local M = {}

local function g(name) return rawget(_G, name) end

M.UNIT = "eyesofliberty/eagle_01"
M.ENGINE_FX = "eyesofliberty/eagle/engine_fx"
M.PACKAGE = "resource_packages/mission_common" -- holds the textures of the model
M.DIVE_BOMB = "gameobjects/dive_bomb_01"
M.NOZZLES = { { -1.4737, -5.814, 3.2851 }, { 1.49105, -5.814, 3.2851 } }
M.SCALE = 0.78
M.ALTITUDE = 20        -- metres over the target
M.STRAFE_ALTITUDE = 8  -- a strafing run flies in lower and climbs to ALTITUDE
M.SPEED = 45           -- metres per second
M.DIVE_SPEED = 65
M.DURATION = 4         -- seconds from the first frame to the last
M.LEAD = 0.5           -- the target is passed this many seconds (at SPEED) after the first frame
M.MOST = 8             -- aircraft at once

M.aircraft = {} -- { unit, world, fx = { ids }, run, t }
M.queue = {}    -- { run, wait } attacks whose aircraft is still to come

local function clamp(v) return v < 0 and 0 or v > 1 and 1 or v end

-- One flyby: over (x, y, z), flying along the flat way (dx, dy). nil with no flat way.
function M.run(x, y, z, dx, dy, kind)
	local length = math.sqrt(dx * dx + dy * dy)
	if length < 0.001 then return nil end
	dx, dy = dx / length, dy / length
	local low = kind == "strafe"
	local back = M.SPEED * M.LEAD
	return { x = x - dx * back, y = y - dy * back, z = z + (low and M.STRAFE_ALTITUDE or M.ALTITUDE), dx = dx, dy = dy,
		speed = kind == "dive" and M.DIVE_SPEED or M.SPEED, climb = low and M.ALTITUDE - M.STRAFE_ALTITUDE or 0 }
end

-- Where the aircraft is `t` seconds in, and how fast it climbs (metres per second): level over the
-- target, then up and away.
function M.flight(run, t)
	local a = clamp((t - 0.5) / 1.5)
	local b = clamp((t - 1) / 3)
	local up = run.climb * a * a * (3 - 2 * a) + 180 * b * b * b * (2 - b)
	local rate = run.climb * 6 * a * (1 - a) / 1.5 + 60 * b * b * (6 - 4 * b)
	local d = run.speed * t
	return run.x + run.dx * d, run.y + run.dy * d, run.z + up, rate
end

-- Lets the aircraft at `i` go. Its unit is touched only while its world stands; the engine frees both
-- together.
local function drop(i, alive_world)
	local a = table.remove(M.aircraft, i)
	if not alive_world then return end
	pcall(function()
		local W = g("World")
		for _, id in ipairs(a.fx) do pcall(W.destroy_particles, a.world, id) end
		if g("Unit").alive(a.unit) then W.destroy_unit(a.world, a.unit) end
	end)
end

function M.clear(alive_world)
	for i = #M.aircraft, 1, -1 do drop(i, alive_world) end
	for i = #M.queue, 1, -1 do M.queue[i] = nil end
end

local function flames(a)
	local W, U, V3, M4 = g("World"), g("Unit"), g("Vector3"), g("Matrix4x4")
	for _, n in ipairs(M.NOZZLES) do
		local id = W.create_particles(a.world, M.ENGINE_FX, U.world_position(a.unit, 0))
		a.fx[#a.fx + 1] = id
		local m = M4.identity()
		M4.set_translation(m, V3(n[1], n[2], n[3]))
		W.link_particles(a.world, id, a.unit, 0, m, "destroy")
	end
end

local function pose(a)
	local U, V3, Q = g("Unit"), g("Vector3"), g("Quaternion")
	local x, y, z, rate = M.flight(a.run, a.t)
	U.teleport_local_position(a.unit, 0, V3(x, y, z))
	local way = V3.normalize(V3(a.run.dx * a.run.speed, a.run.dy * a.run.speed, rate))
	U.teleport_local_rotation(a.unit, 0, Q.look(way, V3(0, 0, 1)))
	g("World").update_unit(a.world, a.unit)
end

-- Spawning a unit or particles the game hasn't loaded stops the game past any pcall: both are asked
-- for first.
local function spawn(env, world, run)
	local U, W, V3, Q = g("Unit"), g("World"), g("Vector3"), g("Quaternion")
	if #M.aircraft >= M.MOST then return end
	if not g("Boot").package_manager:is_package_online(M.PACKAGE) then return end
	if W.can_spawn_unit(world, M.UNIT) ~= true then return end
	local unit = W.spawn_unit(world, M.UNIT, V3(run.x, run.y, run.z), Q.look(V3(run.dx, run.dy, 0), V3(0, 0, 1)))
	if not unit then return end
	local a = { unit = unit, world = world, fx = {}, run = run, t = 0 }
	M.aircraft[#M.aircraft + 1] = a
	-- Nothing may hit it or be pushed by it.
	for i = U.num_actors(unit) - 1, 0, -1 do U.destroy_actor(unit, i) end
	U.set_local_scale(unit, 0, V3(M.SCALE, M.SCALE, M.SCALE))
	for i = 0, U.num_meshes(unit) - 1 do pcall(U.set_mesh_visibility, unit, i, false, "shadow_caster") end
	local ok, err = pcall(flames, a)
	if not ok then env.log("Eyes of Liberty: eagle: flames: " .. tostring(err)) end
end

-- One frame. `world` is the world third person draws, nil in the top-down view.
function M.frame(env, world, dt)
	if not world or env.config.get("eagle_flybys") == false then return M.clear(world ~= nil) end
	for i = #M.queue, 1, -1 do
		local q = M.queue[i]
		q.wait = q.wait - dt
		if q.wait <= 0 then
			table.remove(M.queue, i)
			if q.world == world then spawn(env, world, q.run) end
		end
	end
	for i = #M.aircraft, 1, -1 do
		local a = M.aircraft[i]
		if a.world ~= world then
			drop(i, false)
		elseif a.t + dt >= M.DURATION or not g("Unit").alive(a.unit) then
			drop(i, true)
		else
			a.t = a.t + dt
			pose(a)
		end
	end
end

local ATTACKS = {
	{ class = "AirstrikeComponent", kind = "bomb" },
	{ class = "NapalmstrikeComponent", kind = "bomb" },
	{ class = "StrafingrunComponent", kind = "strafe" },
}

-- The attack the game just set up.
function M.attack(env, kind, unit, st)
	if not (env.view and env.view.world) or env.config.get("eagle_flybys") == false then return end
	local f = g("Quaternion").forward(g("Unit").local_rotation(unit, 0))
	if kind == "bomb" and g("Unit").is_a(unit, M.DIVE_BOMB) then kind = "dive" end
	local p = st.position
	local run = M.run(p.x, p.y, p.z, f.x, f.y, kind)
	if not run then return end
	local wait = kind == "strafe" and st.strafingrun_info and st.strafingrun_info.duration or 0
	M.queue[#M.queue + 1] = { run = run, wait = wait, world = env.view.world }
end

function M.start(env)
	local warned = false
	local function warn(err)
		if warned then return end
		warned = true
		env.log("Eyes of Liberty: eagle: " .. tostring(err))
	end
	for _, at in ipairs(ATTACKS) do
		obsidian.hook(at.class, "setup_slave", function(original, self, unit, ctx, ...)
			local r = { original(self, unit, ctx, ...) }
			if not env.off and type(ctx) == "table" and type(ctx.state) == "table" then
				local ok, err = pcall(M.attack, env, at.kind, unit, ctx.state)
				if not ok then warn(err) end
			end
			return unpack(r, 1, table.maxn(r))
		end, env.VIEW)
	end
	obsidian.on_frame(function()
		if #M.aircraft == 0 and #M.queue == 0 then return end
		local game = env.api and env.api.game
		-- Out of the mission the world is gone, or about to be.
		if not (game and game.in_mission()) then return M.clear(false) end
		if radar.paused(env.api) then return end
		local dt = math.min(g("ENGINE_DT") or 0.016, 0.1)
		local ok, err = pcall(M.frame, env, env.view and env.view.world, dt)
		if not ok then
			warn(err)
			M.clear(false)
		end
	end, env.VIEW)
	-- Back to top-down: the aircraft go, while their world still stands.
	table.insert(env.on_release, function()
		if #M.aircraft == 0 and #M.queue == 0 then return end
		local ok, inside = pcall(function() return env.api.game.in_mission() end)
		M.clear(ok and inside == true)
	end)
end

return M
