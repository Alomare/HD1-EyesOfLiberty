-- Strikes in first person, in plain numbers, by how far the strike is (0 to 1). A gun strikes with its stock or its
-- bayonet and moves from its hold; a blade goes through cuts that follow one another; empty hands punch in turns.
--
-- A gun's keys: { t, x, y, z, yaw, pitch, roll } on top of the hold, metres and degrees in the axes of the camera.
-- A blade's: { t, hand x, y, z, where the blade points x, y, z, where its edge faces x, y, z }.
local pose = obsidian.module("src/pose")
local M = {}

local function smooth(x) x = math.max(0, math.min(1, x)) return x * x * (3 - 2 * x) end
local function rush(x) x = math.max(0, math.min(1, x)) return x * x * (1.6 - 0.6 * x) end -- slow away, fast into the hit
local function settle(x) x = 1 - math.max(0, math.min(1, x)) return 1 - x * x * x end

-- Seconds a strike takes to be seen, when the game's own is shorter; where in it the hit lands.
M.LENGTH = { stock = 0.46, shove = 0.46, bayonet = 0.44, saber = 0.46, knife = 0.34, fist = 0.33 }
M.HIT = { stock = 0.30, shove = 0.30, bayonet = 0.30, saber = 0.34, knife = 0.32, fist = 0.34 }

M.GUN = {
	stock = {
		{ 0, 0, 0, 0, 0, 0, 0 }, { 0.14, 0.05, -0.09, 0.02, -14, 9, 16, smooth }, { 0.30, -0.15, 0.20, 0.10, 58, 14, -30, rush },
		{ 0.42, -0.19, 0.18, 0.09, 66, 10, -35, settle }, { 1, 0, 0, 0, 0, 0, 0, smooth } },
	-- A launcher: too big to swing round in view.
	shove = {
		{ 0, 0, 0, 0, 0, 0, 0 }, { 0.15, 0.01, -0.12, -0.02, -3, 5, 6, smooth }, { 0.30, 0.09, 0.13, 0.06, 10, -2, -7, rush },
		{ 0.42, 0.09, 0.11, 0.05, 11, -1, -9, settle }, { 1, 0, 0, 0, 0, 0, 0, smooth } },
	bayonet = {
		{ 0, 0, 0, 0, 0, 0, 0 }, { 0.15, 0.03, -0.17, 0.03, -3, 3, 8, smooth }, { 0.30, -0.10, 0.30, 0.055, 4, 1.5, -12, rush },
		{ 0.42, -0.10, 0.27, 0.045, 4, 2.5, -14, settle }, { 1, 0, 0, 0, 0, 0, 0, smooth } },
}

M.REST = {
	saber = { 0.27, 0.50, -0.31, 0.30, 0.52, 0.80, -0.25, 0.83, -0.50 },
	knife = { 0.20, 0.40, -0.24, -0.35, 0.55, 0.76, -0.1, 0.8, -0.6 },
}
M.CUTS = {
	saber = {
		{ { 0.15, 0.36, 0.34, -0.02, 0.60, -0.30, 0.74, -0.45, 0.70, 0.55, smooth }, { 0.34, 0.12, 0.60, -0.10, -0.05, 0.97, 0.24, -0.93, -0.10, -0.35, rush },
			{ 0.48, -0.20, 0.48, -0.27, -0.88, 0.45, -0.15, -0.40, -0.88, -0.25, settle }, { 0.60, -0.22, 0.46, -0.28, -0.90, 0.40, -0.12, -0.35, -0.90, -0.25, smooth } },
		{ { 0.15, -0.26, 0.38, -0.20, -0.84, -0.15, 0.52, 0.30, 0.75, 0.55, smooth }, { 0.34, 0.06, 0.60, -0.13, 0.08, 0.98, 0.17, 0.95, -0.12, 0.28, rush },
			{ 0.48, 0.36, 0.44, -0.10, 0.84, 0.36, 0.40, 0.45, -0.85, 0.20, settle }, { 0.60, 0.37, 0.42, -0.10, 0.86, 0.32, 0.40, 0.42, -0.87, 0.20, smooth } },
		{ { 0.17, 0.13, 0.28, 0.12, 0.12, -0.55, 0.83, 0, 0.83, 0.55, smooth }, { 0.34, 0.04, 0.60, -0.04, -0.02, 0.93, 0.36, 0, 0.36, -0.93, rush },
			{ 0.48, 0.00, 0.56, -0.34, -0.06, 0.82, -0.57, 0, -0.57, -0.82, settle }, { 0.60, 0.00, 0.54, -0.35, -0.06, 0.80, -0.60, 0, -0.60, -0.80, smooth } },
	},
	knife = {
		{ { 0.13, 0.30, 0.28, -0.08, 0.35, 0.10, 0.93, -0.55, 0.80, 0.15, smooth }, { 0.32, 0.02, 0.52, -0.10, -0.35, 0.92, 0.20, -0.90, -0.38, -0.20, rush },
			{ 0.46, -0.20, 0.42, -0.20, -0.95, 0.28, -0.05, -0.28, -0.95, -0.10, settle } },
		{ { 0.13, -0.18, 0.28, -0.14, -0.90, 0.10, 0.42, 0.10, 0.98, 0.10, smooth }, { 0.32, 0.08, 0.52, -0.12, 0.25, 0.95, 0.15, 0.95, -0.27, 0.15, rush },
			{ 0.46, 0.32, 0.38, -0.12, 0.90, 0.35, 0.25, 0.35, -0.93, 0.05, settle } },
		{ { 0.15, 0.20, 0.24, -0.14, 0.05, 0.92, 0.38, 0, 0.38, -0.92, smooth }, { 0.32, 0.03, 0.66, -0.09, -0.08, 0.99, 0.10, 0, 0.10, -0.99, rush },
			{ 0.44, 0.03, 0.62, -0.10, -0.08, 0.99, 0.08, 0, 0.08, -0.99, settle } },
	},
}

