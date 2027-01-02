-- The camera rig in plain numbers, with no engine calls, so tests can run it.
--
-- Angles are degrees, as Obsidian API's camera takes them: yaw turns about the up axis, 0 looks along
-- +y (the level's north) and grows turning left seen from above; pitch looks up when positive.
-- Positions and vectors are { x, y, z } tables in metres.
local M = {}

M.PITCH_MIN, M.PITCH_MAX = -65, 55
M.START_PITCH = -8        -- a new view looks a little down
M.FOOT_HEIGHT = 1.85       -- the point the camera turns about, above the feet
M.SHOULDER = 0.65          -- metres the camera sits to the side on foot
M.MECH_SHOULDER = 2.0      -- metres the camera sits to the side of a mech
M.MECH_SIDE_CLOSER = 2.0   -- metres a mech camera comes in when it sits to the side
M.VEHICLE_SIDE_DROP = 0.6  -- metres a vehicle camera comes down when it sits to the side instead of the middle
M.DIVE_DROP = 0.7          -- metres the pivot comes down during a dive, toward the Helldiver on the ground
M.AIM_DISTANCE = 0.5       -- share of the distance kept while the aim button is held
M.AIM_SHOULDER = 0.6       -- share of the shoulder offset kept while aiming: the camera comes in behind the head
M.SUPPORT_SIDE = 0.45      -- metres farther to the right while aiming a support weapon over the right shoulder:
                           -- the long weapons (the recoilless rifle, the Dum-Dum) fill the middle of the view
M.AIM_FOV = 1              -- share of the field of view kept while aiming: aiming doesn't zoom
M.MOUSE_RATE = 0.12        -- degrees per count of the mouse, at look speed 1
M.STICK_YAW, M.STICK_PITCH = 160, 110 -- degrees a second at full stick, at look speed 1
M.STICK_DEADZONE = 0.15
M.DIVE_IN, M.DIVE_OUT = 14, 5 -- how fast the camera comes down for a dive and goes back up after (ease rates)
M.DOWN_HEIGHT = M.FOOT_HEIGHT - M.DIVE_DROP -- the pivot's height while down and crawling: as low as in a dive
M.DOWN_BACK = 1           -- metres the camera backs away while down
M.DOWN_RATE = 5           -- how fast the camera goes down and comes back up (ease rate)
M.SWAP_RATE = 9            -- how fast the camera crosses to the other shoulder (ease rate)
M.SPRINT_RATE = 6          -- how fast the sprint fade and camera noise come and go (ease rate)
-- First person.
M.FP_HEIGHT = 1.65         -- metres above the feet when the head can't be found
M.FP_UP = 0.14             -- metres above the head node: the node sits low in the head, near the neck
M.FP_BUMP = 0.22           -- metres in front of the head along the ground, past the face
M.FP_DOWN_PUSH = 0.3       -- metres more in front while looking straight down, clear of the chest
M.FP_PITCH_MIN, M.FP_PITCH_MAX = -80, 80
M.FP_HEAD_RATE = 18        -- how fast the camera follows the head up and down (ease rate): steps don't jolt it
M.FP_TURN_START = 55       -- degrees the view may turn from the body, standing, before the body turns
M.FP_TURN_STOP = 4         -- degrees from the view where a turn of the body ends
M.FP_TURN_RATE = 9         -- how fast a standing body turns to the view (ease rate)
M.FP_MOVE_RATE = 14        -- how fast a moving body follows the view (ease rate)
M.MARGIN = 0.25            -- metres kept between the camera and a wall
M.MIN_LENGTH = 0.35        -- the closest the camera comes to the pivot
-- Pivot heights in a vehicle, by Obsidian API's vehicle kinds.
M.VEHICLE_HEIGHT = { exosuit = 4.7, apc = 4.1, tank = 4.3, bike = 3.2, turret = 3.4 }
M.VEHICLE_HEIGHT_DEFAULT = 3.9

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
M.clamp = clamp

function M.wrap(a)
	a = a % 360
	if a > 180 then a = a - 360 end
	return a
end

function M.forward(yaw, pitch)
	local y, p = math.rad(yaw), math.rad(pitch or 0)
	return { x = -math.sin(y) * math.cos(p), y = math.cos(y) * math.cos(p), z = math.sin(p) }
end

function M.right(yaw)
	local y = math.rad(yaw)
	return { x = math.cos(y), y = math.sin(y), z = 0 }
end

-- The camera's up for a view turned to yaw and pitch (degrees).
function M.up(yaw, pitch)
	local y, p = math.rad(yaw), math.rad(pitch or 0)
	return { x = math.sin(y) * math.sin(p), y = -math.cos(y) * math.sin(p), z = math.cos(p) }
end

function M.flat_forward(yaw)
	local y = math.rad(yaw)
	return { x = -math.sin(y), y = math.cos(y), z = 0 }
end

function M.add(p, v, s)
	s = s or 1
	return { x = p.x + v.x * s, y = p.y + v.y * s, z = p.z + v.z * s }
end

function M.sub(a, b) return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z } end

