-- First person weapon motion in plain numbers: where the held weapon, its moving parts and the left hand are in front of the
-- camera, frame by frame. Everything is in the camera's own axes: x right, y forward, z up, metres and degrees.
-- The weapon's own axes match when it points straight ahead (the barrel along +y, the top along +z).
--
-- The layers, from the hold out:
--   hold     from the hip or aimed (src/fpweapons.lua), sprinting, diving, downed, put away, or backed off a wall: one
--            goal at a time, which the weapon follows on springs, so it starts heavy, passes a little and settles
--   reload   src/fpreload.lua: the gun shows what the hands work on, on the clock of the game's reload
--   strike   src/fpmelee.lua
--   walk     steps, the lean of a side step, the weight of starting and stopping
--   sway     the weapon trails the turn of the view and swings back
--   knocks   springs hit by shots and by the beats of a reload
-- feel.say collects what the camera should feel (src/fpcam.lua): { beat = { name, strength } }.
local pose = obsidian.module("src/pose")
local spring = obsidian.module("src/spring")
local weapons = obsidian.module("src/fpweapons")
local reloads = obsidian.module("src/fpreload")
local melee = obsidian.module("src/fpmelee")
local M = {}

local AXES = { "x", "y", "z", "yaw", "pitch", "roll" }

-- Where the weapon goes, as a share of the hold replaced: pos and rot in full, for each way of holding.
M.SPRINT = {
	long = { x = 0.13, y = 0.36, z = -0.315, yaw = 46, pitch = -17, roll = -24 },
	short = { x = 0.17, y = 0.32, z = -0.30, yaw = 14, pitch = 44, roll = 6 },
	shoulder = { x = 0.22, y = 0.36, z = -0.40, yaw = 12, pitch = 12, roll = -12 },
}
M.DIVE = { x = 0.10, y = 0.34, z = -0.27, yaw = 16, pitch = 6, roll = 40 }
M.DOWNED = { x = -0.02, y = -0.02, z = 0.02, yaw = 3, pitch = 5, roll = -16 }     -- on top of the hold
M.AWAY = { x = 0.03, y = -0.10, z = -0.42, yaw = -10, pitch = -48, roll = 22 }    -- on top of the hold: down and out of view
M.WALL = { x = -0.02, y = -0.17, z = -0.05, yaw = 16, pitch = 32, roll = -14 }    -- on top of the hold, against a wall

-- How the springs of the hold follow: { omega, zeta }.
M.FOLLOW = { hold = { 15, 0.72 }, aim = { 21, 0.82 }, sprint = { 12.5, 0.66 }, away = { 15, 0.95 }, raise = { 13.5, 0.62 } }
M.SWAY = { turn = 0.020, most = 5.5, omega = 10.5, zeta = 0.48, shift = 0.0026, roll = 0.55, aim_keep = 0.28 }
M.BOB = { side = 0.0095, up = 0.0085, roll = 1.3, yaw = 0.9, pitch = 0.7, sprint = 2.0, aim_keep = 0.16 }
M.LEAN = { roll = 1.15, side = 0.0042, back = 0.0045, down = 0.0026, omega = 9, zeta = 0.6 }
M.BREATH = { rate = 1.35, up = 0.0028, pitch = 0.38, aim_keep = 0.3 }
M.RECOIL = { aim_back = 1.0, aim_turn = 0.42, most = 3.2 } -- most: kicks at once, of one shot's size
M.KNOCK = { 17, 0.42 }
M.HAND_RATE = 20

-- The left hand, by turn: where its fingers point and its palm faces, in the axes of the weapon. 0 is under the barrel.
M.PALMS = {
	[0] = { { 0.80, 0.40, -0.45 }, { 0.52, -0.08, 0.86 } },
	[1] = { { 0.30, 0.90, 0.30 }, { 0.93, -0.20, -0.25 } },
	[2] = { { 0.72, 0.62, -0.30 }, { -0.12, -0.35, -0.93 } },
}
-- From the left wrist to the palm, in the wrist's axes, and where the left hand goes without a grip of the game's.
M.PALM = { x = 0.0922, y = 0.0157, z = -0.0311 }
M.GRIPS = {
	long = { pos = { x = -0.121, y = 0.292, z = 0.0715 }, rot = { x = -0.9469, y = -0.1778, z = 0.2530, w = 0.0884 } },
	shoulder = { pos = { x = -0.130, y = 0.178, z = 0.155 }, rot = { x = -0.1706, y = -0.4915, z = 0.0639, w = 0.8516 } },
}

