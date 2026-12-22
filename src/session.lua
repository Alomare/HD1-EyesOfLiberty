-- The session parts: ballistics revamp (max weapon range with damage falloff), far enemy detection, free movement, throw range and patrols
-- that stay in view.
--
-- Both change the shared game, so each hook is registered with the options of the part. In a lobby
-- that isn't cleared the loader calls only the original, which is why every change here is made
-- around one call of the game and undone right after it: the game keeps no changed value, and the
-- part goes off at once when a player without the mod joins. Nothing needs undoing on the way out.
--
-- Max weapon range (part weapon_range)
--   Weapon components copy weapon_info.range into the state of each weapon when it is set up.
--   Firearms cast a fixed 100 m ray and use range to dip each shot so it meets the ground at that
--   distance (WeaponUtility.get_random_spread subtracts muzzle height / range from the direction).
--   Beams cast a ray as long as range, launchers dip like firearms, laser sights draw to range.
--   While each of those runs, state.range is raised to MAX_RANGE and put back after. Ranges under
--   MIN_RANGE (melee reach) stay as they are. Flame and arc weapons have their own reach settings
--   and stay as in the game. Only while third person steers the view on this machine: the top-down
--   view keeps the game's ranges.
--
-- Far enemy detection (part enemy_detection)
--   EnemyComponent.update_target keeps players inside enemy_info.aggro_range (80 m for most
--   enemies) in the aggro table, and an enemy that isn't patrolling chases the strongest target
--   there. While update_target runs, the enemy sees settings with aggro_range raised to AGGRO_RANGE.
--   Patrols only look for players inside enemy_info.patrol_range (12 m for most), and the same
--   check raises the alarm that calls reinforcements. EnemyUtility.wander already walks a patrol
--   toward a player it can see, so before wander runs, a patrol with a player between patrol_range
--   and SIGHT_RANGE casts the same sight ray the game casts, only longer. The patrol then comes
--   closer, and the alarm still needs the player inside patrol_range, as in the game.
local frustum = obsidian.module("src/frustum")

local M = {}

-- Every hook of the session parts passes straight to the game while env.off (the old id of this mod
-- is loaded too, and both would change the same call: a throw four times as far).
local env_ref = nil
local function hook(target, method, fn, opts)
	obsidian.hook(target, method, function(original, ...)
		if env_ref and env_ref.off then return original(...) end
		return fn(original, ...)
	end, opts)
end

-- Whether third person steers the view on this machine. The weapon range and the throw range are
-- part of the shoulder view: in the top-down view, shots and throws are the game's.
local function third()
	local state = env_ref and env_ref.state
	return type(state) == "table" and state.active == true
end
M.third = third

-- The same as hook, for a change that applies only while third person steers the view.
local function view_hook(target, method, fn, opts)
	hook(target, method, function(original, ...)
		if not third() then return original(...) end
		return fn(original, ...)
	end, opts)
end

M.MAX_RANGE = 100
M.MIN_RANGE = 5
-- Weapons that keep the game's range: the LAS-12 Tanto, a laser with a fixed focus made for close range
-- (10 m; the user, 2026-12-03).
M.GAME_RANGE = { "equipment/wep_lasersmg_01" }
M.AGGRO_RANGE = 150
M.SIGHT_RANGE = 80
M.SIGHT_INTERVAL = 0.25

-- Weapon range -------------------------------------------------------------------------------------

local function raised(range)
	return type(range) == "number" and range >= M.MIN_RANGE and range < M.MAX_RANGE
end

-- Whether a weapon unit keeps the game's range (M.GAME_RANGE), asked of the engine once per unit.
local keeps = setmetatable({}, { __mode = "k" })
function M.keeps_range(unit)
	local known = keeps[unit]
	if known ~= nil then return known end
	local U, yes = rawget(_G, "Unit"), false
	if type(U) == "table" and U.is_a and unit ~= nil then
		for _, path in ipairs(M.GAME_RANGE) do
			local ok, is = pcall(U.is_a, unit, path)
			if ok and is then yes = true break end
		end
	end
	if type(unit) == "userdata" or type(unit) == "table" then keeps[unit] = yes end
	return yes