function M.dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end

function M.length(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end

function M.normalize(v)
	local l = M.length(v)
	if l < 1e-9 then return nil end
	return { x = v.x / l, y = v.y / l, z = v.z / l }
end

-- The yaw and pitch that look along a direction.
function M.yaw_of(dir) return math.deg(math.atan2(-dir.x, dir.y)) end

function M.pitch_of(dir)
	local d = M.normalize(dir)
	if not d then return 0 end
	return math.deg(math.asin(clamp(d.z, -1, 1)))
end

-- The game turns the movement keys and the stick by CameraManager.follow_spin (radians, about the
-- up axis), and W moves along the yaw this gives.
function M.spin_of(yaw) return math.rad(yaw) end

-- Turns a { x, y, z } table in place about the up axis by `angle` radians, as Quaternion(up, angle)
-- turns a vector. Leaves anything else alone.
function M.turn_flat(v, angle)
	if type(v) ~= "table" or type(v.x) ~= "number" or type(v.y) ~= "number" or angle == 0 then return v end
	local c, s = math.cos(angle), math.sin(angle)
	v.x, v.y = v.x * c - v.y * s, v.x * s + v.y * c
	return v
end

-- A share of the way from current to target this frame, the same at any frame rate: rate is how
-- many times e it closes per second.
function M.ease_share(rate, dt) return 1 - math.exp(-rate * math.max(0, dt)) end

function M.ease(current, target, rate, dt)
	return current + (target - current) * M.ease_share(rate, dt)
end

function M.ease_angle(current, target, rate, dt)
	return M.wrap(current + M.wrap(target - current) * M.ease_share(rate, dt))
end

-- The stick past the dead zone, from 0 to 1, keeping the sign, squared for fine aim near the middle.
function M.stick_curve(v)
	local a = math.abs(v)
	if a < M.STICK_DEADZONE then return 0 end
	local t = math.min((a - M.STICK_DEADZONE) / (1 - M.STICK_DEADZONE), 1)
	return (v < 0 and -1 or 1) * t * t
end

-- Turns a view by this frame's look input. mouse: counts moved { x right, y down the screen }.
-- stick: the right stick { x right, y up }. opts: speed (look speed), invert, zoom (share of the field
-- of view kept, so aiming turns slower), dt, pitch_min and pitch_max (degrees, the third-person ones
-- when left out), confused (the Helldiver is confused: left and right, up and down are the other way).
function M.look(view, mouse, stick, opts)
	local speed = (opts.speed or 1) * (opts.zoom or 1) * (opts.confused and -1 or 1)
	local flip = opts.invert and -1 or 1
	local yaw, pitch = view.yaw, view.pitch
	if mouse then
		yaw = yaw - (mouse.x or 0) * M.MOUSE_RATE * speed
		pitch = pitch - (mouse.y or 0) * M.MOUSE_RATE * speed * flip
	end
	if stick then
		local dt = opts.dt or 0
		yaw = yaw - M.stick_curve(stick.x or 0) * M.STICK_YAW * speed * dt
		pitch = pitch + M.stick_curve(stick.y or 0) * M.STICK_PITCH * speed * dt * flip
	end
	view.yaw = M.wrap(yaw)
	view.pitch = clamp(pitch, opts.pitch_min or M.PITCH_MIN, opts.pitch_max or M.PITCH_MAX)
	return view
end

-- Where the camera wants to be: behind the pivot along the view, and to the side by `side` metres
-- (positive to the right). Answers the position and the unit vector from the pivot to it, with the
-- full length.
function M.place(pivot, yaw, pitch, distance, side)
	local f, r = M.forward(yaw, pitch), M.right(yaw)
	local at = M.add(M.add(pivot, r, side or 0), f, -distance)
	local off = M.sub(at, pivot)
	local length = M.length(off)
	local dir = M.normalize(off) or { x = -f.x, y = -f.y, z = -f.z }
	return at, dir, length
end

-- The length the camera may have from the pivot when something is hit `hit` metres along the way
-- (nil for nothing), keeping MARGIN from the wall.
function M.pull_in(full, hit)
	if not hit then return full end
	return clamp(hit - M.MARGIN, math.min(M.MIN_LENGTH, full), full)
end

-- Eases the camera's length: in at once toward a wall, out slowly once it clears, so it never shows
-- the inside of a rock and doesn't pump in and out.
function M.follow_length(current, wanted, dt)
	if not current or wanted <= current then return wanted end
	return M.ease(current, wanted, 4, dt)
end

-- The pivot follows the target: across the ground it moves with the target each frame, so the
-- Helldiver stays put in the picture while walking and turning; only a step of more than CARRY_MAX
-- metres in one frame (the game putting the body somewhere else) eases in. An eased pivot trailed a
-- walking Helldiver by about 14 cm, along a path that bends with the view, so turning on the move made
-- the body swim sideways with every uneven step of the mouse, most at a low frame rate (probe
-- 2026-11-25: up to 0.6 degrees). Up and down it eases, so steps and landings don't jolt the view. A
-- jump of more than 15 m (a teleport, a respawn) snaps. The target of the frame is kept in the pivot
-- (tx, ty).
M.CARRY_MAX = 1.5
function M.follow_pivot(current, target, dt)
	if not current then return { x = target.x, y = target.y, z = target.z, tx = target.x, ty = target.y } end
	local dx, dy, dz = target.x - current.x, target.y - current.y, target.z - current.z
	if dx * dx + dy * dy + dz * dz > 225 then return { x = target.x, y = target.y, z = target.z, tx = target.x, ty = target.y } end
	local x, y = current.x, current.y
	if current.tx then
		local mx, my = target.x - current.tx, target.y - current.ty
		if mx * mx + my * my <= M.CARRY_MAX * M.CARRY_MAX then x, y = x + mx, y + my end
	end
	local s, sz = M.ease_share(22, dt), M.ease_share(12, dt)
	return { x = x + (target.x - x) * s, y = y + (target.y - y) * s, z = current.z + dz * sz, tx = target.x, ty = target.y }
end

-- First person: the camera follows the head across the ground at once and eases up and down, so the
-- bob of a step stays small.
function M.follow_head(current, head, dt)
	if not current then return { x = head.x, y = head.y, z = head.z } end
	local dz = head.z - current.z
	if math.abs(dz) > 1.5 or (head.x - current.x) ^ 2 + (head.y - current.y) ^ 2 > 225 then
		return { x = head.x, y = head.y, z = head.z }
	end
	return { x = head.x, y = head.y, z = current.z + dz * M.ease_share(M.FP_HEAD_RATE, dt) }
end

-- First person: the eye rides on the Helldiver's root, which the game moves evenly, and takes only slowly what the animation does
-- with the head: it swings with every step and every shot, and the camera has steps of its own (src/fpcam.lua). off: from the
-- root to the eye's place in the head so far, or nil; want: where the head is now. fast: the head goes down on purpose.
M.FP_OFF_RATE = { flat = 6, up = 9, fast = 20 }
function M.head_offset(off, want, dt, fast)
	if not off or math.abs(want.z - off.z) > 3 then return { x = want.x, y = want.y, z = want.z } end
	local r = M.FP_OFF_RATE
	local a, b = M.ease_share(fast and r.fast or r.flat, dt), M.ease_share(fast and r.fast or r.up, dt)
	return { x = off.x + (want.x - off.x) * a, y = off.y + (want.y - off.y) * a, z = off.z + (want.z - off.z) * b }
end

-- The field of view (degrees) that shows things `zoom` times as large as `fov` does.
function M.zoomed(fov, zoom)
	return math.deg(2 * math.atan(math.tan(math.rad(fov) / 2) / math.max(1, zoom or 1)))
end

-- First person: the eye for the head node at `head` and a view turned to yaw and pitch (degrees).
-- The bump runs along the ground, not along the view, so looking down moves the eye forward, out of
-- the body, instead of down into it. offset (the First person options): up, ahead and side (right)
-- in metres; FP_UP, FP_BUMP and 0 where left out. push: metres more ahead looking straight down
-- (FP_DOWN_PUSH when left out; 0 with the arms of src/viewmodel.lua, which hide the body).
function M.fp_eye(head, yaw, pitch, offset)
	offset = offset or {}
	local f, r = M.flat_forward(yaw), M.right(yaw)
	local down = math.max(0, -math.sin(math.rad(pitch or 0)))
	local ahead = (offset.ahead or M.FP_BUMP) + (offset.push or M.FP_DOWN_PUSH) * down
	local side = offset.side or 0
	return { x = head.x + f.x * ahead + r.x * side, y = head.y + f.y * ahead + r.y * side,
		z = head.z + (offset.up or M.FP_UP) }
end

-- First person: the way the body faces, for a view turned to view_yaw. Moving, the body follows the view,
-- so walking backwards steps back instead of turning round. Standing, the body stays put while the
-- view turns up to FP_TURN_START either way, then turns to the view until within FP_TURN_STOP.
-- Answers the new yaw and whether a standing turn is under way.
function M.fp_body(body, view_yaw, moving, dt, turning)
	if body == nil then return view_yaw, false end
	local off = M.wrap(view_yaw - body)
	if moving then return M.ease_angle(body, view_yaw, M.FP_MOVE_RATE, dt), false end
	if not turning and math.abs(off) > M.FP_TURN_START then turning = true end
	if turning then
		body = M.ease_angle(body, view_yaw, M.FP_TURN_RATE, dt)
		if math.abs(M.wrap(view_yaw - body)) <= M.FP_TURN_STOP then turning = false end
	end
	return body, turning
end

-- The camera's distance, field of view and side offset for this frame. opts: distance, fov (degrees),
-- side (1 right, -1 left, anything between while the shoulder swaps), shoulder (metres to the side on
-- foot, M.SHOULDER when left out), support (0 to 1, how far a support weapon in hand counts: over
-- the right shoulder, aiming moves the camera SUPPORT_SIDE farther out), aim (0 to 1, how far into the aim
-- zoom), dive (0 to 1, how far into a dive: the dive only lowers the pivot, see height), down (0 to 1,
-- how far into the downed camera), vehicle (the vehicle kind, nil on foot: in a
-- vehicle, side is -1 left, 0 middle, 1 right, or between while it moves).
function M.lens(opts)
	local aim = clamp(opts.aim or 0, 0, 1)
	local down = clamp(opts.down or 0, 0, 1)
	local distance = opts.distance * (1 + (M.AIM_DISTANCE - 1) * aim) + M.DOWN_BACK * down
	local fov = opts.fov * (1 + (M.AIM_FOV - 1) * aim)
	local side
	if opts.vehicle then
		local s = opts.side or 0
		if opts.vehicle == "exosuit" then
			side = s * M.MECH_SHOULDER
			-- Beside a mech the camera comes in, so the mech doesn't fill the side of the picture.
			distance = math.max(distance * 0.4, distance - M.MECH_SIDE_CLOSER * math.min(math.abs(s), 1))
		else
			side = s * M.SHOULDER * 1.5
		end
	else
		local s = opts.side or 1
		side = s * (opts.shoulder or M.SHOULDER) * (1 + (M.AIM_SHOULDER - 1) * aim)
		-- Only over the right shoulder (s > 0), eased with the swap so it never jumps.
		if s > 0 then side = side + M.SUPPORT_SIDE * aim * clamp(opts.support or 0, 0, 1) * clamp(s, 0, 1) end
	end
	return distance, fov, side
end

-- The pivot's height above the unit it follows. side: in a vehicle, how far the camera sits to the side
-- (0 middle, 1 fully to a side), which brings it down a little. dive: 0 to 1, how far into a dive.
-- down: 0 to 1, how far into the downed camera, which takes the pivot near the ground.
function M.height(kind, side, dive, down)
	if not kind then
		local h = M.FOOT_HEIGHT - M.DIVE_DROP * clamp(dive or 0, 0, 1)
		return h + (M.DOWN_HEIGHT - h) * clamp(down or 0, 0, 1)
	end
	local h = M.VEHICLE_HEIGHT[kind] or M.VEHICLE_HEIGHT_DEFAULT
	return h - M.VEHICLE_SIDE_DROP * clamp(math.abs(side or 0), 0, 1)
end

-- The next camera place in a vehicle when the swap key is pressed: left, middle, right, then left again.
function M.next_vehicle_side(side)
	if side < 0 then return 0 end
	if side == 0 then return 1 end
	return -1
end

-- Where a vehicle camera starts: a mech beside the on-foot shoulder, every other vehicle in the middle.
function M.vehicle_side(kind, shoulder)
	if kind == "exosuit" then return shoulder < 0 and -1 or 1 end
	return 0
end

-- The way a vehicle gun fires: level, along the gun's own heading (it turns slower than the view), so
-- a mech never shoots into the ground or the sky whatever the camera looks at. Answers nil when the
-- crosshair point is behind the gun or closer than 1.5 m along it.
function M.gun_dir(origin, point, forward)
	local fx, fy = forward.x, forward.y
	local fl = math.sqrt(fx * fx + fy * fy)
	if fl < 1e-6 then return nil end
	local dx, dy = point.x - origin.x, point.y - origin.y
	local along = (dx * fx + dy * fy) / fl
	if along < 1.5 then return nil end
	return { x = fx / fl, y = fy / fl, z = 0 }
end

-- The two tracks of a tank, left and right from -1 to 1, for one stick (x right, y up): up and down drives,
-- left and right turns, on the spot with nothing else held. Driving back, the tail goes where the stick
-- points, as the game steers its cars.
function M.tracks(x, y)
	local turn = x * clamp(1 + 8 * math.min(0, y + 0.3), -1, 1)
	return clamp(y + turn, -1, 1), clamp(y - turn, -1, 1)
end

-- How far along the camera's line the crosshair ray starts: past the pivot, so the Helldiver's own body
-- is never what the crosshair hits.
function M.ray_start(camera, forward, pivot)
	local past = M.dot(M.sub(pivot, camera), forward)
	return math.max(0, past) + 0.5
end

-- The way a shot goes from `origin` to the crosshair point. Answers nil when the point is closer than
-- 1.5 m or behind the shot's own forward, where the game's own aim is safer.
function M.shot_dir(origin, point, forward)
	local d = M.sub(point, origin)
	if M.length(d) < 1.5 then return nil end
	local n = M.normalize(d)
	if forward and M.dot(n, forward) < 0 then return nil end
	return n
end

-- Turns v by the turn that takes the unit vector `from` to the unit vector `to` (about the axis
-- across both), so a spread the game made around a level forward lies the same way around a pitched
-- one. Answers v as it was when the two are the same or opposite.
function M.turn_to(v, from, to)
	local c = clamp(M.dot(from, to), -1, 1)
	local k = { x = from.y * to.z - from.z * to.y, y = from.z * to.x - from.x * to.z, z = from.x * to.y - from.y * to.x }
	local s = M.length(k)
	if s < 1e-9 then return { x = v.x, y = v.y, z = v.z } end
	k = { x = k.x / s, y = k.y / s, z = k.z / s }
	-- Rodrigues: v cos + (k x v) sin + k (k . v)(1 - cos)
	local kv = { x = k.y * v.z - k.z * v.y, y = k.z * v.x - k.x * v.z, z = k.x * v.y - k.y * v.x }
	local d = M.dot(k, v) * (1 - c)
	return { x = v.x * c + kv.x * s + k.x * d, y = v.y * c + kv.y * s + k.y * d, z = v.z * c + kv.z * s + k.z * d }
end

-- Where a weapon's shot starts, as the game takes it: the root of `base` (the wielder, or a launcher's
-- own unit) plus ray_source_offset turned by the weapon's rotation (`rotate`, Quaternion.rotate bound to
-- it). Without an offset, 1 m above the root, where the arc weapons start.
function M.shot_origin(base, offset, rotate)
	if offset then
		local o = rotate(offset)
		return { x = base.x + o.x, y = base.y + o.y, z = base.z + o.z }
	end
	return { x = base.x, y = base.y, z = base.z + 1 }
end

-- The flat way from a unit to the crosshair point, for the game's aim input, or nil when the point is
-- right above or below.
function M.flat_dir(from, point)
	local d = { x = point.x - from.x, y = point.y - from.y, z = 0 }
	if d.x * d.x + d.y * d.y < 0.01 then return nil end
	return M.normalize(d)
end

return M
