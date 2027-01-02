-- First person arms: the pose math (src/pose.lua), the weapon motion (src/fpanim.lua) and the pure parts
-- of the rig (src/viewmodel.lua), the weapons, reloads and strikes, and the camera's own motion (src/fpcam.lua).
local function P() return obsidian.module("src/pose") end
local function A() return obsidian.module("src/fpanim") end
local function W() return obsidian.module("src/fpweapons") end
local function VM() return obsidian.module("src/viewmodel") end

local function vnear(got, want, what, tol)
	near(got.x, want.x, (what or "v") .. ".x", tol or 1e-6)
	near(got.y, want.y, (what or "v") .. ".y", tol or 1e-6)
	near(got.z, want.z, (what or "v") .. ".z", tol or 1e-6)
end

local function idle_feel(extra)
	local f = { dt = 1 / 60, weapon = W().list["equipment/wep_assaultrifle_01"] }
	for k, v in pairs(extra or {}) do f[k] = v end
	return f
end

local function settle(st, feel, frames)
	local out
	for _ = 1, frames or 240 do out = A().step(st, feel) end
	return out
end

return {
	{ "a fist bends a finger further the way it bends, and leaves a bent one alone", function()
		local p = P()
		local axis, rest = { x = 0, y = 1, z = 0 }, p.axis_angle({ x = 0, y = 0, z = 1 }, 0.4)
		local function bent(deg) return p.mul(rest, p.axis_angle(axis, math.rad(deg))) end
		local got, want = VM().curl(rest, bent(30), 80), bent(80)
		for _, k in ipairs({ "x", "y", "z", "w" }) do near(got[k], want[k], k, 1e-6) end
		local far = bent(95)
		eq(VM().curl(rest, far, 80), far, "already bent")
	end },
	{ "the place a weapon goes back to outlives the engine's own pose", function()
		local was, turns, at = rawget(_G, "Unit"), rawget(_G, "Quaternion"), { x = 0.1, y = 0.2, z = 0.3, w = 1 }
		rawset(_G, "Unit", { local_position = function() return at end, local_rotation = function() return at end })
		rawset(_G, "Quaternion", { to_elements = function(q) return q.x, q.y, q.z, q.w end })
		local ok, kept = pcall(VM().keep_pose, "gun")
		rawset(_G, "Unit", was) rawset(_G, "Quaternion", turns)
		eq(ok, true, tostring(kept))
		at.x, at.w = 0 / 0, 0 / 0 -- the next frame writes over it
		vnear(kept.pos, { x = 0.1, y = 0.2, z = 0.3 }, "place")
		near(kept.rot.w, 1, "turn")
	end },
	{ "a quarter turn about z takes x to y, and products turn right to left", function()
		local p = P()
		local q = p.axis_angle({ x = 0, y = 0, z = 1 }, math.pi / 2)
		vnear(p.rotate(q, { x = 1, y = 0, z = 0 }), { x = 0, y = 1, z = 0 }, "turned", 1e-9)
		local r = p.axis_angle({ x = 1, y = 0, z = 0 }, math.pi / 2)
		-- r first (y to z), then q (z stays z)
		vnear(p.rotate(p.mul(q, r), { x = 0, y = 1, z = 0 }), { x = 0, y = 0, z = 1 }, "composed", 1e-9)
		vnear(p.rotate(p.conj(q), p.rotate(q, { x = 0.3, y = -2, z = 5 })), { x = 0.3, y = -2, z = 5 }, "undone", 1e-9)
	end },
	{ "euler matches the camera: yaw about z, then pitch about the turned x", function()
		local p = P()
		local q = p.euler(90, 0, 0)
		vnear(p.rotate(q, { x = 0, y = 1, z = 0 }), { x = -1, y = 0, z = 0 }, "yaw 90 looks along -x", 1e-9)
		q = p.euler(0, 30, 0)
		local f = p.rotate(q, { x = 0, y = 1, z = 0 })
		near(f.z, math.sin(math.rad(30)), "pitch up", 1e-9)
		-- the same forward as src/rig.lua
		local rig = obsidian.module("src/rig")
		vnear(p.rotate(p.euler(37, -12, 0), { x = 0, y = 1, z = 0 }), rig.forward(37, -12), "rig forward", 1e-9)
	end },
	{ "align puts a local axis and hinge onto world ones", function()
		local p = P()
		local d_local, n_local = p.normalize({ x = 1, y = 0.2, z = 0 }), { x = 0, y = 0, z = 1 }
		local d, n = p.normalize({ x = 0.1, y = 0.4, z = -0.9 }), p.normalize({ x = 1, y = 0, z = 0.1 })
		local q = p.align(d_local, n_local, d, n)
		vnear(p.rotate(q, d_local), d, "axis", 1e-6)
		local got = p.rotate(q, n_local)
		near(p.dot(got, d), 0, "hinge square to the axis", 1e-6)
		near(p.dot(got, p.normalize(p.sub(n, p.scale(d, p.dot(n, d))))), 1, "hinge where asked", 1e-6)
	end },
	{ "two-bone IK reaches the wrist, keeps the bone lengths and bends toward the pole", function()
		local p = P()
		local s, w, pole = { x = 0, y = 0, z = 0 }, { x = 0.1, y = 0.4, z = -0.1 }, { x = 0.3, y = 0, z = -0.5 }
		local e, reached = p.two_bone(s, w, 0.26, 0.28, pole)
		vnear(reached, w, "wrist", 1e-9)
		near(p.length(p.sub(e, s)), 0.26, "upper arm", 1e-9)
		near(p.length(p.sub(reached, e)), 0.28, "forearm", 1e-9)
		local mid = p.lerp(s, w, 0.5)
		local toward = p.sub(pole, mid)
		near(p.dot(p.sub(e, mid), toward) > 0 and 1 or 0, 1, "elbow on the pole's side")
		-- out of reach: just short of straight, along the line
		local _, far = p.two_bone(s, { x = 0, y = 2, z = 0 }, 0.26, 0.28, pole)
		near(far.y, 0.539, "pulled in", 1e-9)
	end },
	{ "solve_arm gives bones that point where the IK put them", function()
		local p, vm = P(), VM()
		local arm = { a = 0.26, b = 0.28, d_up = { x = 1, y = 0, z = 0 }, d_fore = { x = 1, y = 0, z = 0 },
			n_up = { x = 0, y = 0, z = 1 }, n_fore = { x = 0, y = 0, z = 1 } }
		local s, w = { x = 0.18, y = -0.07, z = -0.21 }, { x = 0.18, y = 0.26, z = -0.2 }
		local sh, el, wr = vm.solve_arm(arm, s, w, p.IDENTITY, { x = 0.48, y = -0.2, z = -0.7 })
		vnear(p.add(sh.pos, p.scale(p.rotate(sh.rot, arm.d_up), arm.a)), el.pos, "upper arm ends at the elbow", 1e-6)
		vnear(p.add(el.pos, p.scale(p.rotate(el.rot, arm.d_fore), arm.b)), wr.pos, "forearm ends at the wrist", 1e-6)
		vnear(wr.pos, w, "wrist", 1e-6)
	end },
	{ "the character's own arms show in the busy states, never while it holds the weapon", function()
		local vm = VM()
		for _, s in ipairs({ "CharacterStateStratagems", "CharacterStateInteract", "CharacterStateCarry" }) do
			eq(vm.LIVE_STATES[s], true, s)
		end
		for s in pairs(vm.LIVE_STATES) do
			eq(vm.HOLD_STATES[s], nil, s .. " is no holding state")
			eq(vm.RELOAD_STATES[s], nil, s .. " is no reload")
		end
	end },
	{ "a weapon is looked up by its description, then its base, then its slot", function()
		local w = W()
		eq(w.of("equipment/wep_bolt_action_01").cycle, "bolt")
		eq(w.of("equipment/wep_new", true), w.PLAIN.pistol, "an unknown sidearm")
		eq(w.of(nil, false), w.PLAIN.rifle, "nothing known")
		eq(w.of("equipment/wep_saber_01").blade, "saber")
		local own = w.of("equipment/wep_pistol_01", true, "mine", { reload = "mag", kick = "smg", out = { 0, 0, -2 }, hip = { x = 0.3 }, zoom = 99, scope = "tube",
			parts = { mag = { nodes = { 6 }, at = { 0, 0.1, 0 } } } })
		eq(own.kick, "smg") eq(own.hip.x, 0.3) near(own.hip.y, w.list["equipment/wep_pistol_01"].hip.y) near(own.out.z, -1) eq(own.zoom, 12)
		eq(own.parts.slide, nil, "parts of its own replace those of the base") eq(own.parts.mag.nodes[1], 6)
		eq(w.list["equipment/wep_pistol_01"].kick, "pistol", "the base stays as it was")
		-- Nonsense leaves the base.
		local bad = w.of("equipment/wep_pistol_01", true, "mine", { reload = "no such", kick = 7, hip = "x", out = { 0, 0, 0 }, parts = { mag = 4 } })
		eq(bad.reload, "mag") eq(bad.kick, "pistol")
		eq(w.of("equipment/wep_saber_01", false, "k", { blade = "knife" }).blade, "knife")
	end },
	{ "standing still settles at the hip hold, aiming at the aim hold", function()
		local a = A()
		for path, weapon in pairs(W().list) do
			if not weapon.blade then
				local st = a.new()
				local out = settle(st, idle_feel({ weapon = weapon }))
				near(out.pos.x, weapon.hip.x, path .. " x", 0.003) near(out.pos.y, weapon.hip.y, path .. " y", 0.003) near(out.pos.z, weapon.hip.z, path .. " z", 0.006)
				eq(st.w.away < 0.01, true, "the weapon came up into view")
				out = settle(st, idle_feel({ weapon = weapon, aim = true }))
				near(out.pos.x, weapon.aim.x, path .. " aim x", 0.002) near(out.pos.z, weapon.aim.z, path .. " aim z", 0.004)
				eq(out.aim > 0.99, true, path .. " aimed")
			end
		end
	end },
	{ "a shot kicks the weapon back and up, and it springs home", function()
		local a = A()
		local st = a.new()
		local rest = settle(st, idle_feel())
		local low, up = rest.pos.y, rest.euler.pitch
		local pitch0, say = rest.euler.pitch, {}
		a.step(st, idle_feel({ shots = 1, say = say }))
		eq(say[1].shot ~= nil, true, "the camera hears of it")
		for _ = 1, 10 do local o = a.step(st, idle_feel()) low, up = math.min(low, o.pos.y), math.max(up, o.euler.pitch) end
		eq(low < rest.pos.y - 0.015, true, "back") eq(up > pitch0 + 1, true, "up")
		near(settle(st, idle_feel(), 120).pos.y, rest.pos.y, "home", 0.002)
		-- A long burst stays within reach.
		for i = 1, 300 do
			local o = a.step(st, idle_feel({ shots = i % 5 == 0 and 1 or 0 }))
			eq(o.euler.pitch < pitch0 + 9, true, "no climb without end")
		end
	end },
	{ "busy hands take the weapon out of view, a sprint carries it across", function()
		local a = A()
		local st = a.new()
		settle(st, idle_feel())
		eq(settle(st, idle_feel({ away = true }), 120).pos.z < -0.65, true, "below the view")
		eq(settle(st, idle_feel({ sprint = true, speed = 6 })).euler.yaw > 20, true, "carried across")
	end },
	{ "every weapon reloads through, moves no part to nowhere, and ends as it began", function()
		local a = A()
		local finite = function(v) return v == v and math.abs(v) < 20 end
		for path, weapon in pairs(W().list) do
			if not weapon.blade then
				for _, fast in ipairs({ false, true }) do
					local st = a.new()
					local rest = settle(st, idle_feel({ weapon = weapon }))
					local far = 0
					for i = 0, 120 do
						local o = a.step(st, idle_feel({ weapon = weapon, reload = { t = i / 120, fast = fast, length = 2 }, say = {} }))
						assert(finite(o.pos.x) and finite(o.pos.y) and finite(o.pos.z) and finite(o.left.pos.x), path .. " at " .. i)
						assert(o.pos.y > 0.15 and o.pos.y < 0.95, path .. ": in front of the eye, " .. o.pos.y)
						far = math.max(far, P().length(P().sub(o.left.pos, rest.left.pos)))
						for name, part in pairs(o.parts) do
							eq(weapon.parts[name] ~= nil, true, path .. " has a " .. name)
							assert(not part.o or finite(part.o.x) and finite(part.o.y) and finite(part.o.z), path .. " " .. name)
						end
					end
					assert(far > 0.1, path .. ": the left hand works")
					local back = settle(st, idle_feel({ weapon = weapon }))
					near(back.pos.z, rest.pos.z, path .. " back in place", 0.012)
					eq(next(back.parts), nil, path .. ": every part home")
				end
			end
		end
	end },
	{ "a pump and a bolt are worked after a shot, and the right hand goes to the bolt", function()
		local a = A()
		local function after(path)
			local st, weapon = a.new(), W().list[path]
			settle(st, idle_feel({ weapon = weapon }))
			a.step(st, idle_feel({ weapon = weapon, shots = 1 }))
			local moved, off = 0, 0
			for _ = 1, 90 do
				local o = a.step(st, idle_feel({ weapon = weapon }))
				local p = o.parts.pump or o.parts.bolt
				if p and p.o then moved = math.min(moved, p.o.y) end
				if o.right_off then off = math.max(off, o.right_off.reach) end
			end
			return moved, off
		end
		local moved, off = after("equipment/wep_shotgun_02")
		near(moved, -0.10, "pump", 0.02) eq(off, 0)
		moved, off = after("equipment/wep_bolt_action_01")
		near(moved, -0.11, "bolt", 0.02) assert(off > 0.95, "hand on it")
	end },
	{ "walking bobs the weapon, turning sways it, and the options scale both", function()
		local a = A()
		local function width(bob)
			local st = a.new()
			settle(st, idle_feel({ bob = bob }))
			local lo, hi = math.huge, -math.huge
			for i = 1, 180 do
				local x = a.step(st, idle_feel({ speed = 4, step = i * 0.12, bob = bob })).pos.x
				lo, hi = math.min(lo, x), math.max(hi, x)
			end
			return hi - lo
		end
		assert(width(1) > 0.01, "side to side") assert(width(0) < 1e-3, "none at 0") assert(width(2) > width(1) * 1.7, "twice at 2")
		local st = a.new()
		local rest = settle(st, idle_feel())
		local least = 0
		for _ = 1, 20 do least = math.min(least, a.step(st, idle_feel({ turn = { yaw = 3, pitch = 0 } })).euler.yaw - rest.euler.yaw) end
		assert(least < -1, "trails a turn to the left: " .. least)
	end },
	{ "strikes run through and come home, blades and fists too", function()
		local a = A()
		for _, kind in ipairs({ "stock", "shove", "bayonet" }) do
			local st = a.new()
			local rest = settle(st, idle_feel())
			local most = 0
			for i = 0, 30 do most = math.max(most, a.step(st, idle_feel({ strike = { kind = kind, t = i / 30, n = 1 } })).pos.y) end
			assert(most > rest.pos.y + 0.1, kind .. " goes ahead")
			near(settle(st, idle_feel()).pos.y, rest.pos.y, kind .. " home", 0.01)
		end
		for n = 1, 3 do
			local st, saber = a.new(), W().list["equipment/wep_saber_01"]
			local rest = settle(st, idle_feel({ weapon = saber }))
			for i = 0, 30 do a.step(st, idle_feel({ weapon = saber, strike = { kind = "saber", t = i / 30, n = n } })) end
			local back = settle(st, idle_feel({ weapon = saber }))
			near(back.pos.x, rest.pos.x, "cut " .. n, 0.01) eq(back.left, nil, "one hand")
		end
		local f = obsidian.module("src/fpmelee").fists
		assert(f("r", 0.33).r.pos.y > f().r.pos.y + 0.2, "the right fist goes out")
		assert(f("l", 0.33).l.pos.y > f().l.pos.y + 0.2, "the left one in its turn")
	end },
	{ "a throw comes up, waits, whips out after the game lets go and ends by itself", function()
		local vm, melee = VM(), obsidian.module("src/fpmelee")
		vm.release()
		eq(vm.throw_of(false, false, "r", 0.1), nil)
		local T = vm.throw_of(true, false, "l", 0.1)
		for _ = 1, 20 do T = vm.throw_of(true, false, "l", 0.1) end
		eq(T.gone, nil, "waits") eq(T.arm, "l")
		local cocked = melee.throw("l", T.t, T.gone).pos
		assert(cocked.x < -0.1, "on its side")
		T = vm.throw_of(true, true, "l", 0.016)
		eq(T.gone, 0)
		T = vm.throw_of(false, false, "l", melee.THROW.whip) -- the game's state is over
		assert(melee.throw("l", T.t, T.gone).pos.y > cocked.y + 0.2, "ahead")
		for _ = 1, 20 do T = vm.throw_of(false, false, "l", 0.05) end
		eq(T, nil, "over")
		-- Let go without a word of it.
		vm.throw_of(true, false, "r", 0.1)
		eq(vm.throw_of(false, false, "r", 0.1).gone, 0)
		vm.release()
	end },
	{ "a strike is counted once, runs in turns and starts over after a pause", function()
		local vm = VM()
		vm.release()
		eq(vm.strike_of("stock", false, 0, 0.016), nil)
		local s = vm.strike_of("stock", true, 0.33, 0.016)
		eq(s.n, 1) eq(s.t, 0)
		s = vm.strike_of("stock", true, 0.20, 0.1)
		eq(s.n, 1, "the same one") assert(s.t > 0.1)
		s = vm.strike_of("stock", true, 0.33, 0.1)
		eq(s.n, 2, "the game's clock went back up: another")
		for _ = 1, 20 do s = vm.strike_of("stock", false, 0, 0.05) end
		eq(s, nil, "over")
		-- Fists: the game's state lasts as long as punches follow.
		vm.release()
		eq(vm.strike_of("fist", true, nil, 0.016).arm, "r")
		local arms = {}
		for _ = 1, 45 do arms[#arms + 1] = vm.strike_of("fist", true, nil, 0.016).arm end
		eq(arms[#arms] ~= "r" or arms[25] ~= "r", true, "in turns")
		vm.release()
	end },
	{ "parts turn about their pivot under a parent that is off the weapon's own place, and go back", function()
		local p, vm = P(), VM()
		local r = { at = { x = 0, y = 0.5, z = 0.1 }, turn = p.IDENTITY, ppos = { x = 0, y = 0.2, z = 0 }, prot = p.axis_angle({ x = 0, y = 0, z = 1 }, 0.7) }
		local lp, lq = vm.part_pose(r)
		local back = p.compose(r.ppos, r.prot, lp, lq)
		vnear(back, r.at, "at rest", 1e-9)
		lp, lq = vm.part_pose(r, { x = 0, y = -0.1, z = 0 }, p.euler(0, 90, 0), { x = 0, y = 0.4, z = 0.1 })
		vnear((p.compose(r.ppos, r.prot, lp, lq)), { x = 0, y = 0.3, z = 0.2 }, "up about the pivot, then back", 1e-9)
	end },
	{ "another field of view or size keeps the place of the weapon on the screen", function()
		local vm = VM()
		local at = { x = 0.2, y = 0.45, z = -0.3 }
		local function spot(q, fov) local k = math.tan(math.rad(fov) / 2) return q.x / (q.y * k), q.z / (q.y * k) end
		local x0, z0 = spot(at, 62)
		for _, fov in ipairs({ 45, 80, 100 }) do
			for _, size in ipairs({ 0.7, 1, 1.3 }) do
				local x, z = spot(vm.fit(at, fov, size, 0), fov)
				near(x, x0, "x", 1e-9) near(z, z0, "z", 1e-9)
			end
		end
		near(vm.fit(at, 62, 1.3, 1).z, at.z, "aimed: the sights stay in the middle", 1e-9)
		assert(vm.fit(at, 62, 1.3, 0).y < at.y, "larger is nearer")
	end },
	{ "the weapon turns to where the shots go, a little", function()
		local vm = VM()
		local yaw, pitch = vm.swing({ crosshair = { x = 1060, y = 540 }, centre = { x = 960, y = 540 } }, 1080, 62)
		near(yaw, -math.deg(math.atan(100 * 2 * math.tan(math.rad(31)) / 1080)), "to the right", 1e-9) near(pitch, 0, "level", 1e-9)
		eq((vm.swing({ crosshair = { x = -5000, y = 540 }, centre = { x = 960, y = 540 } }, 1080, 62)), vm.SWING, "not past reason")
		eq((vm.swing({}, 1080, 62)), 0)
	end },
	{ "the left fist is the right one in a mirror", function()
		local p, vm, f = P(), VM(), obsidian.module("src/fpmelee").fists()
		f.r.rot = p.euler(f.r.rot.yaw, f.r.rot.pitch, f.r.rot.roll)
		local rp, rq, lp, lq = vm.fist_wrists({ r = f.r, l = { pos = { x = -f.r.pos.x, y = f.r.pos.y, z = f.r.pos.z }, rot = vm.flip(f.r.rot) } })
		near(lp.x, -rp.x, "x", 1e-9) near(lp.y, rp.y, "y", 1e-9) near(lp.z, rp.z, "z", 1e-9)
		local a, b = p.rotate(rq, { x = 0, y = 0, z = 1 }), p.rotate(lq, { x = 0, y = 0, z = 1 })
		near(a.x, -b.x, "turn", 1e-9) near(a.y, b.y, "turn", 1e-9)
	end },
	{ "the camera steps, kicks with a shot, lands, and comes to rest", function()
		local c = obsidian.module("src/fpcam")
		local st = c.new()
		local o = c.step(st, { dt = 0.016 })
		near(o.pitch, 0) near(o.roll, 0) near(o.z, 0)
		local lo, hi = 0, 0
		for _ = 1, 120 do o = c.step(st, { dt = 0.016, speed = 6.5, sprint = 1 }) lo, hi = math.min(lo, o.z), math.max(hi, o.z) end
		assert(hi - lo > 0.02 and hi - lo < 0.08, "a running step: " .. hi - lo) assert(o.lens > 2, "opens up")
		for _ = 1, 120 do o = c.step(st, { dt = 0.016, speed = 6.5, sprint = 1, bob = 0 }) end
		near(o.z, 0, "none at 0", 1e-3)
		st = c.new()
		local function shot(level)
			local most, say = 0, { { shot = W().KICKS.shotgun } }
			for i = 1, 12 do most = math.max(most, c.step(st, { dt = 0.016, level = level, say = say }).pitch) end
			eq(#say, 0, "taken in")
			for _ = 1, 200 do o = c.step(st, { dt = 0.016 }) end
			near(o.pitch, 0, "at rest", 1e-3) near(o.roll, 0, "at rest", 1e-3)
			return most
		end
		assert(shot(1) > 0.6, "up") eq(shot(0) < 1e-6, true, "off")
		c.step(st, { dt = 0.016, rise = -5 })
		o = c.step(st, { dt = 0.016, rise = 0 })
		assert(o.landed > 0.4, "a landing")
		local low = 0
		for _ = 1, 20 do low = math.min(low, c.step(st, { dt = 0.016 }).z) end
		assert(low < -0.03, "knees: " .. low)
	end },
	{ "the scope covers the view around the circle, its marks at the crosshair", function()
		local s = obsidian.module("src/fpscope")
		for _, kind in ipairs({ "tube", "mil" }) do
			local left, right, dot = math.huge, -math.huge, nil
			s.draw(function(sprite, x, y, w, h)
				if sprite == "eol_dot" then dot = { x + w / 2, y + h / 2 } end
				if sprite ~= "eol_dot" and h > 1000 then left, right = math.min(left, x), math.max(right, x + w) end
			end, kind, 1, 0, 0, 1920, 1080, { x = 980, y = 530 })
			eq(left <= 0 and right >= 1920, true, "edge to edge")
			near(dot[1], 980) near(dot[2], 530)
		end
	end },
}
