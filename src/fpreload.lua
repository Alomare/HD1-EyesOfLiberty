-- Reloads in first person, in plain numbers: where the gun tilts to, where the left hand goes, and how the moving parts of
-- the weapon move, by how far the reload is (0 to 1). A dozen kinds serve every weapon; src/fpweapons.lua says which
-- kind a weapon is and where its parts are.
--
-- A kind is a table:
--   show   { yaw, pitch, roll }: how the gun turns to show what is being worked on, in degrees
--   at     where in the view that place comes to ({ x, y, z } of the camera); the gun goes wherever that takes it
--   focus  the part worked on ("mag"), or a point of the gun
--   full, fast   the steps of a reload from empty, and with rounds left (full when nil):
--     tilt   { t, share, ... }: how much of `show` there is
--     hand   { { t, place, turn }, ... }: the left hand. A place is "grip" (where it holds the gun), "pouch" (the belt,
--            below the view), a part's name, { part, along } (that many metres out along the magazine's way) or a point
--     holds  { from, to }: while the magazine goes with the hand
--     drops  when the magazine falls out by itself
--     parts  { name = function(t, weapon) -> offset { x, y, z }, turn { yaw, pitch, roll }, pivot } }
--     beats  { { t, name, strength }, ... }: knocks on the gun and the camera (M.BEATS)
--   stay   each round is a reload of its own: the gun stays up between them
local M = {}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
M.smooth = smooth
-- Fast at first, slowing into place.
local function out3(x) x = 1 - clamp(x, 0, 1) return 1 - x * x * x end
-- Past the goal a little, then back.
local function past(x) x = clamp(x, 0, 1) - 1 return 1 + 2.4 * x * x * x + 1.4 * x * x end

