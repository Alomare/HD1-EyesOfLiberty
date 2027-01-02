-- What the camera itself does in first person, in plain numbers: the steps, the weight of moving, shots, the knocks of a
-- reload, a landing, and how far the view opens. Everything is small, and a shake never turns the view to a side: the shot goes
-- where the view points, so what moves it must come back by itself.
--
-- Two kinds of shake, as they feel different. A knock has a direction and springs back (a shot tips the view up). Trauma is a
-- store that shots, blows and landings fill and time empties; the shake is its square, so small knocks hardly show and big ones do
-- (Squirrel Eiserloh, "Math for Game Programmers: Juicing Your Cameras With Math", GDC 2016).
local spring = obsidian.module("src/spring")
local M = {}

M.LEVEL = { off = 0, weak = 0.5, medium = 1, strong = 1.6 }

-- Steps: metres up and to the side, degrees of roll and pitch, walking and at a full sprint.
M.WALK = { up = 0.011, side = 0.007, roll = 0.28, pitch = 0.22 }
M.RUN = { up = 0.026, side = 0.016, roll = 0.85, pitch = 0.60 }
M.STEPS = { 1.05, 0.34 }       -- steps a second: this many, and this many more for each metre a second
M.AIM_KEEP = 0.22              -- share of the steps left while aiming
M.LEAN = 0.16                  -- degrees of roll for each metre a second to a side
M.SPRINT_LENS = 4              -- degrees the view opens in a sprint
M.AIM_RATE = 15

M.KICK = { pitch = 1.25, roll = 0.55, back = 0.012 } -- a shot whose cam is 1
M.TRAUMA = { shot = 0.26, beat = 0.20, land = 0.38, hit = 0.30, fall = 1.7, most = 0.85 }
M.SHAKE = { roll = 2.4, pitch = 1.3, x = 0.012, z = 0.012, rate = 11 }
M.LAND = { down = 0.085, pitch = -3.2, from = 2.2, full = 6.5 } -- a fall of `from` metres a second is felt, `full` in full

M.BEAT = { -- which way each knock of a reload pushes the view, in degrees
	tap = { pitch = -0.5, roll = 0.8 }, tug = { pitch = -1.6, roll = 1.4 }, drop = { pitch = 0.6 }, slam = { pitch = 1.5, roll = -1.1 },
	pull = { pitch = 0.9, roll = -1.0 }, snap = { pitch = -1.1, roll = 0.8 }, slap = { pitch = -1.4, roll = 1.0 }, shut = { pitch = 1.5, roll = -0.9 },
}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function share(rate, dt) return 1 - math.exp(-rate * math.max(0, dt)) end

function M.new()
	return { phase = 0, pace = 0, trauma = 0, time = 0, lens = 0, seed = 7, fall = 0,
		kick = { pitch = spring.new(), roll = spring.new(), back = spring.new() },
		knock = { pitch = spring.new(), roll = spring.new(), down = spring.new() },
		lean = spring.new(), open = spring.new() }
end

local function throw(s, size, omega, zeta) s.v = s.v + spring.launch(size, omega, zeta) end

-- An uneven wave in [-1, 1] that doesn't repeat to the eye; `k` picks another one.
function M.noise(t, k)
	return (math.sin(t * 1.00 + k * 1.7) + 0.6 * math.sin(t * 2.31 + k * 4.1) + 0.35 * math.sin(t * 4.07 + k * 2.3)) / 1.95
end

function M.hurt(st, size) st.trauma = math.min(M.TRAUMA.most, st.trauma + size) end

-- A landing at `speed` metres a second down. Answers how hard it was, 0 to 1.
function M.land(st, speed, level)
	local k = clamp((speed - M.LAND.from) / (M.LAND.full - M.LAND.from), 0, 1)
	if speed < M.LAND.from then return 0 end
	k = 0.35 + 0.65 * k
	throw(st.knock.down, -M.LAND.down * k * level, 13, 0.55)
	throw(st.knock.pitch, M.LAND.pitch * k * level, 14, 0.5)
	M.hurt(st, M.TRAUMA.land * k)
	return k
end