end

-- Runs fn(...) with state.range raised in every context of `entities` (unit -> { state = ... }),
-- then puts each range back, also when fn fails.
function M.with_entities(entities, fn, ...)
	local kept
	if type(entities) == "table" then
		for unit, context in pairs(entities) do
			local state = type(context) == "table" and context.state
			if type(state) == "table" and raised(state.range) and not M.keeps_range(unit) then
				kept = kept or {}
				kept[state] = state.range
				state.range = M.MAX_RANGE
			end
		end
	end
	if not kept then return fn(...) end
	local results = { pcall(fn, ...) }
	for state, range in pairs(kept) do state.range = range end
	if not results[1] then error(results[2], 0) end
	return unpack(results, 2, table.maxn(results))
end

-- Puts t[key] back after a pcall and answers what it answered, with no table made for it.
local function restore(t, key, value, ok, ...)
	t[key] = value
	if not ok then error((...), 0) end
	return ...
end

-- The same for one state table.
function M.with_state(state, fn, ...)
	if type(state) ~= "table" or not raised(state.range) then return fn(...) end
	local range = state.range
	state.range = M.MAX_RANGE
	return restore(state, "range", range, pcall(fn, ...))
end

-- Damage falloff (part weapon_range, with the range) --------------------------------------------------
--
-- With every bullet reaching MAX_RANGE, a bullet weapon hits as hard far past its own range as next to
-- it. So past the weapon's own range (the state's range as the game set it up: weapon_info.range, or 20
-- m for a weapon whose settings have none, such as the exosuit's guns; read before this part raises it)
-- a hit loses damage, down to FALLOFF_LEAST at FALLOFF_SPAN metres past it, and stays
-- there. One rule for every bullet weapon, custom ones included, as each carries its own range.
--
-- A firearm's shots deal damage in the callback of its raycast (WeaponUtility.shoot_ray_callback), made
-- once when the weapon is set up and run when the physics answers, outside any call this mod could
-- wrap. Every such callback is wrapped as it is made (the hook is in the view part, so weapons set up in
-- any lobby get it), and the wrapper does nothing unless this part ran FirearmComponent.update_slaves
-- for that weapon within LIVE_FOR seconds: in a lobby that isn't cleared the part's hooks stop, and
-- with them the falloff, at once. Beam (laser) weapons have no such callback and stay as they are.
--
-- The game takes a hit's damage as power less armor (HealthComponent.calculate_damage, run again by the
-- machine that owns the target from the command's power). Lowering power by a share would cut more than
-- that share from an armored target, or all of it. So while the wrapped callback runs, the "do_damage"
-- command it queues gets the power that leaves exactly the share of the damage: power - (1 - share) *
-- damage, with damage worked out as the target's machine will.
M.FALLOFF_SPAN = 15
M.FALLOFF_LEAST = 0.2
M.LIVE_FOR = 1

-- The share of damage left `distance` metres from the muzzle, for a weapon of `range` metres.
function M.falloff(distance, range)
	if type(distance) ~= "number" or type(range) ~= "number" or range < M.MIN_RANGE then return 1 end
	local past = distance - range
	if past <= 0 then return 1 end
	if past >= M.FALLOFF_SPAN then return M.FALLOFF_LEAST end
	return 1 - (1 - M.FALLOFF_LEAST) * past / M.FALLOFF_SPAN
end

-- The power for a hit that keeps `share` of the damage `damage` that `power` deals.
function M.lowered_power(power, damage, share)
	if type(power) ~= "number" or type(damage) ~= "number" or damage <= 0 or share >= 1 then return power end
	return power - (1 - share) * damage
