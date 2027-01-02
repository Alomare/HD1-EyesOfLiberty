-- The shoulder camera: rig math, collision, look input, camera-relative movement, the top-down
-- frustum kept for the game's rules, and stepping aside.
local E = dofile("tests/engine.lua")

local function rig() return obsidian.module("src/rig") end

-- Starts src/camera.lua on the fake engine and runs one frame of input and camera for `masters`.
local function frame(e, env, masters, dt)
	local update_masters = E.hook("InputComponent", "update_masters")
	local seen = nil
	update_masters(function() seen = CameraManager.follow_spin end, {}, masters, dt or 0.016)
	E.hook("CameraManager", "update")(function() end, CameraManager, dt or 0.016)
	return seen
end

local function started(api)
	local e = E.install()
	local env = E.env(api)
	env.config.start(env)
	obsidian.module("src/camera").start(env)
	return e, env
end

return {
	{ "a map marker click doesn't fire a vehicle, and the game cursor comes back clean", function()
		local cam = obsidian.module("src/camera")
		local st = { output_table = { fire_amount = 1, fire = true, fire_auto = true, throw_amount = 1, throw = true, map = true } }
		cam.hold_fire(st)
		local out = st.output_table
		eq(out.fire_amount, 0) eq(out.fire, false) eq(out.fire_auto, false) eq(out.throw_amount, 0) eq(out.throw, false)
		eq(out.map, true, "the rest stays")
		cam.hold_fire({}) cam.hold_fire(nil)
		eq(cam.map_open({ api = { map = { is_open = function() return true end } } }), true)
		eq(cam.map_open({ api = { map = { is_open = function() error("x") end } } }), false)
		eq(cam.map_open({}), false)
		local calls = {}
		local cursors = { current_cursor = "hud/cursors/game", next_cursor = "hud/cursors/game_inactive",
			cursor_transition_timer = 0.035, cursor_transition_index = 2, shown = false }
		function cursors:set_show_cursor(on)
			calls[#calls + 1] = on
			if self.shown ~= on then self.shown = on end
		end
		local was = cam.give_cursor_back(cursors)
		assert(was:find("game_inactive"), "the log names what was there")
		eq(cursors.current_cursor, "hud/cursors/game_inactive", "the step between cursors is finished")
		eq(cursors.next_cursor, nil) eq(cursors.cursor_transition_timer, nil)
		eq(calls[1], false, "hidden through the game's own call") eq(cursors.shown, false)
	end },

	{ "the Hellpod ride falls, lands on the game's shake, holds and glides into the shoulder view", function()
		local pod = obsidian.module("src/pod")
		local e, env = started()
		local masters = E.player(e, "me")
		frame(e, env, masters, 0.05)
		local shoulder = e.calls.set_local_position[3].z
		E.hook("CharacterStateCutscene", "on_enter")(function() end, "me", {}, nil, { animation = "intro_land", time = 5.4 })
		local cam = obsidian.module("src/camera")
		assert(cam.drop, "a drop started")
		frame(e, env, masters, 0.05)
		local high = e.calls.set_local_position[3].z
		assert(high > 40, "on the pod, high up: " .. high)
		eq(env.state.dropping, true, "the crosshair stays away")
		near(env.view.pitch, pod.PITCH, "looking down", 1e-6)
		frame(e, env, masters, 0.5)
		assert(e.calls.set_local_position[3].z < high, "falling")
		-- The game's hellpod shake near the spot lands the pod.
		_G.CameraShakeSettings = { hellpod = {} }
		E.hook("CameraManager", "add_shake")(function() end, CameraManager, CameraShakeSettings.hellpod, { x = 1, y = 0, z = 0 })
		eq(cam.drop.landed ~= nil, true, "landed")
		eq(#obsidian.module("src/shake").list, 1, "the landing shake")
		frame(e, env, masters, pod.HOLD * 0.5)
		near(env.view.pitch, pod.PITCH, "held on the pod", 1e-6)
		for _ = 1, 40 do frame(e, env, masters, 0.1) end
		eq(cam.drop, nil, "the ride is over")
		eq(env.state.dropping, false)
		near(e.calls.set_local_position[3].z, shoulder, "back in the shoulder view", 1e-3)
		_G.CameraShakeSettings = nil
		E.remove()
	end },

	{ "a new body rides its Hellpod before the game reads its input", function()
		local e, env = started()
		frame(e, env, E.player(e, "me"), 0.05)
		-- Dead: the next body drops in, and the game knows it as nobody's yet.
		e.units.me.alive = false
		E.player(e, "body2", { position = { x = 5, y = 5, z = 0 } })
		E.hook("CharacterStateCutscene", "on_enter")(function() end, "body2", {}, nil, { animation = "intro_land", time = 5.4 })
		local cam = obsidian.module("src/camera")
		assert(cam.drop, "the ride started for the new body")
		-- Frames with no input at all from the game, as in the cutscene.
		for _ = 1, 10 do E.hook("CameraManager", "update")(function() end, CameraManager, 0.05) end
		eq(env.state.active, true, "the shoulder view stays on for the ride")
		assert(e.calls.set_local_position[3].z > 20, "on the pod, high up")
		E.remove()
	end },

	{ "the Hellpod ride lands by itself, and other cutscenes and players don't start one", function()
		local pod = obsidian.module("src/pod")
		local s = pod.new({ x = 0, y = 0, z = 0 })
		pod.step(s, pod.LAND_FALLBACK)
		eq(s.landed, pod.LAND_FALLBACK, "landed without a shake")
		eq(pod.blend(s), 0)
		pod.step(s, pod.HOLD + pod.GLIDE / 2)
		near(pod.blend(s), 0.5, "half way, eased", 1e-6)
		eq(pod.step(s, pod.GLIDE), false, "over")
		local e, env = started()
		frame(e, env, E.player(e, "me"))
		local on_enter = E.hook("CharacterStateCutscene", "on_enter")
		on_enter(function() end, "me", {}, nil, { animation = "extract", time = 3 })
		on_enter(function() end, "friend", {}, nil, { animation = "intro_land", time = 5.4 })
		eq(obsidian.module("src/camera").drop, nil)
		OPTIONS.hellpod_camera = false
		on_enter(function() end, "me", {}, nil, { animation = "intro_land", time = 5.4 })
		eq(obsidian.module("src/camera").drop, nil, "option off")
		OPTIONS.hellpod_camera = nil
		E.remove()
	end },

	{ "firing rumbles the view softly and the game's shakes are held to a little", function()
		local shake = obsidian.module("src/shake")
		shake.clear()
		local x, y = shake.offset(0.016, 1)
		eq(x, 0) eq(y, 0)
		shake.fired(false)
		local most = 0
		for _ = 1, 5 do
			x, y = shake.offset(0.016, 1)
			most = math.max(most, math.sqrt(x * x + y * y))
		end
		assert(most > 0 and most <= shake.FIRE.amp * 1.5, "a soft rumble: " .. most)
		for _ = 1, 30 do shake.offset(0.016, 1) end
		x, y = shake.offset(0.016, 1)
		eq(x, 0, "gone after the last shot") eq(y, 0)
		shake.fired(true)
		shake.offset(0.004, 1)
		eq(shake.fire.vehicle, true)
		shake.clear()
		shake.game.x, shake.game.y = 3, 4
		x, y = shake.offset(0.016, 1)
		near(math.sqrt(x * x + y * y), shake.GAME_MOST, "a big blast held to a little", 1e-9)
		shake.clear()
	end },

	{ "the game's shakes reach the shoulder view as much as the option says", function()
		local shake = obsidian.module("src/shake")
		shake.clear()
		local e, env = started()
		local masters = E.player(e, "me")
		frame(e, env, masters)
		local still = e.calls.set_local_position[3]
		local sx = still.x
		local cm_shaker = {}
		CameraManager.camera_shaker = cm_shaker
		local update = E.hook("CameraManager", "update")
		local shaker = E.hook("CameraShaker", "update")
		local function shaken(level)
			OPTIONS.camera_shake = level
			E.hook("InputComponent", "update_masters")(function() end, {}, masters, 0.016)
			update(function() shaker(function() return { x = 0.2, y = 0 } end, cm_shaker, 0.016) end, CameraManager, 0.016)
			return e.calls.set_local_position[3].x - sx
		end
		near(shaken("off"), 0, "off", 1e-9)
		near(shaken("medium"), 0.2 * obsidian.module("src/camera").GAME_SHAKE, "medium: the game's, sized for the near camera", 1e-6)
		near(shaken("strong"), 0.2 * obsidian.module("src/camera").GAME_SHAKE * shake.LEVEL.strong, "strong", 1e-6)
		OPTIONS.camera_shake = nil
		E.remove()
	end },

	{ "the game's screen effects on the camera widen with the view and go back after", function()
		local e, env = started()
		local links = {}
		_G.Matrix4x4 = { identity = function() return {} end, set_element = function(m, r, c, v) m[r .. "," .. c] = v end }
		World.link_particles = function(_, id, unit, node, m) links[#links + 1] = { id = id, x = m["1,1"], y = m["2,2"], z = m["3,3"] } end
		CameraManager.camera_particles = {}
		local add = E.hook("CameraManager", "add_camera_particle")
		add(function(self, name) self.camera_particles[name] = "fx" .. name end, CameraManager, "alarm", "fx/alarm", true)
		frame(e, env, E.player(e, "me"))
		local want = math.tan(math.rad(70) / 2) / math.tan(math.rad(60) / 2) * obsidian.module("src/camera").PARTICLE_MARGIN
		local last = links[#links]
		eq(last.id, "fxalarm")
		near(last.y, 1 / want, "pulled nearer by as much as the view is wider", 1e-6)
		near(last.z, 1, "height kept: nearness does the widening", 1e-9)
		near(last.x, (1920 / 1080) / 1.777778, "with the game's own stretch", 1e-4)
		local n = #links
		frame(e, env, E.player(e, "me"))
		eq(#links, n, "linked once while the view keeps its width")
		obsidian.module("src/camera").release(env, CameraManager)
		near(links[#links].y, 1, "back to the game's size", 1e-9)
		E.remove()
	end },

	{ "a spread fit stretches the places instead of pulling the effect in", function()
		local cam = obsidian.module("src/camera")
		local x, y, z = cam.particle_axes(1.2, 3, "spread")
		near(x, 3.6, "x") eq(y, 1, "y") eq(z, 3, "z")
		x, y, z = cam.particle_axes(1.2, 1.2, "pull")
		eq(x, 1.2, "x") near(y, 1 / 1.2, "y") eq(z, 1, "z")
		-- Past PULL_MAX the rest is spread, so the effect never comes nearer than the near clip.
		x, y, z = cam.particle_axes(1.2, 3, "pull")
		near(y, 1 / cam.PULL_MAX, "y") near(z, 3 / cam.PULL_MAX, "z") near(x, 1.2 * 3 / cam.PULL_MAX, "x")
	end },

	{ "rig places the camera behind the pivot and to the shoulder", function()
		local at, dir, length = rig().place({ x = 0, y = 0, z = 1.5 }, 0, 0, 3, 0.65)
		near(at.x, 0.65, "x") near(at.y, -3, "y") near(at.z, 1.5, "z")
		near(length, math.sqrt(9 + 0.65 * 0.65), "length")
		near(rig().length(dir), 1, "unit dir")
		-- Yaw 90 looks along -x; the right side is then +y.
		local at2 = rig().place({ x = 0, y = 0, z = 0 }, 90, 0, 2, 1)
		near(at2.x, 2, "x at yaw 90", 1e-9) near(at2.y, 1, "y at yaw 90", 1e-9)
	end },

	{ "look turns with the mouse, inverts and stops at the pitch limits", function()
		local r = rig()
		local view = { yaw = 0, pitch = 0 }
		r.look(view, { x = 10, y = -5 }, nil, { speed = 1 })
		near(view.yaw, -10 * r.MOUSE_RATE, "yaw") near(view.pitch, 5 * r.MOUSE_RATE, "mouse up looks up")
		local inv = { yaw = 0, pitch = 0 }
		r.look(inv, { x = 0, y = -5 }, nil, { speed = 1, invert = true })
		near(inv.pitch, -5 * r.MOUSE_RATE, "inverted")
		r.look(view, { x = 0, y = -100000 }, nil, { speed = 1 })
		eq(view.pitch, r.PITCH_MAX, "pitch limit")
		-- The stick turns by time, past the dead zone only.
		local pad = { yaw = 0, pitch = 0 }
		r.look(pad, nil, { x = 0.1, y = 0 }, { speed = 1, dt = 1 })
		eq(pad.yaw, 0, "dead zone")
		r.look(pad, nil, { x = 1, y = 0 }, { speed = 1, dt = 0.5 })
		near(pad.yaw, -r.STICK_YAW * 0.5, "full stick")
	end },

	{ "aiming narrows the view and pulls the camera in", function()
		local r = rig()
		local d0, f0, s0 = r.lens({ distance = 4, fov = 70, side = 1, aim = 0 })
		local d1, f1, s1 = r.lens({ distance = 4, fov = 70, side = -1, aim = 1 })
		eq(d0, 4) eq(f0, 70) near(s0, r.SHOULDER)
		near(d1, 4 * r.AIM_DISTANCE) eq(f1, 70, "aiming doesn't zoom")
		assert(s1 < 0, "left shoulder")
		near(s1, -r.SHOULDER * r.AIM_SHOULDER, "aiming brings the camera in behind the head")
		assert(r.AIM_SHOULDER < 1)
		local _, _, sw = r.lens({ distance = 4, fov = 70, side = -1, aim = 0, shoulder = 1.2 })
		near(sw, -1.2, "the sideways distance option")
		local _, _, plain = r.lens({ distance = 4, fov = 70, side = 1, aim = 1 })
		local _, _, sup = r.lens({ distance = 4, fov = 70, side = 1, aim = 1, support = 1 })
		near(sup - plain, r.SUPPORT_SIDE, "a support weapon aimed over the right shoulder: farther out")
		local _, _, idle = r.lens({ distance = 4, fov = 70, side = 1, aim = 0, support = 1 })
		near(idle, r.SHOULDER, "not aiming: no extra")
		local _, _, left = r.lens({ distance = 4, fov = 70, side = -1, aim = 1, support = 1 })
		near(left, -r.SHOULDER * r.AIM_SHOULDER, "left shoulder: no extra")
		local dm, _, sm = r.lens({ distance = 7, fov = 70, side = 1, vehicle = "exosuit" })
		near(sm, r.MECH_SHOULDER, "a mech camera sits farther to the side")
		near(dm, 7 - r.MECH_SIDE_CLOSER, "and closer")
		local dc = r.lens({ distance = 7, fov = 70, side = 0, vehicle = "exosuit" })
		near(dc, 7, "in the middle the distance is the option's")
		local _, _, sv = r.lens({ distance = 7, fov = 70, side = 0, vehicle = "apc" })
		eq(sv, 0, "middle")
		assert(r.height("apc", 1) < r.height("apc", 0), "beside a vehicle the camera comes down")
		for _, kind in ipairs({ "exosuit", "apc", "tank", "bike", "turret" }) do
			assert(r.height(kind, 0) >= 3.2, kind .. ": the vehicle camera sits high")
		end
		assert(r.height(nil, nil, 1) < r.height(), "a dive brings the pivot down")
		near(r.height(nil, nil, 0, 1), r.DOWN_HEIGHT, "down: near the ground")
		near(r.lens({ distance = 4, fov = 70, side = 1, down = 1 }), 4 + r.DOWN_BACK, "down: farther")
	end },

	{ "in a vehicle the swap key goes left, middle, right", function()
		local r = rig()
		eq(r.next_vehicle_side(-1), 0) eq(r.next_vehicle_side(0), 1) eq(r.next_vehicle_side(1), -1)
		eq(r.vehicle_side("exosuit", -1), -1, "a mech starts on the on-foot shoulder")
		eq(r.vehicle_side("exosuit", 1), 1)
		eq(r.vehicle_side("apc", 1), 0, "other vehicles start in the middle")
	end },

	{ "collision pulls in at once and eases back out", function()
		local r = rig()
		eq(r.pull_in(3, nil), 3, "nothing hit")
		near(r.pull_in(3, 1.5), 1.5 - r.MARGIN, "pulled in")
		eq(r.pull_in(3, 0.1), r.MIN_LENGTH, "never inside the pivot")
		eq(r.follow_length(3, 1, 0.016), 1, "in at once")
		local out = r.follow_length(1, 3, 0.016)
		assert(out > 1 and out < 1.2, "out slowly: " .. out)
		-- The same time in small or large frames lands at the same place.
		local a, b = 1, 1
		for _ = 1, 10 do a = r.follow_length(a, 3, 0.01) end
		b = r.follow_length(b, 3, 0.1)
		near(a, b, "frame rate", 1e-9)
	end },

	{ "the pivot follows smoothly and snaps after a teleport", function()
		local r = rig()
		local p = r.follow_pivot({ x = 0, y = 0, z = 0 }, { x = 1, y = 0, z = 1 }, 0.016)
		assert(p.x > 0 and p.x < 1 and p.z > 0 and p.z < p.x, "eases, height slower")
		local s = r.follow_pivot({ x = 0, y = 0, z = 0 }, { x = 100, y = 0, z = 0 }, 0.016)
		eq(s.x, 100, "snap")
	end },

	{ "the pivot moves with a walking Helldiver across the ground, whatever the frame time", function()
		local r = rig()
		local p = r.follow_pivot(nil, { x = 0, y = 0, z = 0 }, 0.033)
		-- Walking along a bend at uneven frame times: never behind across the ground.
		local t = { x = 0, y = 0, z = 0 }
		for i = 1, 30 do
			local dt = i % 2 == 0 and 0.012 or 0.045
			local a = i * 0.05
			t = { x = t.x + math.cos(a) * 7 * dt, y = t.y + math.sin(a) * 7 * dt, z = t.z + 0.02 }
			p = r.follow_pivot(p, t, dt)
			near(p.x, t.x, "x", 1e-9) near(p.y, t.y, "y", 1e-9)
		end
		assert(p.z < t.z, "height still eases")
		-- The game putting the body 3 m away in one frame eases in.
		local q = r.follow_pivot(p, { x = t.x + 3, y = t.y, z = t.z }, 0.016)
		assert(q.x > t.x and q.x < t.x + 3, "a jump eases")
		local after = r.follow_pivot(q, { x = t.x + 3.1, y = t.y, z = t.z }, 0.016)
		assert(after.x > q.x + 0.1 - 1e-9, "the walk after it still carries")
	end },

	{ "the camera frame sits behind the Helldiver and a wall pulls it in", function()
		OPTIONS.foot_distance, OPTIONS.foot_fov, OPTIONS.shoulder = 3, 70, "right"
		local e, env = started()
		local masters = E.player(e, "me", { position = { x = 10, y = 20, z = 0 } })
		frame(e, env, masters)
		assert(env.state.active, "active")
		local pos = e.calls.set_local_position[3]
		local want = rig().place({ x = 10, y = 20, z = rig().FOOT_HEIGHT }, 0, rig().START_PITCH, 3, rig().SHOULDER)
		near(pos.x, want.x, "shoulder", 1e-6) near(pos.y, want.y, "behind", 1e-6) near(pos.z, want.z, "height", 1e-6)
		assert(pos.y < 20 and pos.x > 10, "behind and to the right")
		near(e.calls.set_vertical_fov[2], math.rad(70), "fov")
		assert(e.calls.update_unit, "camera unit updated")
		e.hit = 1.5
		frame(e, env, masters)
		local pulled = e.calls.set_local_position[3]
		local d = math.sqrt((pulled.x - 10) ^ 2 + (pulled.y - 20) ^ 2 + (pulled.z - rig().FOOT_HEIGHT) ^ 2)
		near(d, 1.5 - rig().MARGIN, "pulled in", 1e-6)
		E.remove()
	end },

	{ "W moves where the camera looks, and other units keep the game's turn", function()
		local e, env = started()
		local masters = E.player(e, "me")
		frame(e, env, masters)
		e.mouse = { x = 100, y = 0 }
		frame(e, env, masters)
		e.mouse = { x = 0, y = 0 }
		local camera = obsidian.module("src/camera")
		local spin = CameraManager.follow_spin
		local queue = E.hook("InputComponent", "queue_command_master")
		local got, faced = {}, nil
		-- What the game's update_masters does: W turned by the top-down spin, for each master.
		local function game()
			for _, unit in ipairs({ "me", "bot" }) do
				local w = { x = -math.sin(spin), y = math.cos(spin), z = 0 }
				queue(function(_, u, _, _, d) got[u] = d end, {}, unit, "mover", "set_movement", w)
			end
			local input = { movement = { x = -math.sin(spin), y = math.cos(spin), z = 0 } }
			queue(function(_, _, _, _, d) faced = d.movement end, {}, "me", "character", "input", input)
		end
		E.hook("InputComponent", "update_masters")(game, {}, masters, 0.016)
		local f = rig().flat_forward(camera.view.yaw)
		near(got.me.x, f.x, "x", 1e-9) near(got.me.y, f.y, "y", 1e-9)
		near(faced.x, f.x, "character input", 1e-9)
		near(got.bot.x, -math.sin(spin), "a bot keeps the game's turn", 1e-9)
		eq(CameraManager.follow_spin, spin, "follow_spin never changes")
		near(camera.view.yaw, -100 * rig().MOUSE_RATE, "mouse turned the view", 1e-9)
		-- Outside update_masters nothing is turned.
		local later = { x = 0, y = 1, z = 0 }
		queue(function() end, {}, "me", "mover", "set_movement", later)
		eq(later.x, 0)
		-- The map open: it pans by the character input's movement, which stays as the game turned it.
		env.api = { map = { is_open = function() return true end } }
		E.hook("InputComponent", "update_masters")(game, {}, masters, 0.016)
		near(faced.x, -math.sin(spin), "map: the game's turn", 1e-9)
		near(got.me.x, -math.sin(spin), "map: the game's turn for the mover too", 1e-9)
		env.api = nil
		E.remove()
	end },

	{ "options change the camera at once", function()
		OPTIONS.foot_distance, OPTIONS.shoulder = 3, "right"
		local e, env = started()
		local masters = E.player(e, "me")
		env.config.set("shoulder", "left")
		env.config.set("foot_distance", 6)
		frame(e, env, masters)
		local pos = e.calls.set_local_position[3]
		local want = rig().place({ x = 0, y = 0, z = rig().FOOT_HEIGHT }, 0, rig().START_PITCH, 6, -rig().SHOULDER)
		near(pos.x, want.x, "left shoulder", 1e-6) near(pos.y, want.y, "new distance", 1e-6)
		E.remove()
	end },

	{ "stays off with a toast while Third Person Camera is installed", function()
		local e, env = started()
		HD2CAM_OVERLAY = { done = true }
		frame(e, env, E.player(e, "me"))
		eq(env.state.active, false, "off")
		eq(e.calls.set_local_position, nil, "camera untouched")
		local toast = false
		for _, l in ipairs(LOGS) do toast = toast or l:find("toast: Eyes of Liberty stays off", 1, true) ~= nil end
		assert(toast, "toast")
		E.remove()
	end },

	{ "steps aside while another mod has the camera, and comes back", function()
		local taken = true
		local e, env = started({ world = { camera = { taken = function() return taken end } } })
		local masters = E.player(e, "me")
		frame(e, env, masters)
		eq(env.state.active, false, "taken")
		taken = false
		frame(e, env, masters)
		eq(env.state.active, true, "back")
		E.remove()
	end },

	{ "the toggle key gives the view back to the top-down camera", function()
		local e, env = started()
		local masters = E.player(e, "me")
		frame(e, env, masters)
		eq(env.state.active, true)
		KEYS.toggle_view.fn() KEYS.toggle_view.fn() -- first person, then top-down
		frame(e, env, masters)
		eq(env.state.active, false, "off")
		eq(STORED.camera_mode, "default", "kept")
		eq(e.calls.set_vertical_fov[2], CameraManager.fov, "game's field of view back")
		E.remove()
	end },

	{ "the game places the drawn camera only while the top-down view is on", function()
		local e, env = started()
		local masters = E.player(e, "me")
		local input, update = E.hook("InputComponent", "update_masters"), E.hook("CameraManager", "update")
		local reached = {}
		local function game()
			e.calls.set_local_position = nil
			Camera.set_local_position("camera", "camera_unit", "top-down")
			reached[#reached + 1] = e.calls.set_local_position ~= nil
		end
		local function step()
			input(function() end, {}, masters, 0.016)
			update(game, CameraManager, 0.016)
		end
		step() step() step()
		eq(reached[1], true, "first frame: the game still places the camera")
		eq(reached[2], false, "then the game's pose stays out of the engine")
		eq(reached[3], false, "every frame after")
		eq(env.state.active, true, "shoulder camera on")
		eq(type(e.calls.set_local_position[3]), "table", "the shoulder pose is the one written")
		eq(rawget(Camera, "set_local_position"), nil, "Camera put back after the game's update")
		KEYS.toggle_view.fn() KEYS.toggle_view.fn() -- first person, then top-down
		step()
		eq(reached[4], true, "toggled off: the game places the camera again")
		eq(env.state.active, false, "off")
		E.remove()
	end },

	{ "a failing frame puts the top-down pose back on the camera", function()
		local e, env = started()
		local masters = E.player(e, "me")
		frame(e, env, masters)
		frame(e, env, masters)
		eq(env.state.active, true)
		local cam = obsidian.module("src/camera")
		local drive = cam.drive
		cam.drive = function() error("broken frame") end
		e.calls.set_local_position = nil
		frame(e, env, masters)
		cam.drive = drive
		eq(env.state.active, false, "released")
		local pos = e.calls.set_local_position and e.calls.set_local_position[3]
		assert(pos, "a pose was written")
		eq(pos.x .. "," .. pos.y .. "," .. pos.z, "0,-10,17", "the game's top-down pose")
		E.remove()
	end },

	{ "two players on one computer keep the shared top-down view", function()
		local e, env = started()
		local masters = E.player(e, "me")
		e.units.friend = { position = { x = 0, y = 0, z = 0 }, forward = { x = 0, y = 1, z = 0 }, character = {} }
		masters.friend = { state = { pad_number = 1, input_data = { is_active = true } } }
		frame(e, env, masters)
		eq(env.state.active, false)
		E.remove()
	end },

	{ "a second player joining turns third person off with a message, and leaving brings it back", function()
		local e, env = started()
		local cam = obsidian.module("src/camera")
		local function said(text)
			local n = 0
			for _, l in ipairs(LOGS) do if l == "toast: " .. text then n = n + 1 end end
			return n
		end
		local masters = E.player(e, "me")
		frame(e, env, masters)
		eq(env.state.active, true, "one player")
		e.units.friend = { position = { x = 0, y = 0, z = 0 }, forward = { x = 0, y = 1, z = 0 }, character = {} }
		masters.friend = { state = { pad_number = 1, input_data = { is_active = true } } }
		frame(e, env, masters)
		frame(e, env, masters)
		eq(env.state.active, false, "two players share the screen")
		eq(said(cam.SHARED_TEXT), 1, "the reason, once")
		masters.friend = nil
		frame(e, env, masters)
		eq(env.state.active, true, "one player again")
		eq(said(cam.BACK_TEXT), 1, "back, said once")
		-- With split screen the views come back by themselves, after the loadout for one.
		env.splits = function() return true end
		masters.friend = { state = { pad_number = 1, input_data = { is_active = true } } }
		frame(e, env, masters)
		eq(env.state.active, false)
		masters.friend = nil
		frame(e, env, masters)
		eq(said(cam.SHARED_TEXT), 1, "no word") eq(said(cam.BACK_TEXT), 1)
		E.remove()
	end },

	{ "a dive brings the camera down fast, never closer, and eases it back up after", function()
		local e, env = started()
		local masters = E.player(e, "me")
		e.units.me.health = { is_dodging = false }
		local function back()
			local v = env.view
			return rig().dot(rig().sub(v.pivot, v.position), v.forward)
		end
		for _ = 1, 30 do frame(e, env, masters, 0.05) end
		local before = back()
		near(before, 3, "the on-foot distance", 1e-3)
		local high = env.view.pivot.z
		e.units.me.health.is_dodging = true
		frame(e, env, masters, 0.05)
		local first = env.view.pivot.z
		assert(first < high and first > high - rig().DIVE_DROP + 0.05, "on the way down, not there at once: " .. first)
		for _ = 1, 20 do frame(e, env, masters, 0.05) end
		near(back(), before, "no closer", 1e-2)
		near(env.view.pivot.z, high - rig().DIVE_DROP, "down toward the Helldiver", 1e-2)
		e.units.me.health.is_dodging = false
		for _ = 1, 80 do frame(e, env, masters, 0.05) end
		near(env.view.pivot.z, high, "all the way up", 1e-2)
		OPTIONS.dive_camera = false
		e.units.me.health.is_dodging = true
		for _ = 1, 5 do frame(e, env, masters, 0.05) end
		near(env.view.pivot.z, high, "option off: stays up", 1e-2)
		E.remove()
	end },

	{ "down and crawling, the camera goes near the ground and backs away a metre", function()
		local e, env = started()
		local masters = E.player(e, "me")
		e.units.me.health = { is_downed = false }
		local function back()
			local v = env.view
			return rig().dot(rig().sub(v.pivot, v.position), v.forward)
		end
		for _ = 1, 30 do frame(e, env, masters, 0.05) end
		local before, high = back(), env.view.pivot.z
		local ground = high - rig().FOOT_HEIGHT
		e.units.me.health.is_downed = true
		for _ = 1, 80 do frame(e, env, masters, 0.05) end
		near(env.view.pivot.z, ground + rig().DOWN_HEIGHT, "near the ground", 1e-2)
		near(back(), before + rig().DOWN_BACK, "a metre farther", 1e-2)
		e.units.me.health.is_downed = false
		for _ = 1, 80 do frame(e, env, masters, 0.05) end
		near(env.view.pivot.z, high, "back up", 1e-2)
		OPTIONS.downed_camera = false
		e.units.me.health.is_downed = true
		for _ = 1, 5 do frame(e, env, masters, 0.05) end
		near(env.view.pivot.z, high, "option off: stays up", 1e-2)
		E.remove()
	end },

	{ "the shoulder swap eases across instead of jumping", function()
		local e, env = started()
		local masters = E.player(e, "me")
		local function side()
			local v = env.view
			return rig().dot(rig().sub(v.position, v.pivot), rig().right(v.yaw))
		end
		for _ = 1, 5 do frame(e, env, masters, 0.05) end
		near(side(), rig().SHOULDER, "right shoulder", 1e-6)
		KEYS.swap_shoulder.fn()
		frame(e, env, masters, 0.05)
		local s = side()
		assert(s < rig().SHOULDER - 0.1 and s > -rig().SHOULDER + 0.1, "on the way across: " .. s)
		for _ = 1, 40 do frame(e, env, masters, 0.05) end
		near(side(), -rig().SHOULDER, "left shoulder", 1e-3)
		E.remove()
	end },

	{ "name cards go above heads in the shoulder view", function()
		local e, env = started()
		local masters = E.player(e, "me")
		frame(e, env, masters)
		local seen = {}
		local w2v, hud = E.hook("ViewportProxy", "world_to_viewport"), E.hook("Hud", "pre_update_and_draw_hud")
		local function project(_, p) seen[#seen + 1] = p.z return p end
		local function game()
			w2v(project, e.viewport, E.V3(0, 0, 0))
			w2v(project, e.viewport, E.V3(0, 0, 0))
		end
		hud(game, {})
		eq(seen[1], obsidian.module("src/frustum").NAME_HEIGHT, "the feet point goes above the head")
		eq(seen[2], 0, "only the first projection of each card")
		seen = {}
		OPTIONS.names_above = false
		hud(game, {})
		eq(seen[1], 0, "option off: at the feet")
		E.remove()
	end },

	{ "Obsidian API bots on this machine don't count as a second player", function()
		local bot = { unit = function() return "bot" end }
		local e, env = started({ bots = { all = function() return { bot } end } })
		local masters = E.player(e, "me")
		e.units.bot = { position = { x = 0, y = 0, z = 0 }, forward = { x = 0, y = 1, z = 0 }, character = {} }
		masters.bot = { state = { pad_number = 3, input_data = { is_active = true } } }
		frame(e, env, masters)
		eq(env.state.active, true)
		E.remove()
	end },

	{ "the game's rules see the top-down screen, the HUD sees the view", function()
		local e, env = started()
		local masters = E.player(e, "me")
		frame(e, env, masters)
		local fr = obsidian.module("src/frustum")
		-- The real viewport answers for the third-person view: everything is "behind" here.
		ViewportProxy = { world_to_viewport = function() return E.V3(-1, -1, -1) end }
		local w2v = E.hook("ViewportProxy", "world_to_viewport")
		local inside = function(self, p)
			local v = w2v(ViewportProxy.world_to_viewport, self.viewport, p)
			return v.x >= 0 and v.x <= 1920 and v.z >= 0 and v.z <= 1080
		end
		local rules = E.hook("CameraManager", "is_position_inside_frustum")
		-- A point straight ahead of the top-down camera, on the ground.
		local cam = fr.top_down(CameraManager)
		local ahead = rig().add(cam.position, cam.forward, 20)
		eq(rules(inside, CameraManager, ahead), true, "rules: inside the top-down screen")
		local draw = E.hook("Hud", "draw_plugins")
		local got = nil
		draw(function() got = rules(inside, CameraManager, ahead) end)
		eq(got, false, "HUD: the real view")
		ViewportProxy = nil
		E.remove()
	end },

	{ "top-down projection and the inverse agree", function()
		local fr = obsidian.module("src/frustum")
		local cam = fr.camera_from({ x = 0, y = -10, z = 17 }, { x = 0, y = 0.5, z = -0.866 }, math.rad(60))
		local x, depth, y = fr.project(cam, { x = 3, y = 2, z = 0 }, 1920, 1080)
		local p = fr.unproject(cam, x, y, depth, 1920, 1080)
		near(p.x, 3, "x", 1e-6) near(p.y, 2, "y", 1e-6) near(p.z, 0, "z", 1e-6)
		local cx, _, cy = fr.project(cam, rig().add(cam.position, cam.forward, 10), 1920, 1080)
		near(cx, 960, "centre x", 1e-6) near(cy, 540, "centre y", 1e-6)
	end },

	{ "points behind the view go off screen for drawing", function()
		local e, env = started()
		frame(e, env, E.player(e, "me"))
		local w2s = E.hook("CameraManager", "world_to_screen")
		local v = w2s(function() return E.V3(500, 500, -3) end, CameraManager, E.V3())
		assert(v.x < 0 or v.x > 1920 or v.y < 0 or v.y > 1080, "off screen") eq(v.z, -3, "depth kept")
		local front = w2s(function() return E.V3(500, 500, 3) end, CameraManager, E.V3())
		eq(front.x, 500)
		E.remove()
	end },

	{ "projecting with the destroyed viewport after a mission answers nil", function()
		local e, env = started()
		frame(e, env, E.player(e, "me"))
		local w2s, w2v = E.hook("CameraManager", "world_to_screen"), E.hook("CameraManager", "world_to_viewport")
		local game = function(self) return self.viewport:world_to_viewport() end
		local dead = { viewport = { destroyed = true } }
		eq(w2s(game, dead, E.V3()), nil, "world_to_screen")
		eq(w2v(game, dead, E.V3()), nil, "world_to_viewport")
		env.state.active = false
		eq(w2s(game, dead, E.V3()), nil, "in top-down too")
		E.remove()
	end },

	{ "HUD plugins that ask the viewport straight don't mirror points behind the view", function()
		local e, env = started()
		frame(e, env, E.player(e, "me"))
		local w2v = E.hook("ViewportProxy", "world_to_viewport")
		-- Camera.world_to_screen as the proxy answers it: x, depth, y.
		local v = w2v(function() return E.V3(800, -4, 400) end, CameraManager.viewport, E.V3())
		assert(v.x < 0 or v.x > 1920 or v.z < 0 or v.z > 1080, "off screen") eq(v.y, -4, "depth kept")
		local front = w2v(function() return E.V3(800, 4, 400) end, CameraManager.viewport, E.V3())
		eq(front.x, 800) eq(front.z, 400)
		local other = w2v(function() return E.V3(800, -4, 400) end, {}, E.V3())
		eq(other.x, 800, "another viewport (the galaxy map) is left alone")
		env.state.active = false
		local off = w2v(function() return E.V3(800, -4, 400) end, CameraManager.viewport, E.V3())
		eq(off.x, 800, "top-down is left alone")
		E.remove()
	end },

	{ "a vehicle uses the vehicle distance and field of view", function()
		OPTIONS.vehicle_distance, OPTIONS.vehicle_fov = 8, 80
		local e, env = started({ vehicles = { kind = function() return "exosuit" end } })
		local masters = E.player(e, "me", { seat = "mech" })
		e.units.mech = { position = { x = 0, y = 0, z = 0 }, forward = { x = 0, y = 1, z = 0 } }
		frame(e, env, masters)
		eq(env.state.vehicle, true)
		local pos = e.calls.set_local_position[3]
		local want = rig().place({ x = 0, y = 0, z = rig().height("exosuit", 1) }, 0, rig().START_PITCH, 8 - rig().MECH_SIDE_CLOSER, rig().MECH_SHOULDER)
		near(pos.x, want.x, "beside the right shoulder", 1e-6) near(pos.y, want.y, "vehicle distance", 1e-6)
		near(pos.z, want.z, "mech height", 1e-6)
		KEYS.swap_shoulder.fn()
		eq(obsidian.module("src/camera").ride.side, -1, "right to left")
		KEYS.swap_shoulder.fn()
		eq(obsidian.module("src/camera").ride.side, 0, "left to the middle")
		for _ = 1, 60 do frame(e, env, masters) end
		pos = e.calls.set_local_position[3]
		near(pos.x, 0, "middle", 1e-3)
		near(e.calls.set_vertical_fov[2], math.rad(80), "vehicle fov")
		-- Driving reads the movement back through the same yaw.
		local seen = nil
		E.hook("VehicleComponent", "update_masters")(function() seen = CameraManager.follow_spin end, {}, { mech = {} })
		near(seen, math.rad(obsidian.module("src/camera").view.yaw), "vehicle steering follows the view")
		-- With somebody else at the wheel, their view steers, not this one.
		e.units.mech.seat = { seated_units = { "friend", "me" } }
		CameraManager.follow_spin = 9
		E.hook("VehicleComponent", "update_masters")(function() seen = CameraManager.follow_spin end, {}, { mech = {} })
		eq(seen, 9, "a gunner doesn't steer")
		E.remove()
	end },

	{ "the own name card goes in the shoulder view, the cards of others stay", function()
		local e, env = started()
		local masters = E.player(e, "me")
		frame(e, env, masters)
		local destroyed = nil
		local hud = { hd_gui = { destroy_text = function(_, t) destroyed = t end } }
		local info = { gui_objects = { texts = { in_world_name = "card" } } }
		local drew = 0
		local draw = E.hook("Hud", "draw_player_name_in_world")
		local function game() drew = drew + 1 end
		draw(game, hud, 0.016, info, {}, "me", {}, {}, {}, "Me", false, 1)
		eq(drew, 0, "own card skipped") eq(destroyed, "card") eq(info.gui_objects.texts.in_world_name, nil)
		draw(game, hud, 0.016, info, {}, "friend", {}, {}, {}, "Friend", true, 2)
		eq(drew, 1, "a friend's card stays")
		KEYS.toggle_view.fn() KEYS.toggle_view.fn() -- first person, then top-down
		frame(e, env, masters)
		draw(game, hud, 0.016, info, {}, "me", {}, {}, {}, "Me", false, 1)
		eq(drew, 2, "top-down: the own card is back")
		E.remove()
	end },

	{ "on the ship the HUD is drawn after the camera update", function()
		local e, env = started()
		-- The game's script defines Hud after an early one: the hook waits for it.
		for i = 1, #HOOKS do if HOOKS[i].require == "lua/hud/hud" then HOOKS[i].fn() end end
		local masters = E.player(e, "me")
		CameraManager.state = "follow_menu"
		frame(e, env, masters)
		local order = {}
		local hud = { update = function(self, dt, players) E.hook("Hud", "update")(function() order[#order + 1] = "hud" end, self, dt, players) end }
		E.hook("Hud", "update")(function() order[#order + 1] = "hud early" end, hud, 0.016, {})
		eq(#order, 0, "held back")
		E.hook("CameraManager", "update")(function() order[#order + 1] = "camera" end, CameraManager, 0.016)
		eq(order[1], "camera") eq(order[2], "hud", "drawn once, after")
		CameraManager.state = "follow"
		order = {}
		E.hook("Hud", "update")(function() order[#order + 1] = "hud" end, hud, 0.016, {})
		eq(order[1], "hud", "in a mission the game's order stays")
		E.remove()
	end },

	{ "a name card behind the camera goes off screen on the side to turn to", function()
		local f = obsidian.module("src/frustum")
		local cam = f.camera_from({ x = 0, y = 0, z = 0 }, { x = 0, y = 1, z = 0 }, math.rad(60))
		local x, y = f.behind(cam, { x = 5, y = -10, z = 0 }, 1920, 1080)
		assert(x > 1920 and x < 2200, "behind and right: just off the right edge") near(y, 540)
		x, y = f.behind(cam, { x = 0, y = -10, z = 0 }, 1920, 1080)
		near(x, 960) assert(y < 0, "dead behind: below the screen")
	end },

	{ "a name card fades to a tenth as the crosshair comes onto it", function()
		local f = obsidian.module("src/frustum")
		eq(f.tag_distance(960, 519, 960, 540, 100, 20, 1), 0, "on the card")
		near(f.tag_distance(1064, 519, 960, 540, 100, 20, 1), 50, "beside it")
		near(f.tag_alpha(0, 1), 0.1) near(f.tag_alpha(16, 1), 0.1) near(f.tag_alpha(90, 1), 1) near(f.tag_alpha(500, 1), 1)
		assert(f.tag_alpha(50, 1) > 0.1 and f.tag_alpha(50, 1) < 1)
		_G.Color = function(a, r, g2, b) return { a, r, g2, b } end
		_G.Quaternion = _G.Quaternion or {}
		local was = Quaternion.to_elements
		Quaternion.to_elements = function(c) return c[1], c[2], c[3], c[4] end
		local seen = {}
		local class = { image = function(_, _, _, _, c) seen[#seen + 1] = c[1] end, rect = function(_, _, _, c) seen[#seen + 1] = c[1] end,
			update_text = function(_, _, _, _, c) seen[#seen + 1] = c[1] end, create_text = function(_, _, _, c) seen[#seen + 1] = c[1] end }
		local gui = setmetatable({}, { __index = class })
		f.faded(gui, 0.5, function()
			gui:image("band", 0, 0, { 200, 1, 2, 3 }) gui:rect(0, 0, { 100, 1, 2, 3 }) gui:update_text(1, "Bravo", 0, { 50, 1, 2, 3 })
		end)
		eq(seen[1], 100) eq(seen[2], 50) eq(seen[3], 25)
		eq(rawget(gui, "image"), nil, "the gui is given back")
		Quaternion.to_elements = was
	end },

	{ "a downed ally's off-screen marker and name take the red of the heartbeat", function()
		local f = obsidian.module("src/frustum")
		_G.Color = function(a, r, g2, b) return { a, r, g2, b } end
		local r, g2 = f.downed_rgb({ downed_heartbeat_interval = 1, downed_heartbeat_timer = 1 })
		eq(r, 200) eq(g2, 64)
		local seen = {}
		local gui = { screen_resolution = { width = 1920, height = 1080 } }
		local class = {
			rotated_image = function(_, icon, _, _, _, c) seen[#seen + 1] = { icon, c } end,
			update_text = function(_, _, _, _, c) seen[#seen + 1] = { "text", c } end,
			create_text = function(_, _, _, c) seen[#seen + 1] = { "text", c } end,
		}
		setmetatable(gui, { __index = class })
		local health = { downed_heartbeat_interval = 1, downed_heartbeat_timer = 1 }
		local function card()
			gui:rotated_image("icon_outofscreen_player_01", nil, nil, 0, "white")
			gui:rotated_image("other", nil, nil, 0, "white")
			gui:update_text(1, "Bravo", nil, "grey")
		end
		f.downed_marker(gui, health, { screen_pos_immediate = { x = -5, y = 300 } }, card)
		eq(seen[1][2][2], 200, "marker red") eq(seen[2][2], "white", "other images as they are") eq(seen[3][2][3], 64, "name red")
		eq(rawget(gui, "rotated_image"), nil, "the gui is given back")
		seen = {}
		f.downed_marker(gui, health, { screen_pos_immediate = { x = 500, y = 300 } }, card)
		eq(seen[1][2], "white", "on screen the game's own colours")
	end },
}
