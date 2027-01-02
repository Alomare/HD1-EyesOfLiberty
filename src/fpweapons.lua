-- The weapons as first person holds them: src/fpweapons_data.lua has those of the game. One a mod adds is looked up by, in this
-- order: its own description (first_person of its definition in Obsidian API's weapons, all of it optional), the
-- weapon of the game it is made from, and the plain hold of its slot.
--
-- A weapon:
--   hip      { x, y, z, yaw, pitch }: the grip from the camera, metres ahead and to the right, degrees
--   aim      { x, y, z }: the same, aiming: its sights in the middle of the view
--   scope    "tube" or "mil": aims through a scope, zoom times
--   reload   a kind of src/fpreload.lua. pull: the magazine comes out by hand
--   cycle    worked by hand after each shot: "pump", "bolt" or "hammer"
--   kick     a kind of M.KICKS
--   out      the way the magazine leaves, parts { name = { nodes, at, size } } in the axes of the weapon (x right, y along the barrel, z up)
--   run      { x, y, z }: moves the hold of a sprint; back: metres farther ahead a reload shows it. So each covers a like part of the view
--   hold     "shoulder" for launchers, "short" for sidearms held in two hands
--   blade    "saber" or "knife": the cuts of src/fpmelee.lua
local M = {}

M.DATA = obsidian.module("src/fpweapons_data")

-- A shot: metres back, degrees up, to a side and of roll, metres up; cam: of the camera, 0 to 1; lens: degrees the view opens.
-- rate: how fast it swings back, rest: how soon.
M.KICKS = {
	pistol = { back = 0.030, up = 5.5, side = 1.0, roll = 1.8, rise = 0.006, cam = 0.30, rate = 21, rest = 0.50 },
	magnum = { back = 0.050, up = 12, side = 1.6, roll = 3.0, rise = 0.016, cam = 0.70, rate = 15, rest = 0.52, lens = 1.2 },
	rifle = { back = 0.024, up = 1.7, side = 0.7, roll = 1.3, rise = 0.003, cam = 0.26, rate = 24, rest = 0.50 },
	smg = { back = 0.015, up = 1.1, side = 0.7, roll = 1.0, rise = 0.002, cam = 0.17, rate = 27, rest = 0.50 },
	heavy = { back = 0.022, up = 1.2, side = 0.9, roll = 1.6, rise = 0.003, cam = 0.30, rate = 23, rest = 0.45 },
	marksman = { back = 0.045, up = 4.2, side = 0.9, roll = 2.0, rise = 0.008, cam = 0.55, rate = 17, rest = 0.55, lens = 0.8 },
	sniper = { back = 0.075, up = 8.0, side = 1.2, roll = 3.0, rise = 0.014, cam = 0.90, rate = 13, rest = 0.60, lens = 1.6 },
	shotgun = { back = 0.070, up = 7.5, side = 1.5, roll = 3.2, rise = 0.012, cam = 0.85, rate = 14, rest = 0.56, lens = 1.6 },
	plasma = { back = 0.040, up = 3.8, side = 0.8, roll = 1.8, rise = 0.006, cam = 0.45, rate = 17, rest = 0.55 },
	arc = { back = 0.050, up = 4.5, side = 1.4, roll = 2.6, rise = 0.008, cam = 0.65, rate = 15, rest = 0.50, lens = 1.2 },
	rail = { back = 0.085, up = 7.0, side = 0.8, roll = 2.4, rise = 0.010, cam = 1.0, rate = 12, rest = 0.60, lens = 2.2 },
	launcher = { back = 0.070, up = 7.0, side = 1.0, roll = 2.4, rise = 0.010, cam = 0.75, rate = 13, rest = 0.58, lens = 1.2 },
	rocket = { back = 0.060, up = 5.0, side = 0.8, roll = 3.4, rise = 0.014, cam = 1.0, rate = 11, rest = 0.55, lens = 2.4 },
	cannon = { back = 0.050, up = 3.0, side = 0.9, roll = 2.0, rise = 0.006, cam = 0.60, rate = 17, rest = 0.50, lens = 0.8 },
	beam = { back = 0.004, up = 0.2, side = 0.2, roll = 0.3, rise = 0, cam = 0.05, rate = 24, rest = 0.6, hum = 0.35 },
	flame = { back = 0.005, up = 0.3, side = 0.3, roll = 0.5, rise = 0, cam = 0.06, rate = 20, rest = 0.5, hum = 0.8 },
	none = { back = 0, up = 0, side = 0, roll = 0, rise = 0, cam = 0, rate = 20, rest = 0.6 },
}

local function point(p) return p and { x = p.x or p[1] or 0, y = p.y or p[2] or 0, z = p.z or p[3] or 0 } end

local function read(path, raw)
	local hip, aim = raw.hip, raw.aim
	local w = { path = path, hip = { x = hip[1], y = hip[2], z = hip[3], yaw = hip[4] or 3, pitch = hip[5] or 1.5, roll = -4 },
		aim = { x = aim[1], y = aim[2], z = aim[3], yaw = 0, pitch = 0, roll = 0 },
		scope = raw.scope, zoom = raw.zoom, reload = raw.reload, cycle = raw.cycle, kick = raw.kick, pull = raw.pull, out = point(raw.out),
		length = raw.length, hold = raw.hold, back = raw.back, run = point(raw.run), parts = {} }
	for name, p in pairs(raw.parts or {}) do w.parts[name] = { nodes = p.nodes, at = point(p.at), size = point(p.size) } end
	return w
end

M.list = {}
for path, raw in pairs(M.DATA) do M.list[path] = read(path, raw) end
for _, n in ipairs({ "pistol_01", "revolver_01", "flamepistol_01", "plasmapistol_01" }) do M.list["equipment/wep_" .. n].hold = "short" end

-- The Saber is held as src/fpmelee.lua has it; its place here is only what the holds are measured from.
M.list["equipment/wep_saber_01"] = read("equipment/wep_saber_01", { hip = { 0.27, 0.50, -0.31 }, aim = { 0.27, 0.50, -0.31 }, reload = "rack", kick = "none", out = { 0, 0, -1 }, length = 0.3 })
M.list["equipment/wep_saber_01"].blade = "saber"

-- The plain holds: nothing comes off.
M.PLAIN = {
	rifle = read("rifle", { hip = { 0.2, 0.44, -0.28, 3.5, 2 }, aim = { 0, 0.42, -0.24 }, reload = "rack", kick = "rifle", out = { 0, -0.12, -0.99 }, length = 0.7 }),
	pistol = read("pistol", { hip = { 0.2, 0.39, -0.25, 3.5, 1.5 }, aim = { 0, 0.36, -0.2 }, reload = "rack", kick = "pistol", out = { 0, -0.3, -0.95 }, length = 0.45 }),
}
M.PLAIN.pistol.hold = "short"

local function number(v) return type(v) == "number" and v == v and math.abs(v) < 100 end

-- A mod's description laid over `base`. What doesn't read is left as the base has it.
function M.described(base, d, name)
	if type(d) ~= "table" then return base end
	local w = {}
	for k, v in pairs(base) do w[k] = v end
	w.path = name or base.path
	for _, k in ipairs({ "hip", "aim" }) do
		if type(d[k]) == "table" then
			local p = {}
			for i, axis in ipairs({ "x", "y", "z", "yaw", "pitch", "roll" }) do
				local v = d[k][axis]
				if v == nil then v = d[k][i] end
				p[axis] = number(v) and v or base[k][axis]
			end
			w[k] = p
		end
	end
	local reloads = obsidian.module("src/fpreload").KINDS
	if reloads[d.reload] then w.reload = d.reload end
	if M.KICKS[d.kick] then w.kick = d.kick end
	if d.cycle == "pump" or d.cycle == "bolt" or d.cycle == "hammer" then w.cycle = d.cycle elseif d.cycle == false then w.cycle = nil end
	if d.scope == "tube" or d.scope == "mil" then w.scope = d.scope elseif d.scope == false then w.scope = nil end
	if number(d.zoom) then w.zoom = math.max(1, math.min(12, d.zoom)) end
	if type(d.pull) == "boolean" then w.pull = d.pull end
	if d.hold == "shoulder" or d.hold == "short" or d.hold == "long" then w.hold = d.hold ~= "long" and d.hold or nil end
	if number(d.length) then w.length = d.length end
	if number(d.back) then w.back = math.max(0, math.min(0.3, d.back)) end
	if type(d.run) == "table" then
		local r = point(d.run)
		if number(r.x) and number(r.y) and number(r.z) then w.run = r end
	end
	if d.blade == "saber" or d.blade == "knife" then
		w.blade = d.blade
		local rest = obsidian.module("src/fpmelee").REST[d.blade].pos
		w.hip = { x = rest.x, y = rest.y, z = rest.z, yaw = base.hip.yaw, pitch = base.hip.pitch, roll = base.hip.roll }
	end
	if type(d.out) == "table" then
		local o = point(d.out)
		if number(o.x) and number(o.y) and number(o.z) then
			local l = math.sqrt(o.x * o.x + o.y * o.y + o.z * o.z)
			if l > 0.01 then w.out = { x = o.x / l, y = o.y / l, z = o.z / l } end
		end
	end
	if type(d.parts) == "table" then
		w.parts = {}
		for name_, p in pairs(d.parts) do
			if type(p) == "table" and type(p.nodes) == "table" and type(p.at) == "table" then
				w.parts[name_] = { nodes = p.nodes, at = point(p.at), size = point(p.size or { 0.04, 0.08, 0.15 }), hinge = point(p.hinge) }
			end
		end
	end
	-- Steps of its own, as those of src/fpreload.lua.
	if type(d.steps) == "table" and type(d.steps.hand) == "table" and type(d.steps.tilt) == "table" then w.steps = d.steps end
	return w
end

-- The weapon for a path of the game (or nil), whether it is a sidearm, and a mod's name and description of it.
function M.of(path, sidearm, name, described)
	local base = M.list[path] or (sidearm and M.PLAIN.pistol or M.PLAIN.rifle)
	if described == nil then return base end
	return M.described(base, described, name)
end

return M
