-- The session parts: weapon range raised only while the game call runs, aggro range seen through
-- shadow settings, and the far sight ray of patrols.

local function vec_engine()
	local mt = {}
	mt.__add = function(a, b) return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, mt) end
	mt.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, mt) end
	Vector3 = setmetatable({
		distance = function(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end,
		normalize = function(a)
			local l = math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
			return setmetatable({ x = a.x / l, y = a.y / l, z = a.z / l }, mt)
		end,
	}, { __call = function(_, x, y, z) return setmetatable({ x = x, y = y, z = z }, mt) end })
	Vector3Aux = { unbox = function(b) return Vector3(b[1], b[2], b[3]) end }
	POSITIONS = {}
	Unit = {
		alive = function(u) return POSITIONS[u] ~= nil end,
		world_position = function(u) return POSITIONS[u] end,
	}
end

local function env_with(options)
	for k, v in pairs(options or {}) do OPTIONS[k] = v end
	return {
		config = { get = function(id) return OPTIONS[id] end },
		part = function(id) return { part = id } end,
	}
end

local function hooks_by_method()
	local by = {}
	for _, h in ipairs(HOOKS) do if h.method then by[h.target .. "." .. h.method] = h end end
	return by
end

local function session()
	package.loaded["src/session"] = nil
	return dofile("src/session.lua")
end

return {
	{ "every hook carries the options of the part it belongs to", function()
		local s = session()
		s.start(env_with({ max_weapon_range = true, far_detection = true }))
		local by = hooks_by_method()
		for _, name in ipairs({ "FirearmComponent.update_slaves", "BeamweaponComponent.update_slaves",
			"LaserSightComponent.update_slaves", "LauncherComponent.do_fire" }) do
			assert(by[name], name .. " hooked")
			eq(by[name].opts.part, "weapon_range", name .. " part")
		end
		eq(by["EnemyComponent.update_target"].opts.part, "enemy_detection", "update_target part")
		eq(by["EnemyUtility.wander"].opts.part, "enemy_detection", "wander part")
	end },

	{ "an option set off registers nothing for that part", function()
		local s = session()
		s.start(env_with({ max_weapon_range = false, far_detection = true }))
		local by = hooks_by_method()
		assert(not by["FirearmComponent.update_slaves"], "no firearm hook")
		assert(by["EnemyComponent.update_target"], "detection still hooked")
	end },

	{ "range is raised during the call and back after it", function()
		local s = session()
		local rifle, saber = { state = { range = 30 } }, { state = { range = 0.75 } }
		local railgun = { state = { range = 120 } }
		local entities = { a = rifle, b = saber, c = railgun }
		local seen = {}
		s.with_entities(entities, function()
			seen.rifle, seen.saber, seen.railgun = rifle.state.range, saber.state.range, railgun.state.range
		end)
		eq(seen.rifle, s.MAX_RANGE, "rifle during")
		eq(seen.saber, 0.75, "melee untouched")
		eq(seen.railgun, 120, "longer range untouched")
		eq(rifle.state.range, 30, "rifle after")
	end },

	{ "the Tanto keeps the game's range, asked of the engine once per unit", function()
		local s = session()
		local tanto, scythe = {}, {}
		local asked = 0
		rawset(_G, "Unit", { is_a = function(u, path)
			asked = asked + 1
			return u == tanto and path == "equipment/wep_lasersmg_01"
		end })
		local entities = { [tanto] = { state = { range = 10 } }, [scythe] = { state = { range = 30 } } }
		local seen = {}
		local function look() seen.tanto, seen.scythe = entities[tanto].state.range, entities[scythe].state.range end
		s.with_entities(entities, look)
		eq(seen.tanto, 10, "the Tanto: 10 m, as in the game")
		eq(seen.scythe, s.MAX_RANGE, "another laser reaches as far as the rest")
		local first = asked
		s.with_entities(entities, look)
		eq(asked, first, "kept per unit")
		rawset(_G, "Unit", nil)
	end },

	{ "range comes back when the game call fails", function()
		local s = session()
		local rifle = { state = { range = 30 } }
		local ok = pcall(s.with_entities, { rifle }, function() error("boom") end)
		eq(ok, false, "error passed on")
		eq(rifle.state.range, 30, "range restored")
	end },

	{ "results of the game call pass through, nils included", function()
		local s = session()
		local a, b, c = s.with_state({ range = 30 }, function() return 1, nil, 3 end)
		eq(a, 1, "first") eq(b, nil, "second") eq(c, 3, "third")
	end },

	{ "shadow settings answer the raised aggro range and nothing else changes", function()
		local s = session()
		local info = { aggro_range = 80, attack_range_shoot_max = 10 }
		local settings = { enemy_info = info, unit_radius = 1 }
		local shadow = s.shadow(settings)
		eq(shadow.enemy_info.aggro_range, s.AGGRO_RANGE, "raised")
		eq(shadow.enemy_info.attack_range_shoot_max, 10, "other fields read through")
		eq(shadow.unit_radius, 1, "top fields read through")
		eq(info.aggro_range, 80, "the game table keeps 80")
		eq(s.shadow(settings), shadow, "one shadow per settings table")
		eq(s.shadow({ enemy_info = { aggro_range = 1 } }).enemy_info.aggro_range, 1, "tiny ranges untouched")
	end },

	{ "update_target sees the shadow only during the call", function()
		local s = session()
		local settings = { enemy_info = { aggro_range = 80 } }
		local context = { settings = settings }
		local during
		s.with_shadow(context, function() during = context.settings.enemy_info.aggro_range end)
		eq(during, s.AGGRO_RANGE, "during")
		eq(context.settings, settings, "after")
	end },

	{ "a patrol casts a long sight ray toward a player past the alarm range", function()
		vec_engine()
		local s = session()
		local casts = {}
		POSITIONS.player = Vector3(40, 0, 0)
		local state = { patroling = true, position = { 0, 0, 0 }, closest_target_unit = "player",
			can_see_closest_target_raycast = { cast = function(_, from, dir, len) casts[#casts + 1] = len end } }
		local settings = { enemy_info = { patrol_range = 12 } }
		eq(s.far_sight("enemy", state, settings, 1), true, "cast")
		eq(casts[1], s.SIGHT_RANGE, "ray length")
		eq(state.waiting_for_see_closest_target_raycast, true, "waits like the game")
		state.waiting_for_see_closest_target_raycast = false
		eq(s.far_sight("enemy", state, settings, 1.1), false, "rate limited")
		eq(s.far_sight("enemy", state, settings, 2), true, "casts again later")
	end },

	{ "no far sight inside the alarm range, beyond sight, or once alerted", function()
		vec_engine()
		local s = session()
		local ray = { cast = function() error("no cast expected") end }
		local settings = { enemy_info = { patrol_range = 12 } }
		POSITIONS.near, POSITIONS.far = Vector3(8, 0, 0), Vector3(200, 0, 0)
		local function state(target, extra)
			local t = { patroling = true, position = { 0, 0, 0 }, closest_target_unit = target, can_see_closest_target_raycast = ray }
			for k, v in pairs(extra or {}) do t[k] = v end
			return t
		end
		eq(s.far_sight("e", state("near"), settings, 5), false, "the game handles the alarm range")
		eq(s.far_sight("e", state("far"), settings, 5), false, "beyond sight")
		eq(s.far_sight("e", state("near", { alerted = true }), settings, 5), false, "alerted")
		eq(s.far_sight("e", state("gone"), settings, 5), false, "dead target")
		eq(s.far_sight("e", state("near", { patroling = false }), settings, 5), false, "not a patrol")
	end },

	{ "free movement lifts the screen leash of this player only, during the mover update", function()
		local s = session()
		local env = env_with({ free_movement = true })
		env.state = { active = true }
		env.view = { avatar = "me", target = "me" }
		s.start(env)
		local hook = hooks_by_method()["MoverComponent.update_masters"]
		eq(hook.opts.part, "free_movement")
		local masters = {
			me = { state = { keep_inside_screen = true, is_inside_screen = false } },
			friend = { state = { keep_inside_screen = true, is_inside_screen = false } },
		}
		local during = {}
		hook.fn(function(_, m) during.me, during.friend = m.me.state.keep_inside_screen, m.friend.state.keep_inside_screen end,
			{}, masters, 0.016)
		eq(during.me, false, "own leash off") eq(during.friend, true, "others keep theirs")
		eq(masters.me.state.keep_inside_screen, true, "given back")
		eq(masters.me.state.is_inside_screen, true, "counted inside the screen")
		env.state.active = false
		hook.fn(function(_, m) during.me = m.me.state.keep_inside_screen end, {}, masters, 0.016)
		eq(during.me, true, "top-down view: the leash stays")
	end },

	{ "a throw flies twice as far while the game launches it, Strong Arm included, and only then", function()
		local s = obsidian.module("src/session")
		local info = { throw_distance_min = 2, throw_distance_max = 12, actor_name = "a" }
		local settings = { throwable_info = info, other = 1 }
		local context = { settings = settings }
		local seen = nil
		local function game(_, _, ctx, message, data)
			local i = ctx.settings.throwable_info
			seen = { min = i.throw_distance_min, max = i.throw_distance_max, actor = i.actor_name, other = ctx.settings.other,
				power = data.power }
			return "launched"
		end
		local env = env_with({ throw_range = true })
		env.state = { active = true }
		s.start(env)
		local hook
		for _, h in ipairs(HOOKS) do if h.target == "ThrowableComponent" then hook = h end end
		eq(hook.opts.part, "throw_range")
		eq(hook.fn(game, {}, "grenade", context, "thrown", { power = 1.5 }), "launched")
		eq(seen.min, 4) eq(seen.max, 24) eq(seen.actor, "a") eq(seen.other, 1)
		eq(seen.power, 1.5, "the Strong Arm multiplier stays in the power")
		eq(context.settings, settings, "given back")
		eq(info.throw_distance_max, 12, "the game's settings untouched")
		seen = nil
		hook.fn(function(_, _, ctx) seen = ctx.settings.throwable_info.throw_distance_max end, {}, "grenade", context, "other", {})
		eq(seen, 12, "only the launch")
		env.state.active = false
		hook.fn(game, {}, "grenade", context, "thrown", { power = 1 })
		eq(seen.max, 12, "top-down view: the game's distance")
	end },

	{ "weapons keep the game's range in the top-down view", function()
		local s = session()
		local env = env_with({ max_weapon_range = true })
		env.state = { active = false }
		s.start(env)
		local by = hooks_by_method()
		local rifle = { state = { range = 30 } }
		for _, name in ipairs({ "FirearmComponent.update_slaves", "BeamweaponComponent.update_slaves", "LaserSightComponent.update_slaves" }) do
			local during
			by[name].fn(function() during = rifle.state.range end, {}, { rifle })
			eq(during, 30, name .. " in the top-down view")
			env.state.active = true
			by[name].fn(function() during = rifle.state.range end, {}, { rifle })
			eq(during, s.MAX_RANGE, name .. " in third person")
			env.state.active = false
		end
		local during
		by["LauncherComponent.do_fire"].fn(function() during = rifle.state.range end, {}, "launcher", rifle.state)
		eq(during, 30, "launcher in the top-down view")
	end },

	{ "a patrol near a Helldiver counts as on screen for the despawn check only", function()
		vec_engine()
		local session = obsidian.module("src/session")
		OPTIONS = { keep_patrols = true, throw_range = false, max_weapon_range = false, far_detection = false, free_movement = false }
		local env = { config = { get = function(id) return OPTIONS[id] end }, part = function(id) return { part = id } end, state = {} }
		POSITIONS = { me = { x = 0, y = 0, z = 0 } }
		EntityAux = { state = function() return { is_dead = false } end }
		session.start(env)
		local update, inside
		for _, h in ipairs(HOOKS) do
			if h.target == "PatrolManager" and h.method == "update_host" then update = h end
			if h.target == "CameraManager" and h.method == "is_position_inside_frustum" then inside = h end
		end
		assert(update and inside, "both hooks")
		eq(update.opts.part, "keep_patrols", "the part")
		local function off_screen() return false, 1, 2, 3 end
		local manager = { entity_manager = { get_slave_entities = function() return { me = {} } end } }
		local answers = {}
		update.fn(function()
			answers.near = inside.fn(off_screen, {}, { x = 60, y = 0 }, -0.1, -0.1, -0.1, -0.1)
			answers.far = inside.fn(off_screen, {}, { x = 160, y = 0 }, -0.1, -0.1, -0.1, -0.1)
			answers.spawn = inside.fn(off_screen, {}, { x = 10, y = 0 }, -0.5, -0.5, -0.5, -0.5)
		end, manager, 0.016)
		eq(answers.near, true, "60 m away stays")
		eq(answers.far, false, "160 m away goes as in the game")
		eq(answers.spawn, false, "spawning still waits for the top-down screen")
		eq(inside.fn(off_screen, {}, { x = 0, y = 0 }, -0.1, -0.1, -0.1, -0.1), false, "outside the patrol update: the game's answer")
		EntityAux = nil
	end },

	{ "a patrol arrives as other enemies do while somebody here plays in third person", function()
		vec_engine()
		local session = obsidian.module("src/session")
		OPTIONS = { keep_patrols = true, throw_range = false, max_weapon_range = false, far_detection = false, free_movement = false }
		local env = { config = { get = function(id) return OPTIONS[id] end }, part = function(id) return { part = id } end, state = {}, others = { { state = {} } } }
		session.start(env)
		local queue
		for _, h in ipairs(HOOKS) do if h.method == "queue_group_spawn" then queue = h end end
		local function event(name)
			local setup, seen = { spawn_event = name }, nil
			eq(queue.fn(function() seen = setup.spawn_event return "id" end, {}, 1, 2, 3, 4, setup), "id")
			eq(seen, name, "the game picks the place by its own event")
			return setup.spawn_event
		end
		eq(event("patrol"), "patrol", "the top-down view")
		env.others[1].state.active = true
		eq(event("patrol"), "default", "another player here in third person")
		eq(event("breach"), "breach", "the others are left alone")
	end },

	{ "bullets lose damage past their weapon's range, to a fifth over 15 m, armor taken into account", function()
		local session = obsidian.module("src/session")
		eq(session.falloff(10, 40), 1, "inside the range")
		eq(session.falloff(40, 40), 1, "at the range")
		near(session.falloff(47.5, 40), 0.6, "halfway through the span")
		eq(session.falloff(55, 40), 0.2, "the end of the span")
		eq(session.falloff(300, 40), 0.2, "and beyond")
		eq(session.falloff(50, 2), 1, "melee reach stays")
		-- power 100 against armor 40 deals 60; a fifth of it is 12, so power 52.
		eq(session.lowered_power(100, 60, 0.2), 52)
		eq(session.lowered_power(100, 0, 0.25), 100, "a hit that does nothing stays")
	end },

	{ "the shot callback lowers its damage commands only while the part runs for that weapon", function()
		vec_engine()
		local session = obsidian.module("src/session")
		OPTIONS = { keep_patrols = false, throw_range = false, max_weapon_range = true, far_detection = false, free_movement = false }
		local env = { config = { get = function(id) return OPTIONS[id] end }, part = function(id) return { part = id } end, state = { active = true }, VIEW = { part = "view" } }
		local queued = {}
		EntityAux = { queue_command_interface = function(unit, interface, command, data) queued[#queued + 1] = data.power end }
		Vector3Aux = { unbox = function(t) return t end }
		HealthComponent = { calculate_damage = function(unit, power) return math.max(power - 40, 0) end }
		session.start(env)
		local make, update
		for _, h in ipairs(HOOKS) do
			if h.target == "WeaponUtility" and h.method == "shoot_ray_callback" then make = h end
			if h.target == "FirearmComponent" and h.method == "update_slaves" then update = h end
		end
		assert(make and update, "both hooks")
		eq(make.opts.part, "view", "every weapon set up in any lobby gets the wrapper")
		local st = { range = 40, weapon_info = { range = 40 }, last_ray_from = { x = 0, y = 0, z = 0 } }
		local context = { state = st }
		local callback = make.fn(function(unit, ctx)
			return function(distance)
				-- As the game sends it: the hit's place inside surface_effect_info.
				EntityAux.queue_command_interface("enemy", "damageable", "do_damage", { power = 100, surface_effect_info = { position = { x = distance, y = 0, z = 0 } } })
			end
		end, "rifle", context)
		callback(100)
		eq(queued[1], 100, "the part hasn't run for this weapon: as in the game")
		update.fn(function() end, {}, { rifle = context })
		callback(20)
		callback(100)
		eq(queued[2], 100, "inside the range")
		eq(queued[3], 52, "past the span: a fifth of the 60 that got through the armor")
		eq(type(EntityAux.queue_command_interface), "function", "the command function is put back")
		local laser = { effect_hit = "fx/laser_hit" }
		for k, v in pairs(st.weapon_info) do laser[k] = laser[k] or v end
		st.weapon_info = laser
		callback(100)
		eq(queued[4], 100, "laser bolts keep their damage")
		-- A weapon whose settings name no range (the exosuit's guns): the game gives it 20 m.
		local st2 = { range = 20, weapon_info = {}, last_ray_from = { x = 0, y = 0, z = 0 } }
		local context2 = { state = st2 }
		local callback2 = make.fn(function(unit, ctx)
			return function(distance)
				EntityAux.queue_command_interface("enemy", "damageable", "do_damage", { power = 100, position = { x = distance, y = 0, z = 0 } })
			end
		end, "mech_gun", context2)
		update.fn(function() end, {}, { mech_gun = context2 })
		callback2(60)
		eq(queued[5], 52, "past 35 m: a fifth of the 60 that got through")
		EntityAux, Vector3Aux, HealthComponent = nil, nil, nil
	end },
}