-- One frame. f: dt, speed (metres a second over the ground), side (the part of it to the right), sprint and aim (0 to 1), rise
-- (metres a second up or down), loose (no steps: a dive, down, a jump), bob (strength), level (of the shakes), say (what the weapon
-- did, src/fpanim.lua; emptied).
-- Answers x, y, z (metres, in the axes of the view), pitch, roll (degrees), lens (degrees the view opens), and landed (0 to 1).
-- The phase of the steps stays in st.phase for the weapon: one turn of the circle is a step of each foot.
function M.step(st, f)
	local dt = clamp(f.dt or 0.016, 0, 0.1)
	local bob, level = f.bob or 1, f.level or 1
	local sprint, aim = clamp(f.sprint or 0, 0, 1), clamp(f.aim or 0, 0, 1)
	st.time = st.time + dt

	-- Steps.
	local speed = f.loose and 0 or math.min(f.speed or 0, 9)
	st.pace = st.pace + (clamp(speed / 3.2, 0, 1) - st.pace) * share(8, dt)
	local before = st.phase
	if speed > 0.25 then st.phase = (st.phase + dt * math.pi * (M.STEPS[1] + M.STEPS[2] * speed)) % (2 * math.pi) end
	local k = st.pace * bob * (1 - (1 - M.AIM_KEEP) * aim)
	local function amount(n) return (M.WALK[n] + (M.RUN[n] - M.WALK[n]) * sprint) * k end
	local s, c2 = math.sin(st.phase), math.cos(2 * st.phase)
	local out = { x = s * amount("side"), y = 0, z = c2 * amount("up"), roll = -s * amount("roll"), pitch = math.sin(2 * st.phase + 0.5) * amount("pitch"), landed = 0 }
	-- A foot comes down where the sine is at either end: felt when running.
	local foot = math.floor(st.phase / math.pi - 0.5) ~= math.floor(before / math.pi - 0.5)
	if foot and sprint > 0.5 and k > 0.3 then throw(st.knock.pitch, -0.28 * bob * sprint, 14, 0.5) end

	-- Moving to a side leans the view a little.
	local lean = spring.step(st.lean, clamp(f.side or 0, -6, 6) * M.LEAN * bob * (1 - 0.6 * aim), 9, 0.7, dt)
	out.roll = out.roll + lean

	-- Landing: falling fast, then not.
	local rise = f.rise or 0
	if rise < -1 then st.fall = math.max(st.fall, -rise)
	elseif st.fall > 0 and rise > -0.6 then
		out.landed = M.land(st, st.fall, level)
		st.fall = 0
	end

	-- What the weapon did.
	local say = f.say
	if say then
		for i = 1, #say do
			local b = say[i]
			if b.shot then
				local K = b.shot
				local cam = K.cam or 0
				local room = 1 - clamp(math.abs(st.kick.pitch.x) / (M.KICK.pitch * math.max(cam, 0.1) * 2.6), 0, 0.85)
				st.seed = (st.seed * 1103515245 + 12345) % 2147483648
				local side = st.seed / 2147483648 * 2 - 1
				throw(st.kick.pitch, M.KICK.pitch * cam * room * level, 19, 0.62)
				throw(st.kick.roll, M.KICK.roll * cam * side * level, 17, 0.45)
				throw(st.kick.back, M.KICK.back * cam * room * level, 20, 0.7)
				if K.lens then throw(st.open, K.lens * level, 15, 0.7) end
				M.hurt(st, M.TRAUMA.shot * cam)
			else
				local way, size = M.BEAT[b.name], (b.strength or 0) * level
				if way and size > 0 then
					if way.pitch then throw(st.knock.pitch, way.pitch * size, 14, 0.5) end
					if way.roll then throw(st.knock.roll, way.roll * size, 14, 0.5) end
					M.hurt(st, (b.hit and M.TRAUMA.hit or M.TRAUMA.beat) * size)
				end
			end
			say[i] = nil
		end
	end
	out.pitch = out.pitch + spring.step(st.kick.pitch, 0, 19, 0.62, dt) + spring.step(st.knock.pitch, 0, 14, 0.5, dt)
	out.roll = out.roll + spring.step(st.kick.roll, 0, 17, 0.45, dt) + spring.step(st.knock.roll, 0, 14, 0.5, dt)
	out.y = out.y - spring.step(st.kick.back, 0, 20, 0.7, dt)
	out.z = out.z + spring.step(st.knock.down, 0, 13, 0.55, dt)

	st.trauma = math.max(0, st.trauma - M.TRAUMA.fall * dt * (0.35 + st.trauma))
	local q = st.trauma * st.trauma * level * (1 - 0.35 * aim)
	if q > 1e-5 then
		local t = st.time * M.SHAKE.rate * 2
		out.roll = out.roll + M.SHAKE.roll * q * M.noise(t, 1)
		out.pitch = out.pitch + M.SHAKE.pitch * q * M.noise(t * 1.1, 2)
		out.x = out.x + M.SHAKE.x * q * M.noise(t * 0.9, 3)
		out.z = out.z + M.SHAKE.z * q * M.noise(t * 1.05, 4)
	end

	st.lens = st.lens + (M.SPRINT_LENS * sprint * math.min(1, bob) * st.pace - st.lens) * share(6, dt)
	out.lens = st.lens + spring.step(st.open, 0, 15, 0.7, dt)
	return out
end

return M