-- A number at t from { t1, v1, t2, v2, ... }, eased between the steps.
local function track(keys, t, ease)
	if t <= keys[1] then return keys[2] end
	for i = 3, #keys, 2 do
		if t <= keys[i] then
			return keys[i - 1] + (keys[i + 1] - keys[i - 1]) * (ease or smooth)((t - keys[i - 2]) / (keys[i] - keys[i - 2]))
		end
	end
	return keys[#keys]
end
M.track = track

-- What each beat does to the gun (metres and degrees at their furthest) and to the camera (cam: 0 to 1).
M.BEATS = {
	tap = { z = -0.006, pitch = -1.2, roll = 1.5, cam = 0.10 },
	tug = { z = -0.014, pitch = -2.6, roll = 2.2, cam = 0.16 },
	drop = { z = 0.008, pitch = 1.8, roll = -1.5, cam = 0.08 },
	slam = { z = 0.024, y = 0.006, pitch = 4.2, roll = -3.4, cam = 0.38 },
	pull = { y = -0.022, pitch = 2.2, yaw = -1.4, cam = 0.16 },
	snap = { y = 0.020, z = -0.004, pitch = -2.8, roll = 1.6, cam = 0.24 },
	slap = { z = -0.020, pitch = -3.2, roll = 2.6, cam = 0.34 },
	shut = { z = 0.016, pitch = 5.5, yaw = 1.6, roll = -2.4, cam = 0.36 },
}

local function slide(back, from, to, shut, axis)
	return function(t)
		local d = t < to and out3((t - from) / (to - from)) or 1 - clamp((t - shut) / 0.018, 0, 1)
		return { x = 0, y = -(back or 0.06) * d, z = 0 }
	end
end

-- The steps of a magazine that the hand works on the bolt after. locked: a pistol's slide, back until it is let go.
local MAG_FULL = {
	tilt = { 0, 0, 0.13, 1, 0.66, 1, 0.74, 0.72, 0.86, 0.62, 1, 0 },
	hand = { { 0.03, "grip" }, { 0.13, { "mag", 0.03 } }, { 0.17, { "mag", 0.02 } }, { 0.34, "pouch" }, { 0.42, "pouch" }, { 0.55, { "mag", 0.15 } },
		{ 0.585, { "mag", 0.10 } }, { 0.615, "mag" }, { 0.66, { "mag", 0.07 } }, { 0.685, { "mag", 0.01 } }, { 0.78, "bolt", 1 }, { 0.84, { "bolt", back = 0.075 }, 1 },
		{ 0.865, { "bolt", back = 0.085, side = -0.05 }, 1 }, { 0.97, "grip" } },
	drops = 0.16, holds = { 0.38, 0.615 },
	parts = { bolt = slide(0.065, 0.785, 0.84, 0.855), slide = slide(0.05, -1, 0, 0.80) },
	beats = { { 0.03, "tap", 0.6 }, { 0.16, "drop", 1 }, { 0.615, "slam", 1 }, { 0.685, "slap", 0.6 }, { 0.835, "pull", 1 }, { 0.86, "snap", 1 } },
}
-- Nothing to work after: a second slap instead, and home sooner.
local MAG_PLAIN = {
	tilt = { 0, 0, 0.14, 1, 0.76, 1, 1, 0 },
	hand = { { 0.03, "grip" }, { 0.14, { "mag", 0.03 } }, { 0.18, { "mag", 0.02 } }, { 0.36, "pouch" }, { 0.46, "pouch" }, { 0.61, { "mag", 0.15 } },
		{ 0.645, { "mag", 0.10 } }, { 0.68, "mag" }, { 0.73, { "mag", 0.08 } }, { 0.76, { "mag", 0.01 } }, { 0.94, "grip" } },
	drops = 0.17, holds = { 0.41, 0.68 },
	parts = { slide = slide(0.05, -1, 0, 0.84) },
	beats = { { 0.03, "tap", 0.6 }, { 0.17, "drop", 1 }, { 0.68, "slam", 1 }, { 0.76, "slap", 0.7 }, { 0.84, "snap", 0.5 } },
}
-- Rounds left: one sweep.
local MAG_FAST = {
	tilt = { 0, 0, 0.18, 1, 0.70, 0.95, 1, 0 },
	hand = { { 0.0, "grip" }, { 0.16, { "mag", 0.08 } }, { 0.33, "pouch" }, { 0.38, "pouch" }, { 0.60, { "mag", 0.14 } }, { 0.70, "mag" }, { 0.76, "mag" }, { 0.96, "grip" } },
	drops = 0.12, holds = { 0.35, 0.70 },
	beats = { { 0.12, "drop", 0.8 }, { 0.70, "slam", 1 } },
}
-- Heavy or side magazines come out by hand.
local PULL_FULL = {
	tilt = { 0, 0, 0.13, 1, 0.70, 1, 0.80, 0.7, 0.88, 0.6, 1, 0 },
	hand = { { 0.03, "grip" }, { 0.16, "mag" }, { 0.21, "mag" }, { 0.25, { "mag", 0.05 } }, { 0.30, { "mag", 0.17 } }, { 0.41, "pouch" }, { 0.47, "pouch" }, { 0.61, { "mag", 0.17 } },
		{ 0.65, { "mag", 0.11 } }, { 0.685, "mag" }, { 0.73, { "mag", 0.06 } }, { 0.755, "mag" }, { 0.83, "bolt", 1 }, { 0.875, { "bolt", back = 0.075 }, 1 }, { 0.89, { "bolt", back = 0.08, side = -0.04 }, 1 }, { 0.98, "grip" } },
	holds = { 0.20, 0.685 },
	parts = { bolt = slide(0.065, 0.835, 0.875, 0.885), slide = slide(0.05, -1, 0, 0.86) },
	beats = { { 0.16, "tap", 1 }, { 0.245, "tug", 1 }, { 0.685, "slam", 1 }, { 0.755, "slap", 0.7 }, { 0.87, "pull", 0.9 }, { 0.89, "snap", 1 } },
}
local PULL_PLAIN = {
	tilt = { 0, 0, 0.14, 1, 0.80, 1, 1, 0 },
	hand = { { 0.03, "grip" }, { 0.17, "mag" }, { 0.22, "mag" }, { 0.26, { "mag", 0.05 } }, { 0.32, { "mag", 0.17 } }, { 0.43, "pouch" }, { 0.50, "pouch" }, { 0.64, { "mag", 0.17 } },
		{ 0.685, { "mag", 0.11 } }, { 0.72, "mag" }, { 0.77, { "mag", 0.06 } }, { 0.80, "mag" }, { 0.95, "grip" } },
	holds = { 0.21, 0.72 },
	beats = { { 0.17, "tap", 1 }, { 0.255, "tug", 1 }, { 0.72, "slam", 1 }, { 0.80, "slap", 0.7 } },
}

local function hinge(name, keys, ease)
	return function(t, w)
		local part = w.parts[name]
		return nil, { yaw = 0, pitch = track(keys, t, ease), roll = 0 }, part and part.hinge or part and { x = 0, y = part.at.y - part.size.y / 2, z = part.at.z - part.size.z / 2 }
	end
end

M.KINDS = {
	mag = { show = { yaw = 16, pitch = 17, roll = 34 }, at = { x = 0.03, y = 0.56, z = -0.185 }, focus = "mag",
		pick = function(w, fast)
			if fast and not w.pull then return MAG_FAST end
			local works = w.parts.bolt ~= nil
			if w.pull then return (works and not fast) and PULL_FULL or PULL_PLAIN end
			return works and MAG_FULL or MAG_PLAIN
		end },
	-- Radiators at the side: they spring out, the new ones go in with one push.
	battery = { show = { yaw = 18, pitch = 7, roll = -18 }, at = { x = 0.15, y = 0.62, z = -0.17 }, focus = "mag",
		full = {
			tilt = { 0, 0, 0.12, 1, 0.76, 1, 1, 0 },
			hand = { { 0.02, "grip" }, { 0.12, { "mag", 0.05 } }, { 0.16, { "mag", -0.01 } }, { 0.20, { "mag", 0.09 } }, { 0.36, "pouch" }, { 0.44, "pouch" }, { 0.60, { "mag", 0.16 } },
				{ 0.64, { "mag", 0.11 } }, { 0.675, "mag" }, { 0.74, { "mag", 0.08 } }, { 0.775, { "mag", -0.005 } }, { 0.94, "grip" } },
			drops = 0.175, kick_out = 1.5, holds = { 0.40, 0.675 },
			beats = { { 0.16, "tap", 1 }, { 0.18, "snap", 0.9 }, { 0.675, "slam", 1 }, { 0.775, "slap", 0.9 } },
		} },
	-- One shell after another through the gate under the receiver.
	shells = { show = { yaw = 14, pitch = 13, roll = 38 }, at = { x = 0.0, y = 0.46, z = -0.09 }, focus = { x = 0, y = 0.20, z = 0.03 }, stay = true, after = "pump",
		full = {
			tilt = { 0, 1, 1, 1 },
			hand = { { 0, { x = -0.015, y = 0.14, z = -0.02 } }, { 0.34, "pouch" }, { 0.44, "pouch" }, { 0.74, { x = -0.02, y = 0.10, z = -0.055 } }, { 0.90, { x = -0.015, y = 0.17, z = -0.015 } }, { 1, { x = -0.015, y = 0.14, z = -0.02 } } },
			beats = { { 0.88, "slam", 0.55 } },
		} },
	-- Rounds pressed down from above with the bolt open.
	clip = { show = { yaw = 12, pitch = 6, roll = -16 }, at = { x = 0.035, y = 0.48, z = -0.12 }, focus = { x = 0, y = 0.25, z = 0.16 }, stay = true, after = "bolt", open = true,
		full = {
			tilt = { 0, 1, 1, 1 },
			hand = { { 0, { x = -0.03, y = 0.25, z = 0.21 }, 2 }, { 0.36, { cam = { x = -0.20, y = 0.34, z = -0.34 } }, 1 }, { 0.72, { x = -0.03, y = 0.25, z = 0.25 }, 2 }, { 0.88, { x = -0.03, y = 0.25, z = 0.185 }, 2 }, { 1, { x = -0.03, y = 0.25, z = 0.21 }, 2 } },
			beats = { { 0.86, "slap", 0.55 } },
		} },
	-- The gun opens over its hinge, the empty rounds are thrown out, and a flick shuts it.
	revolver = { show = { yaw = 20, pitch = 14, roll = 20 }, at = { x = 0.0, y = 0.48, z = -0.10 }, focus = "drum",
		full = {
			tilt = { 0, 0, 0.12, 1, 0.74, 1, 1, 0 },
			tip = { 0, 0, 0.14, 0, 0.24, 30, 0.34, 30, 0.44, 0, 1, 0 },
			hand = { { 0.02, "grip" }, { 0.12, { x = -0.03, y = 0.40, z = 0.12 } }, { 0.19, { x = -0.03, y = 0.40, z = 0.02 } }, { 0.40, "pouch" }, { 0.46, "pouch" }, { 0.58, { x = -0.03, y = 0.02, z = 0.13 } },
				{ 0.635, { x = -0.03, y = 0.065, z = 0.13 } }, { 0.70, { x = -0.09, y = 0.02, z = 0.06 } }, { 0.90, "grip" } },
			parts = {
				barrel = function(t, w)
					local open = t < 0.70 and past((t - 0.13) / 0.10) or 1 - out3((t - 0.72) / 0.05)
					return nil, { yaw = 0, pitch = -46 * open, roll = 0 }, { x = 0, y = 0.20, z = 0.055 }
				end,
				ejector = function(t) return { x = 0, y = -0.055 * (out3((t - 0.24) / 0.03) - smooth((t - 0.33) / 0.05)), z = 0 } end,
				drum = function(t, w) return nil, { yaw = 0, pitch = 0, roll = 420 * out3((t - 0.76) / 0.20) }, w.parts.drum and w.parts.drum.at end,
			},
			beats = { { 0.15, "snap", 0.8 }, { 0.26, "tug", 1 }, { 0.635, "slam", 0.5 }, { 0.765, "shut", 1.2 } },
		} },
	["break"] = { show = { yaw = 20, pitch = -4, roll = 14 }, at = { x = 0.03, y = 0.50, z = -0.15 }, focus = { x = 0, y = 0.16, z = 0.11 },
		full = {
			tilt = { 0, 0, 0.12, 1, 0.76, 1, 1, 0 },
			tip = { 0, 0, 0.16, 0, 0.26, 20, 0.34, 20, 0.46, 0, 1, 0 },
			hand = { { 0.0, "grip" }, { 0.12, "grip" }, { 0.20, { x = -0.05, y = 0.30, z = -0.03 } }, { 0.38, "pouch" }, { 0.45, "pouch" }, { 0.60, { x = -0.02, y = 0.03, z = 0.17 } },
				{ 0.66, { x = -0.02, y = 0.10, z = 0.13 } }, { 0.72, { x = -0.05, y = 0.29, z = -0.02 } }, { 0.79, { x = -0.045, y = 0.30, z = 0.04 } }, { 0.92, "grip" } },
			parts = { barrel = function(t)
				local open = t < 0.72 and past((t - 0.13) / 0.11) or 1 - out3((t - 0.745) / 0.045)
				return nil, { yaw = 0, pitch = -40 * open, roll = 0 }, { x = 0, y = 0.17, z = 0.055 }
			end },
			beats = { { 0.15, "snap", 1 }, { 0.27, "tug", 0.8 }, { 0.655, "slam", 0.5 }, { 0.785, "shut", 1.2 } },
		} },
	-- The cover goes up, the box off, the new one on, the belt over, the cover down, the bolt back.
	belt = { show = { yaw = 14, pitch = 8, roll = 20 }, at = { x = 0.06, y = 0.62, z = -0.22 }, focus = { x = 0, y = 0.16, z = 0.12 },
		full = {
			tilt = { 0, 0, 0.07, 1, 0.84, 1, 0.91, 0.5, 1, 0 },
			hand = { { 0.01, "grip" }, { 0.07, { x = -0.05, y = -0.10, z = 0.20 }, 2 }, { 0.13, { x = -0.07, y = -0.03, z = 0.30 }, 2 }, { 0.20, "mag" }, { 0.235, "mag" }, { 0.26, { "mag", 0.05 } }, { 0.31, { "mag", 0.20 } }, { 0.38, "pouch" }, { 0.43, "pouch" },
				{ 0.53, { "mag", 0.20 } }, { 0.56, { "mag", 0.12 } }, { 0.58, "mag" }, { 0.60, "mag" }, { 0.65, { x = -0.08, y = 0.15, z = 0.20 }, 2 }, { 0.69, { x = 0.0, y = 0.15, z = 0.18 }, 2 }, { 0.74, { x = -0.05, y = -0.02, z = 0.30 }, 2 }, { 0.785, { x = -0.02, y = 0.0, z = 0.215 }, 2 },
				{ 0.82, { x = -0.02, y = 0.0, z = 0.225 }, 2 }, { 0.865, { x = 0.06, y = 0.20, z = 0.15 }, 2 }, { 0.90, { x = 0.06, y = 0.11, z = 0.15 }, 2 }, { 0.985, "grip" } },
			holds = { 0.235, 0.58 },
			parts = {
				cover = function(t, w)
					local c = w.parts.cover
					local up = t < 0.74 and past((t - 0.08) / 0.05) or 1 - out3((t - 0.75) / 0.035)
					return nil, { yaw = 0, pitch = -46 * up, roll = 0 }, { x = 0, y = c.at.y + c.size.y / 2 - 0.01, z = c.at.z - c.size.z / 2 }
				end,
				bolt = slide(0.08, 0.865, 0.90, 0.91),
			},
			beats = { { 0.085, "tap", 1 }, { 0.255, "tug", 1.1 }, { 0.58, "slam", 1 }, { 0.69, "tap", 0.7 }, { 0.783, "slap", 1.3 }, { 0.895, "pull", 1 }, { 0.912, "snap", 1.1 } },
		} },
	-- The front slides open and takes its grenades.
	drum = { show = { yaw = 18, pitch = 10, roll = 24 }, at = { x = 0.03, y = 0.58, z = -0.14 }, focus = { x = 0, y = 0.18, z = 0.13 },
		full = {
			tilt = { 0, 0, 0.10, 1, 0.82, 1, 1, 0 },
			hand = { { 0.01, "grip" }, { 0.10, { x = -0.10, y = 0.30, z = 0.10 } }, { 0.17, { x = -0.10, y = 0.41, z = 0.09 } }, { 0.27, "pouch" }, { 0.37, { x = -0.06, y = 0.16, z = 0.20 }, 1 }, { 0.41, { x = -0.05, y = 0.20, z = 0.18 }, 1 },
				{ 0.49, "pouch" }, { 0.58, { x = -0.06, y = 0.16, z = 0.20 }, 1 }, { 0.62, { x = -0.05, y = 0.20, z = 0.18 }, 1 }, { 0.71, { x = -0.10, y = 0.41, z = 0.09 } }, { 0.775, { x = -0.10, y = 0.28, z = 0.10 } }, { 0.93, "grip" } },
			parts = { drum = function(t)
				local open = t < 0.71 and out3((t - 0.11) / 0.06) or 1 - smooth((t - 0.715) / 0.055)
				return { x = 0, y = 0.12 * open, z = 0 }, { yaw = 0, pitch = -9 * open, roll = 0 }, { x = 0, y = 0.12, z = 0.02 }
			end },
			beats = { { 0.12, "pull", 0.9 }, { 0.17, "tap", 0.8 }, { 0.41, "slam", 0.45 }, { 0.62, "slam", 0.45 }, { 0.772, "shut", 1.2 } },
		} },
	-- The coil is turned and pushed home.
	coil = { show = { yaw = 9, pitch = 5, roll = 12 }, at = { x = 0.09, y = 0.66, z = -0.13 }, focus = "coil",
		full = {
			tilt = { 0, 0, 0.14, 1, 0.74, 1, 1, 0 },
			hand = { { 0.04, "grip" }, { 0.18, { x = -0.10, y = 0.30, z = 0.05 } }, { 0.34, { x = -0.10, y = 0.25, z = 0.04 } }, { 0.56, { x = -0.05, y = 0.25, z = 0.15 }, 1 }, { 0.68, { x = -0.05, y = 0.32, z = 0.15 }, 1 }, { 0.90, "grip" } },
			parts = { coil = function(t, w)
				local back = smooth((t - 0.20) / 0.14) - out3((t - 0.60) / 0.07)
				return { x = 0, y = -0.05 * back, z = 0 }, { yaw = 0, pitch = 0, roll = 120 * smooth((t - 0.34) / 0.22) }, w.parts.coil and w.parts.coil.at
			end },
			beats = { { 0.20, "tap", 0.8 }, { 0.33, "pull", 0.8 }, { 0.655, "snap", 1.2 } },
		} },
	lid = { show = { yaw = 14, pitch = 6, roll = 20 }, at = { x = 0.07, y = 0.58, z = -0.215 }, focus = "lid",
		full = {
			tilt = { 0, 0, 0.12, 1, 0.78, 1, 1, 0 },
			hand = { { 0.02, "grip" }, { 0.13, { x = -0.03, y = -0.04, z = 0.20 }, 2 }, { 0.21, { x = -0.05, y = 0.02, z = 0.27 }, 2 }, { 0.38, "pouch" }, { 0.45, "pouch" }, { 0.58, { x = -0.02, y = 0.06, z = 0.24 }, 2 }, { 0.63, { x = -0.02, y = 0.08, z = 0.19 }, 2 },
				{ 0.70, { x = -0.04, y = 0.02, z = 0.27 }, 2 }, { 0.755, { x = -0.01, y = 0.04, z = 0.205 }, 2 }, { 0.78, { x = -0.01, y = 0.04, z = 0.205 }, 2 }, { 0.95, "grip" } },
			parts = { lid = function(t, w)
				local l = w.parts.lid
				local up = t < 0.70 and past((t - 0.14) / 0.08) or 1 - out3((t - 0.71) / 0.045)
				return nil, { yaw = 0, pitch = -52 * up, roll = 0 }, l and { x = 0, y = l.at.y + l.size.y / 2, z = l.at.z - l.size.z / 2 }
			end },
			beats = { { 0.15, "tap", 1 }, { 0.63, "slam", 0.6 }, { 0.752, "slap", 1.2 } },
		} },
	-- A rocket goes in at the front.
	rocket = { show = { yaw = 17, pitch = -3, roll = 12 }, at = { x = 0.04, y = 0.72, z = -0.21 }, focus = { x = 0, y = 0.40, z = 0.14 },
		full = {
			tilt = { 0, 0, 0.10, 1, 0.82, 1, 1, 0 },
			hand = { { 0.01, "grip" }, { 0.12, { x = -0.08, y = 0.36, z = 0.10 } }, { 0.17, { x = -0.08, y = 0.34, z = 0.10 } }, { 0.30, "pouch" }, { 0.40, "pouch" }, { 0.54, { x = -0.04, y = 0.56, z = 0.08 } }, { 0.60, { x = -0.04, y = 0.53, z = 0.08 } },
				{ 0.66, { x = -0.05, y = 0.40, z = 0.08 } }, { 0.72, { x = -0.05, y = 0.47, z = 0.07 } }, { 0.765, { x = -0.05, y = 0.38, z = 0.08 } }, { 0.93, "grip" } },
			beats = { { 0.13, "tap", 1 }, { 0.60, "tap", 1 }, { 0.66, "slam", 0.8 }, { 0.765, "slam", 1.2 } },
		} },
	-- On the shoulder: what is worked on lies behind the view. The weapon sinks out of the way, and the hand and the knocks tell.
	shoulder = { over = { x = 0.02, y = 0.03, z = -0.045, yaw = 7, pitch = -5, roll = -11 },
		full = {
			tilt = { 0, 0, 0.10, 1, 0.82, 1, 1, 0 },
			hand = { { 0.02, "grip" }, { 0.12, { x = -0.10, y = 0.02, z = 0.20 } }, { 0.17, { x = -0.14, y = -0.12, z = 0.22 } }, { 0.30, "pouch" }, { 0.42, "pouch" }, { 0.55, { x = -0.15, y = 0.00, z = 0.16 } }, { 0.62, { x = -0.10, y = -0.10, z = 0.18 } },
				{ 0.70, { x = -0.14, y = 0.06, z = 0.14 } }, { 0.755, { x = -0.09, y = 0.08, z = 0.13 } }, { 0.92, "grip" } },
			beats = { { 0.13, "tap", 1.2 }, { 0.19, "tug", 1.4 }, { 0.62, "slam", 1.3 }, { 0.755, "slap", 1 } },
		} },
	-- No part of its own comes off: a hand at the receiver, a push, and the handle if there is one.
	rack = { show = { yaw = 14, pitch = 14, roll = 26 }, at = { x = 0.03, y = 0.48, z = -0.11 }, focus = { x = 0, y = 0.12, z = 0.02 },
		full = {
			tilt = { 0, 0, 0.13, 1, 0.68, 1, 0.78, 0.7, 0.88, 0.6, 1, 0 },
			hand = { { 0.03, "grip" }, { 0.15, { x = -0.02, y = 0.12, z = -0.05 } }, { 0.19, { x = -0.03, y = 0.10, z = -0.09 } }, { 0.36, "pouch" }, { 0.46, "pouch" }, { 0.60, { x = -0.03, y = 0.09, z = -0.13 } }, { 0.655, { x = -0.02, y = 0.12, z = -0.035 } },
				{ 0.70, { x = -0.02, y = 0.12, z = -0.04 } }, { 0.80, "bolt", 1 }, { 0.855, { "bolt", back = 0.07 }, 1 }, { 0.875, { "bolt", back = 0.075, side = -0.04 }, 1 }, { 0.97, "grip" } },
			parts = { bolt = slide(0.06, 0.805, 0.855, 0.87) },
			beats = { { 0.16, "tug", 0.8 }, { 0.655, "slam", 1 }, { 0.85, "pull", 0.9 }, { 0.873, "snap", 1 } },
		} },
}

-- The steps for a weapon's reload. fast: rounds were left.
function M.steps(w, fast)
	local kind = M.KINDS[w.reload] or M.KINDS.rack
	local steps = kind.pick and kind.pick(w, fast) or (fast and kind.fast) or kind.full
	return steps, kind
end

-- Where the left hand is between: answers the two places, the turns of the hand there and the share from one to the other.
function M.hand_at(steps, t)
	local h = steps.hand
	if t <= h[1][1] then return h[1][2], h[1][2], h[1][3] or 0, h[1][3] or 0, 0 end
	for i = 2, #h do
		if t <= h[i][1] then
			local a, b = h[i - 1], h[i]
			return a[2], b[2], a[3] or 0, b[3] or 0, smooth((t - a[1]) / (b[1] - a[1]))
		end
	end
	local l = h[#h]
	return l[2], l[2], l[3] or 0, l[3] or 0, 0
end

-- How far a magazine that fell t seconds ago is, along its way out and straight down.
function M.fall(t, push)
	t = math.max(0, t)
	return (push or 0.55) * t, 4.4 * t * t
end

return M