-- A gun's pose over its hold at t.
function M.gun(kind, t)
	local keys = M.GUN[kind] or M.GUN.stock
	local a = keys[1]
	for i = 2, #keys do
		local b = keys[i]
		if t <= b[1] then
			local k = b[8]((t - a[1]) / (b[1] - a[1]))
			local function at(n) return a[n] + (b[n] - a[n]) * k end
			return { x = at(2), y = at(3), z = at(4) }, { yaw = at(5), pitch = at(6), roll = at(7) }
		end
		a = b
	end
	return { x = 0, y = 0, z = 0 }, { yaw = 0, pitch = 0, roll = 0 }
end

-- A hand at 2..4 with a blade along 5..7 and its edge to 8..10: { pos, rot }. The blade is the model's +z, its edge +y.
local function held(k, o)
	o = o or 0
	local z = pose.normalize({ x = k[4 + o], y = k[5 + o], z = k[6 + o] })
	local e = { x = k[7 + o], y = k[8 + o], z = k[9 + o] }
	local y = pose.normalize(pose.sub(e, pose.scale(z, pose.dot(e, z))), { x = 0, y = 1, z = 0 })
	return { pos = { x = k[1 + o], y = k[2 + o], z = k[3 + o] }, rot = pose.from_axes(pose.cross(y, z), y, z) }
end

for _, kind in pairs({ "saber", "knife" }) do
	M.REST[kind] = held(M.REST[kind])
	for _, cut in ipairs(M.CUTS[kind]) do
		for i, k in ipairs(cut) do local h = held(k, 1) cut[i] = { t = k[1], pos = h.pos, rot = h.rot, ease = k[11] } end
		cut[#cut + 1] = { t = 1, pos = M.REST[kind].pos, rot = M.REST[kind].rot, ease = smooth }
	end
end

-- The blade in the hand at t of cut n (1, 2, 3, 1...), starting from `from` (where it was when the cut began).
function M.blade(kind, n, t, from)
	local cuts = M.CUTS[kind] or M.CUTS.saber
	local cut = cuts[(n - 1) % #cuts + 1]
	local a = { t = 0, pos = (from or M.REST[kind] or M.REST.saber).pos, rot = (from or M.REST[kind] or M.REST.saber).rot }
	for _, b in ipairs(cut) do
		if t <= b.t then
			local k = b.ease((t - a.t) / (b.t - a.t))
			return { pos = pose.lerp(a.pos, b.pos, k), rot = pose.nlerp(a.rot, b.rot, k) }
		end
		a = b
	end
	return { pos = a.pos, rot = a.rot }
end

-- Empty hands: where each fist is, palms and all, as the grip of a gun held there would be. arm: "r" or "l", the one that strikes.
M.GUARD = { r = { x = 0.17, y = 0.40, z = -0.20 }, l = { x = -0.15, y = 0.44, z = -0.19 } }
function M.fists(arm, t, breath)
	local out = {}
	for side, g in pairs(M.GUARD) do
		local s = side == "r" and 1 or -1
		local p, r = { x = g.x, y = g.y, z = g.z + (breath or 0) }, { yaw = 12 * s, pitch = 22, roll = -14 * s }
		if t and arm then
			local wind = smooth(t / 0.14) * (1 - smooth((t - 0.14) / 0.12))
			local hit = t < 0.34 and rush((t - 0.13) / 0.21) or 1 - smooth((t - 0.42) / 0.5)
			hit = math.max(0, hit)
			if side == arm then
				p = { x = p.x + (-0.145 * s) * hit + 0.03 * s * wind, y = p.y + 0.30 * hit - 0.11 * wind, z = p.z + 0.12 * hit + 0.01 * wind }
				r = { yaw = r.yaw + 3 * s * hit, pitch = r.pitch - 20 * hit, roll = r.roll - 60 * s * hit }
			else
				p = { x = p.x + 0.03 * s * hit, y = p.y - 0.09 * hit, z = p.z - 0.03 * hit }
			end
		end
		out[side] = { pos = p, rot = r }
	end
	return out
end

-- A throw, as a fist's place: { pos, rot }. arm: the one that throws, t: seconds since it began, gone: seconds since it let go, or
-- nil. The hand comes up cocked beside the head and waits there, then whips past the middle of the view and drops away.
M.THROW = {
	low = { 0.26, 0.26, -0.55, 10, 10, -10 }, cocked = { 0.25, 0.37, -0.10, 16, 62, -24 },
	out = { 0.03, 0.62, -0.06, -8, -22, -40 }, over = { -0.06, 0.48, -0.60, -20, -60, -50 },
	raise = 0.20, whip = 0.11, drop = 0.26,
}
function M.throw(arm, t, gone)
	local T = M.THROW
	local a, b, k
	if gone and gone >= T.whip then a, b, k = T.out, T.over, smooth((gone - T.whip) / T.drop)
	elseif gone then a, b, k = T.cocked, T.out, rush(gone / T.whip)
	else a, b, k = T.low, T.cocked, settle(t / T.raise) end
	local s = arm == "l" and -1 or 1
	local function at(n) return a[n] + (b[n] - a[n]) * k end
	-- Cocked, the hand sways a little.
	local sway = gone and 0 or math.sin(t * 2.4) * 0.006 * smooth(t - 0.2)
	return { pos = { x = s * at(1), y = at(2), z = at(3) + sway }, rot = { yaw = s * at(4), pitch = at(5), roll = s * at(6) } }
end
function M.throw_over(gone) return gone ~= nil and gone > M.THROW.whip + M.THROW.drop end

return M