local function v3(t) return { x = t[1], y = t[2], z = t[3] } end
local function turn_of(fingers, palm)
	local f, p = pose.normalize(fingers), pose.normalize(palm)
	local cz = pose.normalize(pose.scale(pose.sub(p, pose.scale(f, pose.dot(p, f))), -1))
	return pose.from_axes(f, pose.cross(cz, f), cz)
end
for i, t in pairs(M.PALMS) do M.PALMS[i] = { rot = turn_of(v3(t[1]), v3(t[2])), palm = pose.normalize(v3(t[2])) } end
-- Under the right hand, for what is held in two hands close together.
do
	local rot = M.PALMS[0].rot
	M.GRIPS.short = { rot = rot, pos = pose.sub({ x = -0.045, y = 0.03, z = -0.055 }, pose.rotate(rot, M.PALM)) }
end

local function share(rate, dt) return 1 - math.exp(-rate * math.max(0, dt)) end
local function ease(v, to, rate, dt) return v + (to - v) * share(rate, dt) end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

function M.new()
	local st = { w = { aim = 0, sprint = 0, reload = 0, away = 1, dive = 0, downed = 0, wall = 0, melee = 0 }, time = 0, seed = 1,
		follow = {}, sway = { yaw = spring.new(), pitch = spring.new(), roll = spring.new() }, lean = { x = spring.new(), y = spring.new(), z = spring.new() },
		knock = spring.set(AXES, M.KNOCK[1], M.KNOCK[2]), kick = spring.set(AXES, 20, 0.5), t = 0, parts = {}, cycle = nil, strike = nil, blade = nil }
	return st
end

-- A small repeatable random number in [-1, 1], so tests see the same kicks.
local function wobble(st)
	st.seed = (st.seed * 1103515245 + 12345) % 2147483648
	return (st.seed / 2147483648) * 2 - 1
end

