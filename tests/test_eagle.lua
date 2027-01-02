-- Eagle-1 over the air attacks (src/eagle.lua): the flight, and when an aircraft comes and goes.
local engine = dofile("tests/engine.lua")

local function setup(opts)
	opts = opts or {}
	local e = engine.install()
	e.log = { spawned = {}, destroyed = {}, particles = {} }
	Vector3.normalize = function(v) return v end
	Quaternion.look = function(way, up) return { fwd = way, up = up } end
	Matrix4x4 = { identity = function() return {} end, set_translation = function(m, v) m.at = v end }
	Boot = { package_manager = { is_package_online = function() return opts.online ~= false end } }
	Unit.num_actors = function() return 0 end
	Unit.num_meshes = function() return 0 end
	Unit.set_local_scale = function() end
	Unit.is_a = function(unit, path) return e.units[unit].path == path end
	Unit.teleport_local_position = function(unit, _, p) e.units[unit].position = p end
	Unit.teleport_local_rotation = function() end
	World.can_spawn_unit = function() return opts.spawnable ~= false end
	World.spawn_unit = function(world, path, p)
		local unit = "eagle" .. #e.log.spawned + 1
		e.log.spawned[#e.log.spawned + 1] = { unit = unit, world = world, path = path }
		e.units[unit] = { position = p, forward = { x = 0, y = 1, z = 0 } }
		return unit
	end
	World.destroy_unit = function(_, unit) e.units[unit] = nil e.log.destroyed[#e.log.destroyed + 1] = unit end
	World.create_particles = function() e.log.particles[#e.log.particles + 1] = true return #e.log.particles end
	World.link_particles = function() end
	World.destroy_particles = function() end
	ENGINE_DT = 0.1
	e.mission = true
	local env = engine.env({ game = { in_mission = function() return e.mission end } })
	env.view = { world = "world" }
	local eagle = obsidian.module("src/eagle")
	eagle.start(env)
	function e.attack(class, path, info)
		e.units.strike = { path = path, position = { x = 0, y = 0, z = 0 }, forward = { x = 0, y = 1, z = 0 } }
		return engine.hook(class, "setup_slave")(function() return "done" end, {}, "strike",
			{ state = { position = { x = 0, y = 0, z = 0 }, strafingrun_info = info } })
	end
	function e.frames(n) for _ = 1, n do for _, f in ipairs(FRAMES) do f.fn() end end end
	return e, env, eagle
end

local function clean() engine.remove() Matrix4x4, Boot, ENGINE_DT, PAUSED = nil, nil, nil, nil end

local function case(name, fn, opts)
	return { name, function()
		local ok, err = xpcall(function() fn(setup(opts)) end, debug.traceback)
		clean()
		if not ok then error(err, 0) end
	end }
end

return {
	{ "the flight passes level over the target, then climbs away without a jump", function()
		local m = obsidian.module("src/eagle")
		local run = m.run(10, 20, 5, 0, 3, "bomb")
		local x, y, z, rate = m.flight(run, m.LEAD)
		near(x, 10) near(y, 20) near(z, 5 + m.ALTITUDE) near(rate, 0)
		local last
		for t = 0, m.DURATION, 0.01 do
			local _, _, h, r = m.flight(m.run(0, 0, 0, 1, 0, "strafe"), t)
			if last then
				eq(h >= last.h - 1e-9, true, "never down")
				near((h - last.h) / 0.01, (r + last.r) / 2, "the climb is the slope", 0.05)
			end
			last = { h = h, r = r }
		end
		eq(m.run(0, 0, 0, 0, 0, "bomb"), nil, "no way to fly")
	end },

	case("a bomb run gets one aircraft at once with two flames, gone after the flight", function(e, _, eagle)
		eq(e.attack("AirstrikeComponent", "gameobjects/airstrike_01"), "done", "the game's answer")
		e.frames(1)
		eq(#e.log.spawned, 1) eq(e.log.spawned[1].path, eagle.UNIT) eq(#e.log.particles, 2)
		e.frames(38)
		eq(#e.log.destroyed, 0)
		e.frames(3)
		eq(#e.log.destroyed, 1) eq(#eagle.aircraft, 0)
	end),

	case("a strafing run gets the aircraft when the guns stop", function(e)
		e.attack("StrafingrunComponent", "gameobjects/close_air_support_01", { duration = 1 })
		e.frames(8)
		eq(#e.log.spawned, 0)
		e.frames(4)
		eq(#e.log.spawned, 1)
	end),

	case("a dive bomb flies faster", function(e, _, eagle)
		e.attack("AirstrikeComponent", eagle.DIVE_BOMB)
		eq(eagle.queue[1].run.speed, eagle.DIVE_SPEED)
	end),

	case("off, or in the top-down view, nothing flies", function(e, env, eagle)
		OPTIONS.eagle_flybys = false
		e.attack("NapalmstrikeComponent", "gameobjects/napalmstrike_01")
		eq(#eagle.queue, 0)
		OPTIONS.eagle_flybys = true
		env.view = nil
		e.attack("NapalmstrikeComponent", "gameobjects/napalmstrike_01")
		eq(#eagle.queue, 0)
	end),

	case("switched off in flight, or back to top-down, the aircraft goes", function(e, env, eagle)
		e.attack("NapalmstrikeComponent", "gameobjects/napalmstrike_01")
		e.frames(2)
		OPTIONS.eagle_flybys = false
		e.frames(1)
		eq(#e.log.destroyed, 1)
		OPTIONS.eagle_flybys = true
		e.attack("NapalmstrikeComponent", "gameobjects/napalmstrike_01")
		e.frames(2)
		for _, fn in ipairs(env.on_release) do fn() end
		eq(#e.log.destroyed, 2) eq(#eagle.aircraft, 0)
	end),

	case("after the mission the aircraft is forgotten and its unit left alone", function(e, _, eagle)
		e.attack("AirstrikeComponent", "gameobjects/airstrike_01")
		e.frames(2)
		e.mission = false
		e.frames(1)
		eq(#eagle.aircraft, 0) eq(#e.log.destroyed, 0)
	end),

	case("a paused game holds the flight", function(e, _, eagle)
		e.attack("AirstrikeComponent", "gameobjects/airstrike_01")
		e.frames(2)
		local t = eagle.aircraft[1].t
		PAUSED = true
		e.frames(5)
		eq(eagle.aircraft[1].t, t)
	end),

	case("nothing is spawned while the engine doesn't have the model", function(e)
		e.attack("AirstrikeComponent", "gameobjects/airstrike_01")
		e.frames(2)
		eq(#e.log.spawned, 0)
	end, { spawnable = false }),
}