end

local live = setmetatable({}, { __mode = "k" }) -- weapon state -> { at = clock, range = the game's range }
local clock = os and os.clock or function() return 0 end

-- Whether laser bolts: a weapon whose hit or tracer effect names a laser keeps its damage.
local LASER_KEYS = { "effect_hit", "tracer", "tracer_effect", "muzzle_effect" }
local lasers = setmetatable({}, { __mode = "k" }) -- weapon info -> the answer, asked at every hit
local function is_laser(info)
	local known = lasers[info]
	if known ~= nil then return known end
	known = false
	for _, k in ipairs(LASER_KEYS) do
		local v = info[k]
		if type(v) == "string" and v:lower():find("laser", 1, true) then known = true break end
	end
	lasers[info] = known
	return known
end

-- Runs a firearm's shot callback with its damage commands lowered by distance.
function M.with_falloff(context, fn, ...)
	local st = type(context) == "table" and context.state
	local seen = type(st) == "table" and live[st]
	local info = type(st) == "table" and st.weapon_info
	if not (seen and clock() - seen.at <= M.LIVE_FOR and raised(seen.range)
		and not (type(info) == "table" and is_laser(info))) then
		return fn(...)
	end
	local EA, V3A, HC = rawget(_G, "EntityAux"), rawget(_G, "Vector3Aux"), rawget(_G, "HealthComponent")
	local from = st.last_ray_from
	if not (EA and V3A and HC and from) then return fn(...) end
	local queue = EA.queue_command_interface
	local range = seen.range
	if not M.falloff_logged and env_ref and env_ref.log then
		M.falloff_logged = true
		pcall(env_ref.log, "Eyes of Liberty: damage falloff on, from " .. tostring(range) .. " m")
	end
	EA.queue_command_interface = function(unit, interface, command, data, ...)
		-- Where the hit landed: the shot callback boxes it into surface_effect_info.position (the
		-- command itself carries no position).
		local where = type(data) == "table" and (data.position or (type(data.surface_effect_info) == "table" and data.surface_effect_info.position))
		if command == "do_damage" and interface == "damageable" and type(data.power) == "number" and where then
			pcall(function()
				local a, b = V3A.unbox(from), V3A.unbox(where)
				local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
				local share = M.falloff(math.sqrt(dx * dx + dy * dy + dz * dz), range)
				if share < 1 then
					local damage = HC.calculate_damage(unit, data.power, nil, data.armorpiercing, data.angle_incidence, data.angle_hit, nil, data.ignore_armor)
					data.power = M.lowered_power(data.power, damage, share)
				end
			end)
		end
		return queue(unit, interface, command, data, ...)
	end
	local results = { pcall(fn, ...) }
	EA.queue_command_interface = queue
	if not results[1] then error(results[2], 0) end
	return unpack(results, 2, table.maxn(results))
end

-- Notes the firearms whose range the part raises this frame, for the falloff.
function M.note_live(entities)
	if type(entities) ~= "table" then return end
	local now = clock()
	for _, context in pairs(entities) do
		local st = type(context) == "table" and context.state
		if type(st) == "table" and raised(st.range) then
			local rec = live[st]
			if rec then rec.at, rec.range = now, st.range else live[st] = { at = now, range = st.range } end
		end
	end
end

local function start_falloff(env)
	hook("WeaponUtility", "shoot_ray_callback", function(original, unit, context, ...)
		local callback = original(unit, context, ...)
		if type(callback) ~= "function" then return callback end
		return function(...)
			return M.with_falloff(context, callback, ...)
		end
	end, env.VIEW)
end

local function start_weapon_range(env)
	local opts = env.part("weapon_range")
	local function over_entities(original, self, entities, ...)
		return M.with_entities(entities, original, self, entities, ...)
	end
	view_hook("FirearmComponent", "update_slaves", function(original, self, entities, ...)
		M.note_live(entities)
		return M.with_entities(entities, original, self, entities, ...)
	end, opts)
	view_hook("BeamweaponComponent", "update_slaves", over_entities, opts)
	view_hook("LaserSightComponent", "update_slaves", over_entities, opts)
	view_hook("LauncherComponent", "do_fire", function(original, self, unit, state, ...)
		return M.with_state(state, original, self, unit, state, ...)
	end, opts)
end

-- Enemy detection ----------------------------------------------------------------------------------

local shadows = setmetatable({}, { __mode = "k" })

-- Settings that answer a raised aggro_range and read everything else from `settings`.
function M.shadow(settings)
	if type(settings) ~= "table" then return settings end
	local info = settings.enemy_info
	if type(info) ~= "table" or type(info.aggro_range) ~= "number" or info.aggro_range < M.MIN_RANGE
		or info.aggro_range >= M.AGGRO_RANGE then
		return settings
	end
	local s = shadows[settings]
	if not s then
		local shadow_info = setmetatable({ aggro_range = M.AGGRO_RANGE }, { __index = info })
		s = setmetatable({ enemy_info = shadow_info }, { __index = settings })
		shadows[settings] = s
	end
	return s
end

function M.with_shadow(context, fn, ...)
	if type(context) ~= "table" then return fn(...) end
	local settings = context.settings
	local s = M.shadow(settings)
	if s == settings then return fn(...) end
	context.settings = s
	return restore(context, "settings", settings, pcall(fn, ...))
end

local last_cast = setmetatable({}, { __mode = "k" })

-- Casts the sight ray of a patrol out to SIGHT_RANGE when the closest player stands between
-- patrol_range and SIGHT_RANGE. `now` is a clock in seconds. Answers true when a ray went out.
function M.far_sight(unit, state, settings, now)
	if type(state) ~= "table" or not state.patroling or state.alerted then return false end
	if state.waiting_for_see_closest_target_raycast then return false end
	local ray = state.can_see_closest_target_raycast
	local target = state.closest_target_unit
	if not ray or not target or not Unit.alive(target) then return false end
	local info = type(settings) == "table" and settings.enemy_info
	local near = info and info.patrol_range
	if type(near) ~= "number" then return false end
	if last_cast[state] and now - last_cast[state] < M.SIGHT_INTERVAL then return false end

	local from = Vector3Aux.unbox(state.position)
	local to = Unit.world_position(target, 0)
	local distance = Vector3.distance(from, to)
	if distance < near or distance >= M.SIGHT_RANGE then return false end

	local eye = Vector3(0, 0, 1)
	from = from + eye
	ray:cast(from, Vector3.normalize((to + eye) - from), M.SIGHT_RANGE)
	state.waiting_for_see_closest_target_raycast = true
	last_cast[state] = now
	return true
end

local function start_enemy_detection(env)
	local opts = env.part("enemy_detection")
	-- wander runs once per patrol per frame, so the dt it gets can't make a clock; os.clock can.
	local clock = os and os.clock or function() return 0 end
	hook("EnemyComponent", "update_target", function(original, self, unit, context, ...)
		return M.with_shadow(context, original, self, unit, context, ...)
	end, opts)
	hook("EnemyUtility", "wander", function(original, unit, dt, component, state, settings, ...)
		pcall(M.far_sight, unit, state, settings, clock())
		return original(unit, dt, component, state, settings, ...)
	end, opts)
end

-- Free movement (part free_movement) ---------------------------------------------------------------

-- The game keeps every Helldiver and vehicle with keep_inside_screen on the shared top-down screen
-- (MoverComponent.update_masters slows movement toward the edge of CameraManager's frustum). While
-- third person steers the view, the movers of this player's avatar and vehicle run that update with
-- keep_inside_screen off, and come out counted as inside the screen, so the downed timer for a
-- Helldiver off screen never starts on them. The flag goes back right after the call.
function M.unleashed(masters, units, fn, ...)
	local kept
	if type(masters) == "table" then
		for unit in pairs(units) do
			local context = masters[unit]
			local state = type(context) == "table" and context.state
			if type(state) == "table" and state.keep_inside_screen then
				kept = kept or {}
				kept[#kept + 1] = state
				state.keep_inside_screen = false
			end
		end
	end
	if not kept then return fn(...) end
	local results = { pcall(fn, ...) }
	for _, state in ipairs(kept) do
		state.keep_inside_screen = true
		state.is_inside_screen = true
	end
	if not results[1] then error(results[2], 0) end
	return unpack(results, 2, table.maxn(results))
end

-- Adds the avatar and the vehicle of a view to the movers let off the screen.
function M.unleash_view(units, view)
	if not (view and view.avatar) then return units end
	units = units or {}
	units[view.avatar] = true
	if view.target then units[view.target] = true end
	return units
end

-- A squad split up: one top-down screen each. The game's rules ask the shared top-down screen
-- (CameraManager:is_position_inside_frustum): a patrol spawns when its place comes onto it (patrol_manager
-- 304), an alarm is raised only on it (EnemyUtility.check_alert), and ranged enemies such as the
-- Illusionist and the Cyborg Initiate aim only from it. That camera frames the middle of all the
-- Helldivers, so with free movement a Helldiver far from the others had no screen around them on the
-- machine that runs the enemies: nothing spawned there and those enemies never fired. While a living
-- Helldiver is off the shared screen, a place also counts as on screen when it is on the screen a top-down
-- camera of the same zoom would show centred on any living Helldiver. The HUD's markers (src/frustum.lua
-- drawing) and the squad leash (MoverComponent.update_masters) keep the shared screen alone. Together on
-- one screen, nothing changes.

-- A top-down camera like `cam` (src/frustum.lua camera_from), moved so that `p` is in the middle of it.
function M.screen_at(cam, p)
	local f = cam.forward
	if math.abs(f.z) < 1e-6 then return nil end
	local t = (p.z - cam.position.z) / f.z
	local mid = { x = cam.position.x + f.x * t, y = cam.position.y + f.y * t, z = cam.position.z + f.z * t }
	return { position = { x = cam.position.x + p.x - mid.x, y = cam.position.y + p.y - mid.y, z = cam.position.z + p.z - mid.z },
		forward = cam.forward, right = cam.right, up = cam.up, fov = cam.fov }
end

-- Whether `pos` is on the screen of `cam` (w by h pixels) within the game's margins (shares of the
-- screen: left, right, top, bottom; positive inside the edge, negative past it), as
-- CameraManager.is_position_inside_frustum measures them.
function M.on_screen(cam, pos, w, h, left, right, top, bottom)
	local x, depth, y = frustum.project(cam, pos, w, h)
	if depth <= 0 then return false end
	return x >= (left or 0) * w and x <= w - (right or 0) * w and y >= (bottom or 0) * h and y <= h - (top or 0) * h
end

-- The places of the living Helldivers, { x, y, z } each.
function M.helldivers(api)
	local out = {}
	local slaves = api and api.game and api.game.slaves and api.game.slaves("character")
	if type(slaves) ~= "table" then return out end
	local EA, U = rawget(_G, "EntityAux"), rawget(_G, "Unit")
	for unit in pairs(slaves) do
		local ok, health = pcall(EA.state, unit, "health")
		if U.alive(unit) and not (ok and type(health) == "table" and health.is_dead) then
			local p = U.world_position(unit, 0)
			out[#out + 1] = { x = p.x, y = p.y, z = p.z }
		end
	end
	return out
end

-- The screens of a split squad this frame: { cam, w, h, screens = { cam, ... } }, or false while every
-- living Helldiver is on the shared screen. inside(pos) is the game's own test with no margins.
function M.split_screens(cm, players, inside)
	local res = type(cm) == "table" and cm.screen_resolution
	if not (res and res.width and res.height and cm.position and cm.rotation) or #players < 2 then return false end
	local apart = false
	for _, p in ipairs(players) do
		if not inside(p) then apart = true break end
	end
	if not apart then return false end
	local cam = frustum.top_down(cm)
	local screens = {}
	for _, p in ipairs(players) do screens[#screens + 1] = M.screen_at(cam, p) end
	return { w = res.width, h = res.height, screens = screens }
end

local function start_free_movement(env)
	local opts = env.part("free_movement")
	local moving = false
	hook("MoverComponent", "update_masters", function(original, self, masters, ...)
		moving = true
		-- The other players of this computer too, each with a view in split screen (src/split.lua).
		local units = nil
		if env.state and env.state.active then units = M.unleash_view(units, env.view) end
		for _, other in ipairs(env.others or {}) do
			if other.state.active then units = M.unleash_view(units, other.view) end
		end
		local results
		if not units then
			results = { pcall(original, self, masters, ...) }
		else
			results = { pcall(M.unleashed, masters, units, original, self, masters, ...) }
		end
		moving = false
		if not results[1] then error(results[2], 0) end
		return unpack(results, 2, table.maxn(results))
	end, opts)

	local split, split_frame, measuring = false, nil, false
	local function screens(cm)
		local frame = env.frame and env.frame() or 0
		if split_frame == frame then return split end
		split_frame = frame
		measuring = true
		local ok, got = pcall(function()
			return M.split_screens(cm, M.helldivers(env.api), function(p)
				return (cm:is_position_inside_frustum(rawget(_G, "Vector3")(p.x, p.y, p.z)))
			end)
		end)
		measuring = false
		split = ok and got or false
		return split
	end
	hook("CameraManager", "is_position_inside_frustum", function(original, self, position, left, right, top, bottom, ...)
		local a, b, c, d = original(self, position, left, right, top, bottom, ...)
		if a or measuring or moving or frustum.drawing() or not position then return a, b, c, d end
		local s = screens(self)
		if not s then return a, b, c, d end
		local p = { x = position.x, y = position.y, z = position.z }
		for _, cam in ipairs(s.screens) do
			if M.on_screen(cam, p, s.w, s.h, left, right, top, bottom) then return true, b, c, d end
		end
		return a, b, c, d
	end, opts)
end

-- Throw range (part throw_range) -------------------------------------------------------------------

-- ThrowableComponent.command_master "thrown" launches a grenade or a stratagem ball toward a spot
-- throw_distance_min + power * (throw_distance_max - throw_distance_min) metres away (speed
-- sqrt(distance * 18) at 45 degrees, under the game's gravity of 18). power is the charge times the
-- thrower's throw_range_multiplier, 1.5 with the Strong Arm perk. While "thrown" runs, the throwable
-- sees both distances times THROW_SCALE, so every throw lands that many times as far, Strong Arm
-- included. The thrower's machine launches the throw, so this applies only while third person steers
-- the view there.
M.THROW_SCALE = 2

local throw_shadows = setmetatable({}, { __mode = "k" })

-- Settings that answer the throw distances scaled and read everything else from `settings`.
function M.throw_shadow(settings)
	if type(settings) ~= "table" then return settings end
	local info = settings.throwable_info
	if type(info) ~= "table" or type(info.throw_distance_min) ~= "number" or type(info.throw_distance_max) ~= "number" then
		return settings
	end
	local s = throw_shadows[settings]
	if not s then
		local shadow_info = setmetatable({ throw_distance_min = info.throw_distance_min * M.THROW_SCALE,
			throw_distance_max = info.throw_distance_max * M.THROW_SCALE }, { __index = info })
		s = setmetatable({ throwable_info = shadow_info }, { __index = settings })
		throw_shadows[settings] = s
	end
	return s
end

function M.with_throw(context, fn, ...)
	if type(context) ~= "table" then return fn(...) end
	local settings = context.settings
	local s = M.throw_shadow(settings)
	if s == settings then return fn(...) end
	context.settings = s
	return restore(context, "settings", settings, pcall(fn, ...))
end

local function start_throw_range(env)
	view_hook("ThrowableComponent", "command_master", function(original, self, unit, context, message, ...)
		if message ~= "thrown" then return original(self, unit, context, message, ...) end
		return M.with_throw(context, original, self, unit, context, message, ...)
	end, env.part("throw_range"))
end

-- Patrols stay in view (part keep_patrols) ----------------------------------------------------------

-- PatrolManager.update_host despawns a patrol after 5 seconds with none of the patrol units inside the
-- top-down screen (is_position_inside_frustum with margins of -0.1, patrol_manager.lua 324), and spawns
-- it again, climbing out of the ground or dropping in, once the patrol place comes back inside the screen
-- (margins -0.5, line 304). The third-person view sees much farther than that screen, so a patrol in
-- plain view vanished and played the arrival again on coming close. While update_host runs, a unit
-- within KEEP_RANGE of a living Helldiver counts as on screen for that despawn check only; spawning
-- still waits for the top-down screen, so no more patrols come than in the game. A patrol unit that
-- has a Helldiver as its target (the enemy state's target_unit) counts as on screen out to CHASE_RANGE.
--
-- Encounters (an alarm's reinforcements, objective waves) have a removal of their own:
-- EncounterManager.remove_enemies_far_away, every 5 seconds, removes each of its enemies farther than
-- 40 m (remove_enemies_far_away_radius) from every living Helldiver, so a wave chasing the squad from
-- 50 m vanished in plain view. That call is given ENCOUNTER_RANGE instead. The radius field itself
-- stays, since the game also reads it to decide where a new wave may spawn. Kept enemies still take
-- their places in the game's limits (the encounter's max_num_enemies, MAX_NUM_ALLOWED_ENEMIES), so no
-- more come at once than in the game.
--
-- A patrol is the one kind of enemy that comes without an arrival: the game spawns it off the top-down
-- screen, standing there (the spawn event "patrol", which plays "idle"), and in third person it popped
-- into view. While a Helldiver here plays in third person it comes as every other enemy does, with the
-- arrival of its faction (the event "default"): digging out, climbing out, dropping in. The event is
-- changed after the group is queued, as queue_group_spawn picks a place off the screen by it. Enemies
-- think and move after the same spawn_duration with both events.
M.KEEP_RANGE = 100
M.CHASE_RANGE = 200
M.ENCOUNTER_RANGE = 100
M.KEEP_MARGIN = -0.1

-- The radius the encounter's removal gets.
function M.encounter_radius(radius)
	if type(radius) ~= "number" then return radius end
	return math.max(radius, M.ENCOUNTER_RANGE)
end

-- Whether (x, y) lies within `range` of one of the places in `players`.
function M.within(players, x, y, range)
	local r2 = range * range
	for i = 1, #players do
		local p = players[i]
		local dx, dy = x - p.x, y - p.y
		if dx * dx + dy * dy <= r2 then return true end
	end
	return false
end

-- The places of the patrol units chasing a Helldiver within CHASE_RANGE of one: { x, y, z } each, as
-- Unit.world_position answers them this frame (the despawn check asks with the same values).
function M.chasing(manager, players)
	local out = {}
	local EA, U = rawget(_G, "EntityAux"), rawget(_G, "Unit")
	for _, patrol in ipairs(type(manager) == "table" and manager.patrols or {}) do
		for _, member in ipairs(type(patrol) == "table" and patrol.units or {}) do
			local unit = type(member) == "table" and member.unit
			if unit and U.alive(unit) then
				local ok, st = pcall(EA.state_master, unit, "enemy")
				if not (ok and type(st) == "table") then ok, st = pcall(EA.state, unit, "enemy") end
				if ok and type(st) == "table" and st.target_unit ~= nil then
					local p = U.world_position(unit, 0)
					if M.within(players, p.x, p.y, M.CHASE_RANGE) then out[#out + 1] = { x = p.x, y = p.y, z = p.z } end
				end
			end
		end
	end
	return out
end

-- Whether a position is one of `places` (within a centimetre).
function M.one_of(places, p)
	for i = 1, #places do
		local q = places[i]
		if math.abs(q.x - p.x) < 0.01 and math.abs(q.y - p.y) < 0.01 and math.abs(q.z - p.z) < 0.01 then return true end
	end
	return false
end

-- Whether (x, y) lies within KEEP_RANGE of one of the places in `players` ({ x, y } each).
function M.near_players(players, x, y)
	return M.within(players, x, y, M.KEEP_RANGE)
end

-- The places of the living Helldivers, from the patrol manager's own entity list.
function M.player_places(manager)
	local out = {}
	local em = type(manager) == "table" and manager.entity_manager
	if not em then return out end
	local EA, U = rawget(_G, "EntityAux"), rawget(_G, "Unit")
	for unit in pairs(em:get_slave_entities("character")) do
		local ok, health = pcall(EA.state, unit, "health")
		if U.alive(unit) and not (ok and type(health) == "table" and health.is_dead) then
			local p = U.world_position(unit, 0)
			out[#out + 1] = { x = p.x, y = p.y }
		end
	end
	return out
end

-- Whether a Helldiver of this computer plays in third person.
function M.third_person(env)
	if env.state and env.state.active then return true end
	for _, e in ipairs(env.others or {}) do if e.state.active then return true end end
	return false
end

local function start_keep_patrols(env)
	local opts = env.part("keep_patrols")
	hook("SpawnManager", "queue_group_spawn", function(original, self, position, group, owner, param, setup, ...)
		local results = { original(self, position, group, owner, param, setup, ...) }
		if type(setup) == "table" and setup.spawn_event == "patrol" and M.third_person(env) then setup.spawn_event = "default" end
		return unpack(results, 1, table.maxn(results))
	end, opts)
	local players, chasing = nil, nil
	hook("PatrolManager", "update_host", function(original, self, ...)
		local ok, places = pcall(M.player_places, self)
		players = ok and places or nil
		if players then
			local got, list = pcall(M.chasing, self, players)
			chasing = got and list or nil
		end
		local results = { pcall(original, self, ...) }
		players, chasing = nil, nil
		if not results[1] then error(results[2], 0) end
		return unpack(results, 2, table.maxn(results))
	end, opts)
	hook("CameraManager", "is_position_inside_frustum", function(original, self, position, left, ...)
		if not players or left ~= M.KEEP_MARGIN then return original(self, position, left, ...) end
		local a, b, c, d = original(self, position, left, ...)
		if a then return a, b, c, d end
		if position and M.near_players(players, position.x, position.y) then return true, b, c, d end
		if position and chasing and #chasing > 0 and M.one_of(chasing, position) then return true, b, c, d end
		return a, b, c, d
	end, opts)
	hook("EncounterManager", "remove_enemies_far_away", function(original, self, radius, ...)
		return original(self, M.encounter_radius(radius), ...)
	end, opts)
end

function M.start(env)
	env_ref = env
	if env.config.get("keep_patrols") ~= false then start_keep_patrols(env) end
	if env.config.get("throw_range") ~= false then start_throw_range(env) end
	if env.config.get("max_weapon_range") ~= false then
		start_weapon_range(env)
		start_falloff(env)
	end
	if env.config.get("far_detection") ~= false then start_enemy_detection(env) end
	if env.config.get("free_movement") ~= false then start_free_movement(env) end
end

return M