-- A beat knocks the gun, and the camera hears of it.
function M.beat(st, name, strength, say)
	local b = reloads.BEATS[name]
	if not b then return end
	for _, a in ipairs(AXES) do if b[a] then spring.push(st.knock, a, b[a] * strength) end end
	if say then say[#say + 1] = { name = name, strength = (b.cam or 0) * strength } end
end

-- The palm's place for a spot of a reload, in the weapon's axes, and the turn of the hand there; nil for the grip and the pouch.
function M.spot(w, place, turn)
	local name, far, back, side = place, 0, 0, 0
	if type(place) == "table" then
		if place.x then return pose.v(place.x, place.y, place.z) end
		if place.cam then return nil end
		name, far, back, side = place[1], place[2] or 0, place.back or 0, place.side or 0
	end
	local p = w.parts[name]
	if name == "bolt" and not p then
		-- No handle of its own: the back of the receiver.
		local top = w.hold == "short" and 0.14 or 0.15
		return pose.v(-0.055 + side, 0.05 - back, top)
	end
	if not p then return pose.v(-0.02, 0.12, -0.06) end
	local palm = (M.PALMS[turn or 0] or M.PALMS[0]).palm
	local thin = clamp(math.min(p.size.x, p.size.y, p.size.z) / 2, 0.012, 0.045)
	local at = pose.mad(p.at, palm, -(thin + 0.012))
	if name == "mag" then
		local o = w.out
		local long = math.abs(o.x) * p.size.x + math.abs(o.y) * p.size.y + math.abs(o.z) * p.size.z
		at = pose.mad(at, o, math.min(0.06, long * 0.2) + far)
	end
	return pose.v(at.x + side, at.y - back, at.z)
end

-- One hold of a list laid toward `to` by `k`.
local function toward(goal, to, k)
	if k <= 1e-4 then return end
	for _, a in ipairs(AXES) do goal[a] = goal[a] + (to[a] - goal[a]) * k end
end
local function add(goal, by, k)
	if k <= 1e-4 then return end
	for _, a in ipairs(AXES) do goal[a] = goal[a] + by[a] * k end
end

-- One frame. feel: dt, weapon (src/fpweapons.lua; nil with empty hands), aim, sprint, away, dive, downed (booleans), wall (0 to
-- 1: how close one is), speed (metres a second over the ground), step (the phase of the steps, radians), move = { x, y } (metres a
-- second to the right and ahead), turn = { yaw, pitch } (degrees the view turned this frame), shots (fired since the last frame),
-- firing (a beam or flame burns), reload = { t, fast, length } or nil, strike = { kind, t, n, arm } or nil, grip = { pos, rot }
-- (the left wrist on the weapon, as the game holds it) or nil, bob, sway, recoil (strengths, 1 as made), say (a list, see above).
-- Answers { pos, rot, parts, left, aim }: pos and rot (a quaternion) of the weapon, parts { name = { pos, rot, pivot } }, left { pos,
-- rot } of the left wrist in the camera's axes, aim how far it is aimed, fists { l, r } with empty hands.
function M.step(st, feel)
	local dt = clamp(feel.dt or 0.016, 0, 0.1)
	local W = feel.weapon or weapons.PLAIN.rifle
	local w, say = st.w, feel.say
	local bob_k, sway_k, recoil_k = feel.bob or 1, feel.sway or 1, feel.recoil or 1
	st.time = st.time + dt
	if st.weapon ~= W then
		st.weapon, st.parts, st.cycle, st.stayed, st.tail = W, {}, nil, nil, nil
		w.reload = 0
	end

	-- The goal of the hold, and how the springs go there.
	local strike = feel.strike
	local reload = not feel.away and not strike and feel.reload or nil
	local aiming = feel.aim and not (feel.sprint or feel.away or strike or reload) and true or false
	w.aim = ease(w.aim, aiming and 1 or 0, 14, dt)
	w.sprint = ease(w.sprint, feel.sprint and 1 or 0, 9, dt)
	w.away = ease(w.away, feel.away and 1 or 0, feel.away and 16 or 11, dt)
	w.dive = ease(w.dive, feel.dive and 1 or 0, 10, dt)
	w.downed = ease(w.downed, feel.downed and 1 or 0, 6, dt)
	w.wall = ease(w.wall, aiming and (feel.wall or 0) * 0.5 or feel.wall or 0, 10, dt)
	local goal = { x = W.hip.x, y = W.hip.y, z = W.hip.z, yaw = W.hip.yaw, pitch = W.hip.pitch, roll = W.hip.roll }
	local manner = M.FOLLOW.hold
	if aiming then toward(goal, W.aim, 1) manner = M.FOLLOW.aim end
	if feel.sprint and not reload then
		toward(goal, M.SPRINT[W.hold or "long"] or M.SPRINT.long, 1)
		manner = M.FOLLOW.sprint
		local by = W.run
		if by then goal.x, goal.y, goal.z = goal.x + by.x, goal.y + by.y, goal.z + by.z end
	end
	if feel.dive then toward(goal, M.DIVE, 1) end
	if feel.downed and not feel.dive then add(goal, M.DOWNED, 1) end
	if not reload and not feel.sprint then add(goal, M.WALL, (feel.wall or 0) * (aiming and 0.5 or 1)) end
	if feel.away then add(goal, M.AWAY, 1) manner = M.FOLLOW.away elseif w.away > 0.05 then manner = M.FOLLOW.raise end
	local at = {}
	for _, a in ipairs(AXES) do
		local s = st.follow[a]
		if not s then s = spring.new(goal[a]) st.follow[a] = s end
		at[a] = spring.step(s, goal[a], manner[1], manner[2], dt)
	end
	local aim = w.aim

	-- The reload, over the hold.
	local steps, kind = reloads.steps(W, reload and reload.fast)
	steps = W.steps or steps
	if reload then
		local t = clamp(reload.t, 0, 1)
		if not st.reloading or t < st.t - 0.5 or t < st.t and kind.stay then st.t = -1 end -- a new one
		for _, b in ipairs(steps.beats or {}) do
			if b[1] > st.t and b[1] <= t then M.beat(st, b[2], b[3], say) end
		end
		st.t, st.reloading, st.length, st.steps = t, true, reload.length or 2.5, steps
		st.linger = kind.stay and 0.14 or 0
	elseif st.reloading then
		-- A round at a time: the gun stays up until no other follows, then works its action.
		st.linger = (st.linger or 0) - dt
		if st.linger <= 0 or feel.away or strike then
			st.reloading = false
			if kind.stay and not feel.away and not strike then st.cycle = { t = kind.open and 0.45 or 0 } end
		end
	end
	local on = st.reloading and 1 or 0
	w.reload = kind.stay and ease(w.reload, on, 11, dt) or ease(w.reload, on, on == 1 and 40 or 12, dt)
	local part_out = {}
	local t = st.t
	if w.reload > 1e-3 then
		local used = st.steps or steps
		local k = reloads.track(used.tilt, t) * w.reload
		local show, view = kind.show or kind.over, kind.at
		local focus = kind.focus
		if type(focus) == "string" then focus = W.parts[focus] and W.parts[focus].at or { x = 0, y = 0.15, z = 0.02 } end
		local yaw, pitch, roll = show.yaw, show.pitch, show.roll
		if kind == reloads.KINDS.mag and W.out.x > 0.5 then
			-- A magazine at the right side is shown by leaning the other way.
			yaw, pitch, roll, view = 18, 8, -20, { x = 0.19, y = 0.60, z = -0.15 }
		elseif kind == reloads.KINDS.mag and W.out.z > 0.3 then
			yaw, pitch, roll, view = 14, -2, 12, { x = 0.10, y = 0.60, z = -0.15 }
		end
		local tip = used.tip and reloads.track(used.tip, t) or 0
		local R = pose.euler(yaw, pitch, roll)
		local p
		if kind.over then
			p, yaw, pitch, roll = pose.add(W.hip, show), W.hip.yaw + yaw, W.hip.pitch + pitch, W.hip.roll + roll
		else
			p = pose.sub(view, pose.rotate(R, focus))
		end
		p = { x = clamp(p.x, -0.14, 0.40), y = clamp(p.y, 0.24, 0.72) + (W.back or 0), z = clamp(p.z, -0.46, 0.02) }
		toward(at, { x = p.x, y = p.y, z = p.z, yaw = yaw, pitch = pitch + tip, roll = roll }, k)
		for name, fn in pairs(used.parts or {}) do
			if W.parts[name] then
				local o, r, pivot = fn(t, W)
				part_out[name] = { o = o, r = r, pivot = pivot }
			end
		end
	end

	-- Worked by hand after a shot, or after the last round went in.
	if feel.shots and feel.shots > 0 and W.cycle and not reload then st.cycle = { t = 0, wait = W.cycle == "hammer" and 0 or 0.10 } end
	local cycle_hand
	if st.cycle then
		local c = st.cycle
		if c.wait and c.wait > 0 then c.wait = c.wait - dt else
			local was = c.t
			local long = W.cycle == "bolt" and 0.62 or W.cycle == "pump" and 0.40 or 0.16
			c.t = c.t + dt / long
			local function at_beat(x, name, s) if was < x and c.t >= x then M.beat(st, name, s, say) end end
			if W.cycle == "pump" then
				local back = reloads.smooth(c.t / 0.40) - reloads.smooth((c.t - 0.52) / 0.30)
				part_out.pump = { o = { x = 0, y = -0.10 * back, z = 0 } }
				cycle_hand = { x = 0, y = -0.10 * back, z = 0 }
				at_beat(0.36, "pull", 1) at_beat(0.80, "snap", 1.1)
				at.pitch, at.roll = at.pitch + 3.5 * back, at.roll + 4 * back
			elseif W.cycle == "bolt" then
				local lift = reloads.smooth(c.t / 0.16) - reloads.smooth((c.t - 0.80) / 0.16)
				local back = reloads.smooth((c.t - 0.16) / 0.22) - reloads.smooth((c.t - 0.52) / 0.24)
				local b = W.parts.bolt
				part_out.bolt = { o = { x = 0, y = -0.11 * back, z = 0 }, r = { yaw = 0, pitch = 0, roll = -58 * lift }, pivot = b and { x = 0, y = b.at.y, z = b.at.z - 0.006 } }
				at_beat(0.14, "tap", 0.9) at_beat(0.36, "pull", 1) at_beat(0.74, "snap", 0.9) at_beat(0.95, "tap", 0.8)
				at.roll, at.pitch, at.yaw = at.roll - 13 * lift * (1 - 0.6 * aim), at.pitch + 2.5 * lift, at.yaw + 3 * lift * (1 - aim)
				st.bolt_hand = { lift = lift, back = back, reach = reloads.smooth(c.t / 0.14) - reloads.smooth((c.t - 0.90) / 0.10) }
			else
				local h = 1 - math.abs(clamp(c.t, 0, 1) * 2 - 1)
				part_out.hammer = { r = { yaw = 0, pitch = 24 * h, roll = 0 }, pivot = { x = 0, y = 0.02, z = 0.10 } }
				st.drum = (st.drum or 0) + 60 * (math.min(1, c.t) - was)
			end
			if c.t >= 1 then st.cycle, st.bolt_hand = nil, nil end
		end
	elseif kind.open and w.reload > 0.02 and W.parts.bolt then
		-- The bolt stays open while rounds go in.
		local b, k = W.parts.bolt, math.min(1, w.reload * 1.2)
		part_out.bolt = { o = { x = 0, y = -0.11 * k, z = 0 }, r = { yaw = 0, pitch = 0, roll = -58 * k }, pivot = { x = 0, y = b.at.y, z = b.at.z - 0.006 } }
	end
	if st.drum and W.parts.drum and not part_out.drum then part_out.drum = { r = { yaw = 0, pitch = 0, roll = st.drum % 360 }, pivot = W.parts.drum.at } end

	-- Steps: a figure of eight with each pair of steps, wider running, hardly there aiming.
	local pace = clamp((feel.speed or 0) / 4.5, 0, 1.3)
	st.pace = ease(st.pace or 0, pace, 9, dt)
	local ph = feel.step or 0
	local b = st.pace * bob_k * (1 - (1 - M.BOB.aim_keep) * aim) * (1 + (M.BOB.sprint - 1) * w.sprint) * (1 - w.away) * (1 - 0.6 * w.reload)
	if b > 1e-4 then
		local s, c = math.sin(ph), math.cos(ph)
		at.x = at.x + s * M.BOB.side * b
		at.z = at.z + (c * c - 0.5) * 2 * M.BOB.up * b
		at.y = at.y - math.abs(s) * 0.006 * b
		at.roll = at.roll + s * M.BOB.roll * b
		at.yaw = at.yaw - s * M.BOB.yaw * b
		at.pitch = at.pitch + math.sin(ph * 2 + 0.6) * M.BOB.pitch * b
	end
	-- The weight of moving: it leans into a side step and lags behind a start.
	local move, L = feel.move or { x = 0, y = 0 }, M.LEAN
	local lk = bob_k * (1 - 0.7 * aim)
	local lx = spring.step(st.lean.x, clamp(move.x, -6, 6), L.omega, L.zeta, dt)
	local ly = spring.step(st.lean.y, clamp(move.y, -6, 8), L.omega, L.zeta, dt)
	at.roll, at.x = at.roll + lx * L.roll * lk, at.x - lx * L.side * lk
	at.y, at.z = at.y - ly * L.back * lk, at.z - math.abs(ly) * L.down * lk

	-- Breath, when still.
	local still = (1 - clamp(st.pace * 2, 0, 1)) * (1 - (1 - M.BREATH.aim_keep) * aim) * math.min(1, bob_k)
	local br = math.sin(st.time * M.BREATH.rate)
	at.z = at.z + br * M.BREATH.up * still
	at.pitch = at.pitch + math.sin(st.time * M.BREATH.rate - 0.5) * M.BREATH.pitch * still

	-- Sway: behind the turn of the view, then past it.
	local S, turn = M.SWAY, feel.turn or {}
	local per = dt > 0 and 1 / dt or 0
	local heavy = (W.hold == "shoulder" or W.kick == "heavy") and 1.35 or W.hold == "short" and 0.8 or 1
	local ty, tp = clamp((turn.yaw or 0) * per, -720, 720), clamp((turn.pitch or 0) * per, -360, 360)
	local most = S.most * heavy
	local sy = spring.step(st.sway.yaw, clamp(-ty * S.turn * heavy, -most, most), S.omega / heavy, S.zeta, dt)
	local sp = spring.step(st.sway.pitch, clamp(-tp * S.turn * heavy, -most, most), S.omega / heavy, S.zeta, dt)
	local sk = sway_k * (1 - (1 - S.aim_keep) * aim)
	at.yaw, at.pitch = at.yaw + sy * sk, at.pitch + sp * sk
	at.x, at.z = at.x - sy * S.shift * sk, at.z + sp * S.shift * sk
	at.roll = at.roll - sy * S.roll * sk

	-- Shots.
	local K, kick = weapons.KICKS[W.kick] or weapons.KICKS.rifle, st.kick
	kick.omega, kick.zeta = K.rate, K.rest
	for _ = 1, math.min(feel.shots or 0, 3) do
		local function push(axis, size)
			local s = kick.at[axis]
			-- Shots on top of one another add less and less.
			local room = 1 - clamp(math.abs(s.x) / (math.abs(size) * M.RECOIL.most + 1e-6), 0, 0.85)
			spring.push(kick, axis, size * room)
		end
		push("y", -K.back) push("z", K.rise)
		push("pitch", K.up * (0.88 + 0.12 * wobble(st)))
		push("yaw", K.side * wobble(st)) push("roll", K.roll * (wobble(st) > 0 and 1 or -1) * 0.8)
		if say then say[#say + 1] = { shot = K } end
		for _, name in ipairs({ "slide", "bolt" }) do
			if W.parts[name] and W.cycle ~= "bolt" then st[name .. "_kick"] = 1 end
		end
	end
	if feel.firing and K.hum then
		local h = K.hum
		at.pitch = at.pitch + math.sin(st.time * 83) * 0.10 * h * recoil_k
		at.yaw = at.yaw + math.sin(st.time * 71 + 1) * 0.10 * h * recoil_k
		at.y = at.y - 0.010 * h * recoil_k + math.sin(st.time * 97) * 0.0009 * h * recoil_k
	end
	spring.step_set(kick, dt)
	spring.step_set(st.knock, dt)
	local turn_keep = 1 - (1 - M.RECOIL.aim_turn) * aim
	for _, a in ipairs(AXES) do
		local far = (a == "x" or a == "y" or a == "z")
		at[a] = at[a] + kick.at[a].x * recoil_k * (far and 1 or turn_keep) + st.knock.at[a].x * (1 - 0.35 * aim)
	end
	-- The slide and the bolt jump back with a shot.
	for _, name in ipairs({ "slide", "bolt" }) do
		local key = name .. "_kick"
		if st[key] and st[key] > 0.01 then
			st[key] = st[key] * math.exp(-26 * dt)
			if W.parts[name] and not part_out[name] then part_out[name] = { o = { x = 0, y = -(name == "slide" and 0.055 or 0.065) * st[key], z = 0 } } end
		end
	end

	local pos, rot = { x = at.x, y = at.y, z = at.z }, nil

	-- Blades and strikes.
	local out = { aim = aim }
	if W.blade or (strike and (strike.kind == "saber" or strike.kind == "knife")) then
		local name = W.blade or strike.kind
		local rest = melee.REST[name] or melee.REST.saber
		local dx, dy, dz = at.x - W.hip.x, at.y - W.hip.y, at.z - W.hip.z
		local held = { pos = { x = rest.pos.x + dx, y = rest.pos.y + dy, z = rest.pos.z + dz },
			rot = pose.mul(pose.euler((at.yaw - W.hip.yaw) * 0.5, at.pitch - W.hip.pitch, (at.roll - W.hip.roll) * 0.6), rest.rot) }
		if strike then
			if st.strike ~= strike.n then st.strike, st.from = strike.n, st.blade or held end
			held = melee.blade(name, strike.n, strike.t, st.from)
		end
		-- No jump between a cut and the hold.
		if st.blade then
			local k = share(strike and 60 or 16, dt)
			held = { pos = pose.lerp(st.blade.pos, held.pos, k), rot = pose.nlerp(st.blade.rot, held.rot, k) }
		end
		st.blade = held
		pos, rot = held.pos, held.rot
	elseif strike and strike.kind ~= "fist" then
		local p, r = melee.gun(strike.kind, strike.t)
		at.yaw, at.pitch, at.roll = at.yaw + r.yaw, at.pitch + r.pitch, at.roll + r.roll
		pos = pose.add(pos, p)
	end
	if strike then
		local hit = melee.HIT[strike.kind] or 0.3
		if (st.struck ~= strike.n) and strike.t >= hit then
			st.struck = strike.n
			M.beat(st, (strike.kind == "stock" or strike.kind == "shove") and "slam" or "snap", strike.kind == "knife" and 0.6 or 1, say)
		end
	else
		st.strike, st.struck = nil, nil
	end
	rot = rot or pose.euler(at.yaw, at.pitch, at.roll)
	out.pos, out.rot, out.euler = pos, rot, at
	if feel.fists then
		out.fists = melee.fists(strike and strike.arm, strike and strike.t, br * 0.004)
		for _, f in pairs(out.fists) do
			f.pos.x, f.pos.z = f.pos.x + (at.x - W.hip.x), f.pos.z + (at.z - W.hip.z)
			f.rot = pose.euler(f.rot.yaw, f.rot.pitch + (at.pitch - W.hip.pitch) * 0.5, f.rot.roll)
		end
	end

	if feel.throw then
		local f = melee.throw(feel.throw.arm, feel.throw.t, feel.throw.gone)
		out.throw = { arm = feel.throw.arm, pos = f.pos, rot = pose.euler(f.rot.yaw, f.rot.pitch, f.rot.roll) }
		if feel.throw.gone and not st.thrown then M.beat(st, "snap", 0.8, say) end
	end
	st.thrown = feel.throw and feel.throw.gone ~= nil

	-- The left hand: on its grip, or where the reload has it. It works in the weapon's axes, the pouch in the camera's.
	local grip = feel.grip or M.GRIPS[W.hold or "long"] or M.GRIPS.long
	local function wrist(place, turned)
		if place == "grip" then return { pos = grip.pos, rot = grip.rot } end
		local inv = pose.conj(rot)
		if place == "pouch" or type(place) == "table" and place.cam then
			local c = place == "pouch" and { x = -0.15, y = 0.30, z = -0.52 } or place.cam
			local q = M.PALMS[0].rot
			return { pos = pose.sub(pose.rotate(inv, pose.sub(c, pos)), pose.rotate(q, M.PALM)), rot = q }
		end
		local q = (M.PALMS[turned or 0] or M.PALMS[0]).rot
		return { pos = pose.sub(M.spot(W, place, turned), pose.rotate(q, M.PALM)), rot = q }
	end
	local left = wrist("grip")
	if cycle_hand then left = { pos = pose.add(left.pos, cycle_hand), rot = left.rot } end
	if W.blade then left = nil end
	if w.reload > 1e-3 and left then
		local used = st.steps or steps
		local a, c, ta, tc, k = reloads.hand_at(used, t)
		local pa, pc = wrist(a, ta), wrist(c, tc)
		local h = { pos = pose.lerp(pa.pos, pc.pos, k), rot = pose.nlerp(pa.rot, pc.rot, k) }
		-- A long way is not a straight one.
		local arc = math.min(0.05, pose.length(pose.sub(pa.pos, pc.pos)) * 0.12) * math.sin(k * math.pi)
		h.pos = { x = h.pos.x - arc, y = h.pos.y, z = h.pos.z }
		local keep = clamp(w.reload * 1.3, 0, 1)
		left = { pos = pose.lerp(left.pos, h.pos, keep), rot = pose.nlerp(left.rot, h.rot, keep) }
		-- The magazine goes with the hand, or falls.
		local m = W.parts.mag
		if m and used.holds then
			local palm = pose.add(left.pos, pose.rotate(left.rot, M.PALM))
			local off = pose.sub(palm, M.spot(W, "mag", 0))
			if t >= used.holds[1] and t <= used.holds[2] then
				local far = math.min(1, pose.length(off) / 0.16)
				part_out.mag = { o = off, r = { yaw = 0, pitch = -10 * far, roll = 12 * far * (W.out.x > 0.5 and -1 or 1) }, pivot = m.at }
			elseif used.drops and t > used.drops and t < used.holds[1] then
				local along, down = reloads.fall((t - used.drops) * (st.length or 2.5), used.kick_out)
				local sink = pose.rotate(pose.conj(rot), { x = 0, y = 0, z = -down })
				local spin = math.min(1, (t - used.drops) * (st.length or 2.5) / 0.4)
				part_out.mag = { o = pose.add(pose.scale(W.out, along), sink), r = { yaw = 10 * spin, pitch = -40 * spin, roll = 25 * spin }, pivot = m.at }
			end
		end
	end
	if left then
		out.left = { pos = pose.add(pos, pose.rotate(rot, left.pos)), rot = pose.mul(rot, left.rot) }
	end
	-- The right hand leaves the grip only for a bolt at the right side.
	if st.bolt_hand and W.parts.bolt then
		local h = st.bolt_hand
		out.right_off = h
	end

	out.parts = part_out
	return out, w
end

return M
