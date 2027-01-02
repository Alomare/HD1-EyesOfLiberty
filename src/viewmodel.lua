-- First person arms: a rig of the mod's own in front of the camera, holding the player's own weapon.
--
-- The game draws a Helldiver as body part units (body, helmet, cape...) skinned bone by bone onto the
-- character's skeleton (CustomizationComponent, UnitAux.skin_item). The arms here are one more copy of
-- the player's body unit, spawned unlinked, so its bones take whatever pose the mod gives them:
--   - the torso, legs and head shrink to a point behind the camera (hips and spine1 scaled to nothing,
--     the shoulders scaled back up), so only the arms show, and only the suit mesh (mesh 1; 0 is the
--     waist piece, 2 the armour plates). The root stays full size, ahead of and below the camera: the
--     engine culls the mesh by a box round the root, which must stay in view
--   - the shoulders sit at fixed points of the camera, and two-bone IK brings the hands to the weapon
--   - the fingers copy the character's own fingers, which the game animates round the grip, until they have been seen
--     holding the weapon; then they stay. The left hand of a sidearm and bare fists mirror the right one
--   - the weapon is the real one, moved from the character's hand to the right hand of the rig, so the
--     muzzle flash, the laser sight and the weapon's own animation show in view. The shots still leave
--     from the character, as the game aims them; other players see nothing of this
--   - its moving parts (magazine, bolt, cover...) are nodes of the weapon, moved and put back where they were. A weapon a
--     mod draws with a model of its own has them on that model
--   - throwing, calling stratagems, using things, reviving and carrying: the arms blend over to the
--     character's own arms, as the game animates them, moved from its head to the camera. A grenade or
--     stratagem ball in either hand moves into the rig's hand the way the weapon does
-- src/fpanim.lua moves the weapon and the hands. The character itself is hidden mesh by mesh while the rig shows, and
-- everything is given back as it was.
local pose = obsidian.module("src/pose")
local fpanim = obsidian.module("src/fpanim")
local fpweapons = obsidian.module("src/fpweapons")
local fpmelee = obsidian.module("src/fpmelee")

local M = {}

local function g(name) return rawget(_G, name) end

M.COLLAPSE = 1e-4          -- the scale that shrinks the torso, legs and head to a point
M.BEHIND = 0.35            -- metres behind the camera where they shrink to
M.ROOT = { ahead = 0.3, down = 1.3 } -- where the root sits from the camera, along the ground and down
M.SHOULDER = { side = 0.18, down = 0.21, back = 0.07 } -- the shoulders, from the camera
M.REACH = 0.3              -- metres a shoulder may move toward a hand out of reach, as a shoulder blade does
M.POLE = { side = 0.30, down = 0.55, back = 0.15 }    -- where the elbows point, from each shoulder
M.SHOW_MESH = 1            -- the suit
M.FREE_HAND = { x = -0.32, y = -0.05, z = -0.75 } -- where a left hand with nothing to hold goes, out of view
M.LENS = 62                -- degrees of the field of view the holds are made for: another one moves the weapon nearer or away, so
                           -- it takes up as much of the screen
M.SWING = 7                -- degrees the weapon turns at most to where its shots go (the crosshair of Weapon ergonomics)
M.LEARN = 0.2              -- seconds of holding a weapon after which the grip stays as it is
M.LEARN_BLADE = 0.7        -- and a blade: the move that draws it goes on into the hold
M.WALL = { far = 0.55, near = 0.10, every = 5 } -- metres past the muzzle where a wall starts to push the weapon back; frames between looks
M.FIST = { 78, 95, 60 }     -- degrees each joint of a finger bends at least in a fist, from the knuckle out
M.PAUSE = 1.5              -- seconds after which a run of strikes starts over
M.RELINK = 0.06            -- metres off where the weapon should be before it is taken back from the game
M.RECHECK = 60             -- frames between looks for new body part meshes to hide
M.PARTS = { "helmet", "body", "cape", "heavy_armor", "boots", "holstered", "backpack" }
M.HINGE_FRAMES = 20        -- bent-arm frames averaged for each elbow's hinge

-- The states where the weapon goes out of view: the hands are busy with something else.
M.AWAY_STATES = {
	CharacterStateSwitchWeapon = true, CharacterStateDownedSwitchWeapon = true, CharacterStateStratagems = true,
	CharacterStateStratagemsThrow = true, CharacterStateDownedStratagems = true, CharacterStateDownedStratagemsThrow = true,
	CharacterStateThrow = true, CharacterStateDownedThrow = true, CharacterStateInteract = true,
	CharacterStateInteractObjective = true, CharacterStateRevive = true, CharacterStateCarry = true, CharacterStateMap = true,
	CharacterStateKnockedDown = true,
	CharacterStateDownedKnockedDown = true, CharacterStateDownedGetUp = true, CharacterStateSeated = true,
	CharacterStateExtract = true, CharacterStateTeleport = true, CharacterStateDialogue = true, CharacterStateSleep = true,
	CharacterStateJump = true,
}
M.RELOAD_STATES = { CharacterStateReload = true, CharacterStateDownedReload = true }
M.MELEE_STATES = { CharacterStateMelee = true, CharacterStateDownedMelee = true }
-- The states the character's own arms show in, with the game's animation.
M.LIVE_STATES = {
	CharacterStateStratagems = true, CharacterStateDownedStratagems = true,
	CharacterStateInteract = true, CharacterStateInteractObjective = true, CharacterStateRevive = true, CharacterStateCarry = true,
}
-- A throw has a motion of its own (src/fpmelee.lua): the game's lifts the elbow into the view.
M.THROW_STATES = {
	CharacterStateThrow = true, CharacterStateDownedThrow = true, CharacterStateStratagemsThrow = true, CharacterStateDownedStratagemsThrow = true,
}
M.LIVE_RATE = 10           -- how fast the arms go over to the character's and back (ease rate)
M.LIVE_OFFSET = { x = 0.05, y = 0.16, z = 0.07 } -- where the character's head lands, from the camera
M.LIVE_TILT = 14            -- degrees the character's arms tilt up, into view
-- The states where the character holds the weapon as it should be held: its left hand is learnt there.
M.HOLD_STATES = {
	CharacterStateIdle = true, CharacterStateWalk = true, CharacterStateAim = true, CharacterStateAimWalk = true,
	CharacterStateFire = true, CharacterStateAimFire = true, CharacterStateWalkFire = true, CharacterStateAimWalkFire = true,
	CharacterStateDownedIdle = true, CharacterStateDownedAim = true, CharacterStateDownedAimFire = true,
}
-- The rig goes away in these: the camera is elsewhere, or there is no body to hold anything.
M.OFF_STATES = { CharacterStateDead = true, CharacterStateCutscene = true }

local rig = nil       -- the arms: { unit, world, path, node = {}, fingers = {}, arm = { l = {}, r = {} } }
local held = nil      -- the weapon taken from the character
local items = {}      -- other things taken from its hands: unit -> { side, rel_pos, rel_rot, saved, ... }
local live = { w = 0 } -- how far the arms are the character's own
local hidden = {}     -- unit -> { [mesh] = shown before }
local seen = { avatar = nil, frame = -1000 }
local anim = fpanim.new()
local last = { rounds = nil, weapon = nil, reload = nil, melee = nil, yaw = nil, pitch = nil }
local strike = nil         -- the strike under way: { kind, t, n, arm, length, at }
local fingers = {}         -- a weapon's path -> { left = bool, [bone] = rotation } as learnt
local wall = { near = 0, wait = 0 }
local frame, clock = 0, 0
M.why = nil           -- why the rig is off, for the log

-- Engine values to plain tables and back ----------------------------------------------------------

local function vec(v) return { x = v.x, y = v.y, z = v.z } end
local function quat(q)
	local x, y, z, w = g("Quaternion").to_elements(q)
	return { x = x, y = y, z = z, w = w }
end
local function V(p) return g("Vector3")(p.x, p.y, p.z) end
local function Qe(q) return g("Quaternion").from_elements(q.x, q.y, q.z, q.w) end
local function matrix(p, q) return g("Matrix4x4").from_quaternion_position(Qe(q), V(p)) end
-- A unit's place under its parent, as numbers: a pose of the engine is good for one frame only.
function M.keep_pose(unit)
	local U = g("Unit")
	return { pos = vec(U.local_position(unit, 0)), rot = quat(U.local_rotation(unit, 0)) }
end
local function put_back(unit, kept) g("Unit").set_local_pose(unit, 0, matrix(kept.pos, kept.rot)) end

local function world_of_node(unit, node)
	local U = g("Unit")
	return vec(U.world_position(unit, node)), quat(U.world_rotation(unit, node))
end

-- The body part meshes of the character, hidden while the rig shows -------------------------------

-- A unit given back as it was, and forgotten: the weapon in hand, which the rig shows.
local function unhide(u)
	local kept = hidden[u]
	if not kept then return end
	hidden[u] = nil
	local U = g("Unit")
	pcall(function()
		if U.alive(u) then
			for i, was in pairs(kept) do if was then U.set_mesh_visibility(u, i, true) end end
		end
	end)
end

local function hide_parts(api, avatar, keep)
	for u in pairs(keep) do unhide(u) end
	local world = api and api.world
	if not (world and world.part_units) then return end
	if seen.avatar == avatar and frame - seen.frame < M.RECHECK then return end
	seen.avatar, seen.frame = avatar, frame
	local U = g("Unit")
	for _, kind in ipairs(M.PARTS) do
		local ok, units = pcall(world.part_units, avatar, kind)
		for _, u in ipairs(ok and units or {}) do
			if not keep[u] then
				local kept = hidden[u]
				if not kept then kept = {} hidden[u] = kept end
				local n = U.num_meshes(u)
				for i = 0, n - 1 do
					if kept[i] == nil then
						kept[i] = U.mesh_visibility(u, i) and true or false
						U.set_mesh_visibility(u, i, false)
					end
				end
			end
		end
	end
end

-- The game leaves the sight of the Laser sight perk where it was when the weapon in hand has no place for it: on the gun on the
-- back, or in the air, in view.
local function hide_sights(env, avatar, now)
	local sights = env.aim_module and env.aim_module.sights
	if not sights or next(sights) == nil then return end
	local U = g("Unit")
	local ok, inv = pcall(g("EntityAux").state_master, avatar, "inventory")
	local weapon = ok and type(inv) == "table" and inv.current_weapon or nil
	for ctx, at in pairs(sights) do
		local u = ctx.laser_sight_unit
		if now - at > 30 or not (u and U.alive(u)) then sights[ctx] = nil
		else
			local on = weapon and U.alive(weapon) and U.has_node(weapon, "j_attach1") and (weapon ~= inv.support_weapon or ctx.allow_support_weapon)
				and (not ctx.specific_weapon_unit or ctx.specific_weapon_unit == weapon)
			if on then unhide(u)
			elseif not hidden[u] then
				local kept = {}
				hidden[u] = kept
				for i = 0, U.num_meshes(u) - 1 do
					kept[i] = U.mesh_visibility(u, i) and true or false
					U.set_mesh_visibility(u, i, false)
				end
			end
		end
	end
end

local function show_parts()
	local U = g("Unit")
	for u, kept in pairs(hidden) do
		pcall(function()
			if U.alive(u) then
				for i, was in pairs(kept) do if was then U.set_mesh_visibility(u, i, true) end end
			end
		end)
	end
	hidden = {}
	seen.avatar, seen.frame = nil, -1000
end

-- The weapon ------------------------------------------------------------------------------------------

-- The weapon in the character's hand as Obsidian API lists it (unit, component, slot, info), or nil.
function M.wielded(api, avatar)
	local ok, inv = pcall(g("EntityAux").state_master, avatar, "inventory")
	local unit = ok and type(inv) == "table" and inv.current_weapon or nil
	if unit == nil or not g("Unit").alive(unit) then return nil end
	if held and held.unit == unit then return held end
	local gear = api and api.gear
	if gear and gear.weapons_of then
		local got, list = pcall(gear.weapons_of, avatar)
		for _, w in ipairs(got and type(list) == "table" and list or {}) do if w.unit == unit then return w end end
	end
	-- A blade fires nothing, so the list leaves it out.
	return { unit = unit, slot = unit == inv.sidearm_weapon and "sidearm_weapon" or nil }
end

-- How first person holds a weapon unit (src/fpweapons.lua), and the unit its parts are on.
function M.describe(api, w)
	local U = g("Unit")
	local ok, path = pcall(U.get_data, w.unit, "unit_path")
	path = ok and type(path) == "string" and path or nil
	local sidearm = w.slot == "sidearm_weapon" or (type(w.info) == "table" and type(w.info.attributes) == "table" and w.info.attributes.sidearm) or false
	local weapons = api and api.weapons
	local name, own, body
	if weapons and weapons.of then
		pcall(function()
			name = weapons.of(w.unit)
			if not name then return end
			local def = weapons.get(name)
			own = def and def.first_person
			body = weapons.model_of(w.unit)
			-- Drawn with another weapon of the game, and nothing said: held as that one.
			if own == nil and def and fpweapons.list[def.model] then path = def.model end
		end)
	end
	return fpweapons.of(path, sidearm and true or false, name, own), body or w.unit, name or path or "?"
end

-- Moving parts ------------------------------------------------------------------------------------------

-- Each node as it rests: its own pose, and that of its parent in the axes of the weapon.
local function rest_of(h, n)
	local r = h.rest[n]
	if r ~= nil then return r end
	local U = g("Unit")
	r = false
	pcall(function()
		if n >= U.num_scene_graph_items(h.body) then return end
		local lp, lq = vec(U.local_position(h.body, n)), quat(U.local_rotation(h.body, n))
		local rp, rq = world_of_node(h.body, 0)
		local np, nq = pose.relative(rp, rq, world_of_node(h.body, n))
		local pq = pose.mul(nq, pose.conj(lq))
		r = { pos = lp, rot = lq, at = np, turn = nq, ppos = pose.sub(np, pose.rotate(pq, lp)), prot = pq }
	end)
	h.rest[n] = r
	return r
end

-- Where a node goes for a part moved by o and turned by q about c, all in the axes of the weapon: its pose under its parent.
function M.part_pose(r, o, q, c)
	local at, turn = r.at, r.turn
	if q then
		c = c or at
		at, turn = pose.add(c, pose.rotate(q, pose.sub(at, c))), pose.mul(q, turn)
	end
	if o then at = pose.add(at, o) end
	return pose.relative(r.ppos, r.prot, at, turn)
end

local function put_part(h, n, r, p, q)
	local U = g("Unit")
	U.set_local_position(h.body, n, V(p))
	if q then U.set_local_rotation(h.body, n, Qe(q)) end
end

local function rest_parts(h, keep)
	for n in pairs(h.moved) do
		if not (keep and keep[n]) then
			local r = h.rest[n]
			if r then put_part(h, n, r, r.pos, r.rot) end
			h.moved[n] = nil
		end
	end
end

local function move_parts(h, parts)
	if next(parts) == nil and next(h.moved) == nil then return end
	if not g("Unit").alive(h.body) then return end
	local now = {}
	for name, move in pairs(parts) do
		local part = h.weapon.parts[name]
		for _, n in ipairs(part and part.nodes or {}) do
			local r = rest_of(h, n)
			if r then
				now[n] = true
				h.moved[n] = true
				local q = move.r and pose.euler(move.r.yaw, move.r.pitch, move.r.roll)
				put_part(h, n, r, M.part_pose(r, move.o, q, move.pivot))
			end
		end
	end
	rest_parts(h, now)
end

local function give_back()
	if not held then return end
	local U, W = g("Unit"), g("World")
	local h = held
	held = nil
	pcall(function()
		if U.alive(h.unit) and U.alive(h.body) then rest_parts(h) end
		if not (U.alive(h.unit) and U.alive(h.avatar)) then return end
		W.unlink_unit(h.world, h.unit)
		W.link_unit(h.world, h.unit, 0, h.avatar, U.node(h.avatar, "r_hand_attach"))
		put_back(h.unit, h.saved)
	end)
end

-- Takes the weapon from the character's right hand into the rig's. Only a weapon that sits in the right
-- hand right now is taken: one the game is just moving waits a frame.
local function take(api, w, avatar, world)
	local U, W = g("Unit"), g("World")
	if not (U.has_node(avatar, "r_hand_attach") and U.has_node(avatar, "r_wrist")) then return false end
	local attach = U.node(avatar, "r_hand_attach")
	local at = vec(U.world_position(avatar, attach))
	local wp = vec(U.world_position(w.unit, 0))
	if not (pose.length(pose.sub(at, wp)) <= 0.05) then return false end
	-- The weapon in the frame of the right wrist: the attach node's local pose, then the weapon's own.
	local a_pos, a_rot = vec(U.local_position(avatar, attach)), quat(U.local_rotation(avatar, attach))
	local w_pos, w_rot = vec(U.local_position(w.unit, 0)), quat(U.local_rotation(w.unit, 0))
	local rel_pos, rel_rot = pose.compose(a_pos, a_rot, w_pos, w_rot)
	held = { unit = w.unit, avatar = avatar, world = world, saved = M.keep_pose(w.unit), rel_pos = rel_pos, rel_rot = rel_rot,
		component = w.component, slot = w.slot, info = w.info, expected = nil, rest = {}, moved = {}, seen = 0 }
	held.weapon, held.body, held.name = M.describe(api, w)
	W.unlink_unit(world, w.unit)
	W.link_unit(world, w.unit, 0, rig.unit, rig.node.r_wrist)
	U.set_local_pose(w.unit, 0, matrix(rel_pos, rel_rot))
	return true
end

-- Grenades, stratagem balls and the like: wielded equipment of the character that sits in a hand.
local function give_items()
	local U, W = g("Unit"), g("World")
	for u, it in pairs(items) do
		pcall(function()
			if not (U.alive(u) and U.alive(it.avatar)) then return end
			W.unlink_unit(it.world, u)
			W.link_unit(it.world, u, 0, it.avatar, U.node(it.avatar, it.side .. "_hand_attach"))
			put_back(u, it.saved)
		end)
	end
	items = {}
end

local function take_item(u, avatar, world, side)
	local U, W = g("Unit"), g("World")
	local attach = U.node(avatar, side .. "_hand_attach")
	local a_pos, a_rot = vec(U.local_position(avatar, attach)), quat(U.local_rotation(avatar, attach))
	local i_pos, i_rot = vec(U.local_position(u, 0)), quat(U.local_rotation(u, 0))
	local rel_pos, rel_rot = pose.compose(a_pos, a_rot, i_pos, i_rot)
	items[u] = { side = side, avatar = avatar, world = world, saved = M.keep_pose(u), rel_pos = rel_pos, rel_rot = rel_rot }
	W.unlink_unit(world, u)
	W.link_unit(world, u, 0, rig.unit, rig.node[side .. "_wrist"])
	U.set_local_pose(u, 0, matrix(rel_pos, rel_rot))
end

-- Takes what the character holds besides the weapon, and forgets what it let go of (thrown, put away:
-- the game moved those itself).
local function update_items(api, avatar, world, weapon)
	local U = g("Unit")
	local slaves = api.game.slaves("equipment")
	for u, it in pairs(items) do
		local ctx = slaves[u]
		local gone = not U.alive(u) or not (ctx and ctx.state and ctx.state.wielded and ctx.state.wielder == avatar)
		if not gone and it.expected then
			gone = pose.length(pose.sub(vec(U.world_position(u, 0)), it.expected)) > M.RELINK
		end
		if gone then items[u] = nil end
	end
	for u, ctx in pairs(slaves) do
		local st = type(ctx) == "table" and ctx.state
		if st and st.wielded and st.wielder == avatar and u ~= weapon and not items[u] and U.alive(u) then
			local at = vec(U.world_position(u, 0))
			for _, side in ipairs({ "l", "r" }) do
				if U.has_node(avatar, side .. "_hand_attach") then
					local hp = vec(U.world_position(avatar, U.node(avatar, side .. "_hand_attach")))
					if pose.length(pose.sub(at, hp)) < 0.05 then pcall(take_item, u, avatar, world, side) break end
				end
			end
		end
	end
end

-- The rig ---------------------------------------------------------------------------------------------

local function remove_rig()
	give_back()
	give_items()
	if rig then
		local U, W = g("Unit"), g("World")
		local r = rig
		rig = nil
		pcall(function() if U.alive(r.unit) then W.destroy_unit(r.world, r.unit) end end)
	end
end

local function body_path(api, avatar)
	local custom = api.game.slaves("customization")[avatar]
	local s = custom and custom.state
	local CS = g("CustomizationSettings")
	if not (s and CS and s.body and s.gender) then return nil end
	local ok, path = pcall(function() return CS.body[s.body][CS.gender[s.gender].name].unit_path end)
	return ok and type(path) == "string" and path or nil
end

-- A turn seen in a mirror that swaps left and right.
function M.flip(q) return { x = q.x, y = -q.y, z = -q.z, w = q.w } end

local function make_rig(api, avatar, world, at)
	local U, W = g("Unit"), g("World")
	local path = body_path(api, avatar)
	if not path then return nil end
	local unit = W.spawn_unit(world, path, V(at))
	local r = { unit = unit, world = world, path = path, avatar = avatar, node = {}, fingers = {}, arm = {} }
	for _, b in ipairs(U.bones(unit)) do r.node[b] = U.node(unit, b) end
	for i = 0, U.num_meshes(unit) - 1 do U.set_mesh_visibility(unit, i, i == M.SHOW_MESH) end
	-- Torso, legs and head: hips and spine1 shrink everything under them to the boss bone.
	-- The body stands in its bind pose, the same on both sides: what a right hand does, the left one does mirrored.
	r.mirror = {}
	for b, n in pairs(r.node) do
		local other = b:match("^l_(.*)")
		local rn = other and (b == "l_wrist" or b:find("finger")) and r.node["r_" .. other]
		if rn then
			local _, lq = world_of_node(unit, n)
			local _, rq = world_of_node(unit, rn)
			r.mirror[b] = { from = "r_" .. other, turn = pose.mul(pose.conj(M.flip(rq)), lq), rest = quat(U.local_rotation(unit, rn)) }
		end
	end
	local M4 = g("Matrix4x4")
	local tiny = M4.identity()
	M4.set_scale(tiny, g("Vector3")(M.COLLAPSE, M.COLLAPSE, M.COLLAPSE))
	U.set_local_pose(unit, r.node.hips, tiny)
	U.set_local_pose(unit, r.node.spine1, tiny)
	for _, b in ipairs({ "spine2", "spine3", "spine4", "neck" }) do
		if r.node[b] then U.set_local_pose(unit, r.node[b], M4.identity()) end
	end
	-- Each arm: the bone directions and lengths of the bind pose.
	for _, side in ipairs({ "l", "r" }) do
		local up, el, wr = r.node[side .. "_shoulder"], r.node[side .. "_elbow"], r.node[side .. "_wrist"]
		local e, w = vec(U.local_position(unit, el)), vec(U.local_position(unit, wr))
		r.arm[side] = { shoulder = up, elbow = el, wrist = wr, a = pose.length(e), b = pose.length(w),
			d_up = pose.normalize(e), d_fore = pose.normalize(w), n_up = nil, n_fore = nil, sum_up = { x = 0, y = 0, z = 0 },
			sum_fore = { x = 0, y = 0, z = 0 }, frames = 0 }
	end
	-- The fingers of each side, and the finger over each (its parent), by name.
	for b, n in pairs(r.node) do
		if b:find("finger") and U.has_node(avatar, b) then r.fingers[#r.fingers + 1] = { bone = b, from = U.node(avatar, b), to = n } end
	end
	return r
end

-- Each elbow's hinge in the frames of its two bones, from the character's arm while it is bent.
local function learn_hinges(avatar)
	local U = g("Unit")
	for side, arm in pairs(rig.arm) do
		if arm.frames < M.HINGE_FRAMES then
			local s, sq = world_of_node(avatar, U.node(avatar, side .. "_shoulder"))
			local e, eq = world_of_node(avatar, U.node(avatar, side .. "_elbow"))
			local w = vec(U.world_position(avatar, U.node(avatar, side .. "_wrist")))
			local u, f = pose.normalize(pose.sub(e, s)), pose.normalize(pose.sub(w, e))
			local n = pose.hinge(s, e, w)
			if n and pose.dot(u, f) < 0.9 then -- bent more than about 25 degrees
				arm.sum_up = pose.add(arm.sum_up, pose.rotate(pose.conj(sq), n))
				arm.sum_fore = pose.add(arm.sum_fore, pose.rotate(pose.conj(eq), n))
				arm.frames = arm.frames + 1
				arm.n_up, arm.n_fore = pose.normalize(arm.sum_up), pose.normalize(arm.sum_fore)
			end
		end
	end
end

-- A side's arm to a wrist pose: shoulder s, the wrist wanted at w_pos/w_rot, elbow toward pole.
-- Answers the world poses of the shoulder, elbow and wrist bones.
function M.solve_arm(arm, s, w_pos, w_rot, pole)
	local e, w = pose.two_bone(s, w_pos, arm.a, arm.b, pole)
	local n = pose.hinge(s, e, w) or pose.normalize(pose.cross(pose.sub(w, s), pose.sub(pole, s)))
	local n_up = arm.n_up or pose.normalize(pose.cross(arm.d_up, { x = 0, y = 0, z = 1 }), { x = 1, y = 0, z = 0 })
	local n_fore = arm.n_fore or pose.normalize(pose.cross(arm.d_fore, { x = 0, y = 0, z = 1 }), { x = 1, y = 0, z = 0 })
	local up_rot = pose.align(arm.d_up, n_up, pose.sub(e, s), n)
	local fore_rot = pose.align(arm.d_fore, n_fore, pose.sub(w, e), n)
	return { pos = s, rot = up_rot }, { pos = e, rot = fore_rot }, { pos = w, rot = w_rot }
end

local function place_arm(arm, spine_inv, sh, el, wr)
	local U, M4 = g("Unit"), g("Matrix4x4")
	U.set_local_pose(rig.unit, arm.shoulder, M4.multiply(matrix(sh.pos, sh.rot), spine_inv))
	local lp, lr = pose.relative(sh.pos, sh.rot, el.pos, el.rot)
	U.set_local_pose(rig.unit, arm.elbow, matrix(lp, lr))
	lp, lr = pose.relative(el.pos, el.rot, wr.pos, wr.rot)
	U.set_local_pose(rig.unit, arm.wrist, matrix(lp, lr))
end

-- The character's own arm, moved from its head to the camera: { pos, rot } for the shoulder, elbow and
-- wrist. head_pos/char_rot: the character's head and facing; anchor/cam_rot: where they land.
local function live_arm(avatar, side, head_pos, turn, anchor)
	local U = g("Unit")
	local out = {}
	for i, b in ipairs({ "_shoulder", "_elbow", "_wrist" }) do
		local p, q = world_of_node(avatar, U.node(avatar, side .. b))
		out[i] = { pos = pose.add(anchor, pose.rotate(turn, pose.sub(p, head_pos))), rot = pose.mul(turn, q) }
	end
	return out[1], out[2], out[3]
end

local function mix(a, b, t)
	return { pos = pose.lerp(a.pos, b.pos, t), rot = pose.nlerp(a.rot, b.rot, t) }
end

-- Fingers -----------------------------------------------------------------------------------------------

-- The joint before a finger's: "r_finger_index2" follows "r_finger_index1", and that the wrist.
local function joint_before(bone)
	local stem, n = bone:match("^(.-)(%d)$")
	n = tonumber(n)
	if n and n > 1 and rig.node[stem .. (n - 1)] then return stem .. (n - 1) end
	return bone:sub(1, 2) .. "wrist"
end

-- What the left fingers are when they do as the right ones in `set`.
local function mirrored(set)
	local out = {}
	for b, m in pairs(rig.mirror) do
		local over = b ~= "l_wrist" and rig.mirror[joint_before(b)]
		local q = over and set[m.from]
		if q then out[b] = pose.mul(pose.mul(pose.conj(over.turn), M.flip(q)), m.turn) end
	end
	return out
end

local function put_fingers(set)
	local U = g("Unit")
	for b, q in pairs(set) do U.set_local_rotation(rig.unit, rig.node[b], Qe(q)) end
end

local function copy_fingers()
	local U = g("Unit")
	local avatar = rig.avatar
	for i = 1, #rig.fingers do
		local f = rig.fingers[i]
		U.set_local_pose(rig.unit, f.to, U.local_pose(avatar, f.from))
	end
end

-- A finger joint bent by at least `deg` from how it rests, the way it is bent already.
function M.curl(rest, q, deg)
	local d = pose.mul(pose.conj(rest), q)
	if d.w < 0 then d = { x = -d.x, y = -d.y, z = -d.z, w = -d.w } end
	local s = math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z)
	local half = math.atan2(s, d.w)
	if s < 0.05 or half >= math.rad(deg) / 2 then return q end
	half = math.rad(deg) / 2
	local k = math.sin(half) / s
	return pose.mul(rest, { x = d.x * k, y = d.y * k, z = d.z * k, w = math.cos(half) })
end

-- A fist of a hand that grips: the finger off the trigger curls as the one beside it, and all of them close.
local function fist_of(set)
	local out = {}
	for b, q in pairs(set) do out[b] = q end
	for b in pairs(set) do
		local n = b:match("^r_.*index(%d)$")
		local beside = n and b:gsub("index", "middle")
		if beside and set[beside] then out[b] = set[beside] end
	end
	for b, q in pairs(out) do
		local m = rig.mirror["l_" .. b:sub(3)]
		local deg = M.FIST[tonumber(b:match("(%d)$"))]
		if m and deg and not b:find("thumb") then out[b] = M.curl(m.rest, q, deg) end
	end
	for b, q in pairs(mirrored(out)) do out[b] = q end
	return out
end

local function learn_time() return held.weapon.blade and M.LEARN_BLADE or M.LEARN end

-- The weapon in the right wrist's axes as the character has it now: a draw still moves the hand's place for it at first.
local function step_grip(dt, name)
	if held.seen >= learn_time() then return end
	local U = g("Unit")
	local attach = U.node(held.avatar, "r_hand_attach")
	held.rel_pos, held.rel_rot = pose.compose(vec(U.local_position(held.avatar, attach)), quat(U.local_rotation(held.avatar, attach)), held.saved.pos, held.saved.rot)
	held.let_go = true -- put where that says
	if M.HOLD_STATES[name] then held.seen = held.seen + dt end
end

-- The fingers for this frame. key: the weapon, or "fists". A hand seen holding it long enough keeps what it does.
local function step_fingers(key, name, two, busy)
	if busy then
		copy_fingers()
		rig.hands = nil
		return
	end
	local set = fingers[key]
	if key == "fists" and not set then
		for _, s in pairs(fingers) do set = fist_of(s.right) break end
		set = set and { all = set }
		fingers.fists = set
	end
	if set then
		if rig.hands ~= key then
			rig.hands = key
			put_fingers(set.all)
		end
		return
	end
	copy_fingers()
	if not (held and M.HOLD_STATES[name]) then return end
	if held.seen < learn_time() then
		if two then
			local U, right = g("Unit"), {}
			for _, f in ipairs(rig.fingers) do if f.bone:sub(1, 2) == "r_" then right[f.bone] = quat(U.local_rotation(rig.avatar, f.from)) end end
			put_fingers(mirrored(right))
		end
		return
	end
	local U = g("Unit")
	local all, right = {}, {}
	for _, f in ipairs(rig.fingers) do
		local q = quat(U.local_rotation(rig.avatar, f.from))
		all[f.bone] = q
		if f.bone:sub(1, 2) == "r_" then right[f.bone] = q end
	end
	if two then for b, q in pairs(mirrored(right)) do all[b] = q end end
	fingers[key] = { all = all, right = right }
end

-- What the character is doing, for src/fpanim.lua -----------------------------------------------------

-- The strike under way, or nil. striking: the character is in a state of striking; left: seconds left of the game's own, nil
-- without a weapon.
function M.strike_of(kind, striking, left, dt)
	local was = last.melee
	last.melee = striking and (left or 0) or nil
	local new = striking and (was == nil or (left and left > was + 0.05))
	if strike then
		strike.t = strike.t + dt / strike.length
		strike.at = clock
		if strike.t >= 1 and not striking then strike.over = true end
		-- Fists follow one another within one state of the game.
		if not left and striking and strike.t >= 1 and not strike.over then new = true end
		strike.t = math.min(strike.t, 1)
	end
	if new then
		local n = strike and clock - strike.at < M.PAUSE and strike.n + 1 or 1
		strike = { kind = kind, t = 0, n = n, arm = n % 2 == 1 and "r" or "l", length = fpmelee.LENGTH[kind] or 0.4, at = clock }
	end
	return strike and not strike.over and strike or nil
end

-- The throw under way, for src/fpmelee.lua, or nil. thrown: the game has let go. It goes on a little after the game's state is over.
function M.throw_of(on, thrown, arm, dt)
	local T = last.throw
	if on and (not T or T.gone and not thrown) then T = { t = 0, arm = arm } last.throw = T
	elseif T then
		T.t = T.t + dt
		if T.gone then T.gone = T.gone + dt elseif thrown or not on then T.gone = 0 end
		if not T.gone then T.arm = arm end
		if not on and fpmelee.throw_over(T.gone) then last.throw = nil return nil end
	end
	return T
end

-- The hand that throws: the one with the thing in it, or the left while the right has a weapon.
local function throwing_arm()
	for _, it in pairs(items) do return it.side end
	return held and "l" or "r"
end

local function wall_near(env, view, W)
	if wall.wait > 0 then wall.wait = wall.wait - 1 return wall.near end
	wall.wait = M.WALL.every
	local PW, V3 = g("PhysicsWorld"), g("Vector3")
	local far = (W.length or 0.6) * 0.75 + M.WALL.far + 0.15
	local p, f = view.position, view.forward
	local hit, _, distance = PW.immediate_raycast(g("World").physics_world(view.world), V3(p.x, p.y, p.z), V3(f.x, f.y, f.z), far,
		"closest", "types", "statics", "collision_filter", "default")
	local k = 0
	if hit and type(distance) == "number" then k = 1 - (distance - (far - M.WALL.far)) / (M.WALL.far - M.WALL.near) end
	wall.near = math.max(0, math.min(1, k))
	return wall.near
end

-- Degrees the weapon turns to where its shots go: { yaw, pitch }.
function M.swing(state, height, fov)
	local c, m = state.crosshair, state.centre
	if not (c and m and height and height > 0) then return 0, 0 end
	local k = 2 * math.tan(math.rad(fov or 62) / 2) / height
	local yaw, pitch = -math.deg(math.atan((c.x - m.x) * k)), math.deg(math.atan((c.y - m.y) * k))
	return math.max(-M.SWING, math.min(M.SWING, yaw)), math.max(-M.SWING, math.min(M.SWING, pitch))
end

local function option(env, id, default)
	local v = env.config.get(id)
	if v == nil then return default end
	return v
end

local function feel_of(env, avatar, view, dt, name)
	local EA = g("EntityAux")
	local ok_h, hs = pcall(EA.state, avatar, "health")
	hs = ok_h and type(hs) == "table" and hs or {}
	local motion = view.motion or {}
	local W = held and held.weapon
	local away = M.AWAY_STATES[name] or false
	local feel = { dt = dt, weapon = W, sprint = (motion.sprint or 0) > 0.5, speed = motion.speed, step = motion.phase,
		move = { x = motion.x or 0, y = motion.y or 0 }, dive = hs.is_dodging == true or name == "CharacterStateDodge", downed = hs.is_downed == true,
		bob = option(env, "first_person_weapon_bob", 1), sway = option(env, "first_person_weapon_sway", 1), recoil = option(env, "first_person_recoil", 1),
		say = env.camera and env.camera.fp and env.camera.fp.say, fists = not held and not away }
	feel.aim = env.state.aiming and option(env, "first_person_sights", true) ~= false and W ~= nil and not W.blade
	feel.away = away or (not held and not feel.fists)
	-- The turn of the view.
	if last.yaw then feel.turn = { yaw = (view.yaw - last.yaw + 540) % 360 - 180, pitch = view.look_pitch - last.pitch } end
	last.yaw, last.pitch = view.yaw, view.look_pitch
	local left = nil
	if held then
		local ws = nil
		if held.component then
			local okw, s = pcall(EA.state_master, held.unit, held.component)
			ws = okw and type(s) == "table" and s or nil
		end
		if ws then
			local rounds, time = tonumber(ws.rounds), tonumber(ws.reload_time)
			if last.weapon ~= held.unit then last.weapon, last.rounds, last.reload = held.unit, rounds, nil end
			local K = fpweapons.KICKS[W.kick] or {}
			if K.hum then
				local aim = env.aim_module
				feel.firing = aim and (aim.laser_firing(env.frame and env.frame() or 0) or aim.flaming()) or false
			elseif rounds and last.rounds and rounds < last.rounds then feel.shots = last.rounds - rounds end
			if (ws.is_reloading or M.RELOAD_STATES[name]) and time and time >= 0 then
				local long = math.max(tonumber(ws.reload_duration) or 0, time, 0.05)
				local r = last.reload
				if not r or time > r.time + 0.05 then r = { fast = (last.rounds or 0) > 0 } last.reload = r end
				r.time = time
				feel.reload = { t = 1 - time / long, fast = r.fast, length = long }
			else
				last.reload = nil
			end
			last.rounds = rounds
		end
		local okm, ms = pcall(EA.state, held.unit, "melee")
		if okm and type(ms) == "table" then
			left = tonumber(ms.melee_time) or 0
			held.bayonet = type(ms.melee_info) == "table" and ms.melee_info.bayonet == true
		else left = 0 end
	end
	local kind = W and (W.blade or held.bayonet and "bayonet" or W.hold == "shoulder" and "shove" or "stock") or "fist"
	feel.strike = M.strike_of(kind, M.MELEE_STATES[name] or false, left, dt)
	if W and not W.blade and not away and not feel.reload then feel.wall = wall_near(env, view, W) end
	return feel
end

-- The right wrist of an empty hand that holds nothing, where the grip of a gun would be: as it holds the long guns.
M.GRIP = { pos = { x = 0.0123, y = -0.0975, z = 0.0112 }, rot = { x = -0.2227, y = 0.5068, z = -0.7900, w = -0.2636 } }

-- The wrist of each fist (src/fpmelee.lua), in the axes of the camera.
function M.fist_wrists(fists, mirror)
	local rp, rq = pose.compose(fists.r.pos, fists.r.rot, M.GRIP.pos, M.GRIP.rot)
	local l = fists.l
	-- The left one as a right one in the mirror, and back.
	local lp, lq = pose.compose({ x = -l.pos.x, y = l.pos.y, z = l.pos.z }, M.flip(l.rot), M.GRIP.pos, M.GRIP.rot)
	lq = M.flip(lq)
	return rp, rq, { x = -lp.x, y = lp.y, z = lp.z }, mirror and pose.mul(lq, mirror.turn) or lq
end

-- The pose of the weapon made for M.LENS, on a screen with another field of view, and sized. aim: how far it is aimed, when
-- only its distance may change, as the sights have to stay in the middle.
function M.fit(p, fov, size, aim)
	local k = 1 / math.max(0.5, size or 1)
	local flat = k + (1 - k) * (aim or 0)
	local deep = k * math.tan(math.rad(M.LENS) / 2) / math.tan(math.rad(fov or M.LENS) / 2)
	return { x = p.x * flat, y = p.y * deep, z = p.z * flat }
end

-- One frame of the rig, after the camera is placed. Answers whether it shows.
function M.update(env, view, dt, height)
	frame, clock = frame + 1, clock + dt
	local api, U = env.api, g("Unit")
	local avatar = view.avatar
	if not (view.first and env.config.get("first_person_arms") ~= false) then M.why = "off" return false end
	if not (avatar and U.alive(avatar) and U.has_node(avatar, "r_wrist")) then M.why = "no body" return false end
	local EA = g("EntityAux")
	local ok, cs = pcall(EA.state_master, avatar, "character")
	local state_name = ok and type(cs) == "table" and type(cs.current_state) == "table" and cs.current_state.name or nil
	if M.OFF_STATES[state_name] then M.why = state_name return false end
	local world = U.world(avatar)

	local cam_rot = pose.euler(view.yaw, view.pitch, view.roll or 0)
	local cam = view.position
	local fwd = pose.rotate(cam_rot, { x = 0, y = 1, z = 0 })
	local behind = pose.mad(cam, fwd, -M.BEHIND)

	if rig and (frame % M.RECHECK == 0 or rig.avatar ~= avatar or rig.world ~= world or not U.alive(rig.unit)) then
		if not (U.alive(rig.unit) and rig.world == world and rig.avatar == avatar and rig.path == body_path(api, avatar)) then remove_rig() end
	end
	if not rig then
		rig = make_rig(api, avatar, world, behind)
		if not rig then M.why = "no body unit" return false end
		anim = fpanim.new()
		last, strike, fingers = {}, nil, {}
	end
	learn_hinges(avatar)

	-- The weapon: take the one in hand, give back one put away.
	local w = M.wielded(api, avatar)
	if held and (not w or w.unit ~= held.unit or not U.alive(held.unit)) then
		-- The game moved the old one itself (to the back, or dropped it): only its parts go back.
		if U.alive(held.unit) and U.alive(held.body) then pcall(rest_parts, held) end
		held = nil
	end
	if held and held.expected then
		local now = vec(U.world_position(held.unit, 0))
		if pose.length(pose.sub(now, held.expected)) > M.RELINK then
			if U.alive(held.body) then pcall(rest_parts, held) end
			held = nil
		end
	end
	if w and not held then pcall(take, api, w, avatar, world) end
	update_items(api, avatar, world, w and w.unit)
	-- A weapon the game is still moving: out of view, and no fists for a frame.
	local waiting = w ~= nil and held == nil
	if held then step_grip(dt, state_name) end

	local feel = feel_of(env, avatar, view, dt, state_name)
	if waiting then feel.fists, feel.away = false, true end
	feel.throw = M.throw_of(M.THROW_STATES[state_name] or false, type(cs) == "table" and cs.has_thrown == true, throwing_arm(), dt)
	if feel.throw then feel.fists, feel.away = false, true end
	local out, weights = fpanim.step(anim, feel)
	local W = held and held.weapon

	-- Where the weapon is: made for one lens, fitted to this one, turned to where the shots go.
	local yaw, pitch = M.swing(env.state, height, view.fov)
	local turned = (yaw ~= 0 or pitch ~= 0) and pose.euler(yaw, pitch, 0) or pose.IDENTITY
	local size = option(env, "first_person_weapon_size", 1)
	local eye = pose.mul(cam_rot, turned)
	local function place(p, q, by)
		return pose.add(cam, pose.rotate(eye, by and pose.add(p, by) or p)), pose.mul(eye, q)
	end
	local rel_pos, rel_rot = held and held.rel_pos or { x = 0, y = 0, z = 0 }, held and held.rel_rot or pose.IDENTITY
	local rw_pos, rw_rot, lw_pos, lw_rot
	local gun_pos, gun_rot
	if feel.fists and out.fists then
		local shift = M.fit(out.fists.r.pos, view.fov, size, 0)
		shift = { x = 0, y = shift.y - out.fists.r.pos.y, z = 0 }
		local a, b, c, d = M.fist_wrists(out.fists, rig.mirror.l_wrist)
		rw_pos, rw_rot = place(a, b, shift)
		lw_pos, lw_rot = place(c, d, shift)
		gun_pos, gun_rot = rw_pos, rw_rot
	else
		local shift = pose.sub(M.fit(out.pos, view.fov, size, out.aim), out.pos)
		-- Behind a scope the weapon is out of the picture.
		local scope = env.state.scoped or 0
		if scope > 0 then shift.z = shift.z - 0.4 * scope end
		gun_pos, gun_rot = place(out.pos, out.rot, shift)
		-- The right wrist that puts the weapon there.
		rw_rot = pose.mul(gun_rot, pose.conj(rel_rot))
		rw_pos = pose.sub(gun_pos, pose.rotate(rw_rot, rel_pos))
		if out.left then
			lw_pos, lw_rot = place(out.left.pos, out.left.rot, shift)
		else
			lw_pos, lw_rot = place(M.FREE_HAND, pose.euler(0, -70, 0))
		end
		-- Off the grip, to the handle of a bolt.
		local off = out.right_off
		if off and off.reach > 0 and W and W.parts.bolt then
			local b = W.parts.bolt
			local to = { x = b.at.x + b.size.x * 0.5 + 0.02, y = b.at.y - b.size.y * 0.3 - 0.11 * off.back, z = b.at.z - 0.02 + 0.035 * off.lift }
			rw_pos = pose.add(rw_pos, pose.rotate(gun_rot, pose.scale(to, off.reach)))
			rw_rot = pose.mul(pose.mul(gun_rot, pose.euler(0, 0, -25 * off.reach)), pose.conj(rel_rot))
		end
	end

	if out.throw then
		local f = { pos = out.throw.pos, rot = out.throw.rot }
		local shift = { x = 0, y = M.fit(f.pos, view.fov, size, 0).y - f.pos.y, z = 0 }
		local a, b, c, d = M.fist_wrists({ r = f, l = f }, rig.mirror.l_wrist)
		if out.throw.arm == "l" then lw_pos, lw_rot = place(c, d, shift) else rw_pos, rw_rot = place(a, b, shift) end
	end

	-- The skeleton: the root ahead and below, the shrunken torso behind the camera, then the arms.
	local M4 = g("Matrix4x4")
	local flat = pose.normalize({ x = fwd.x, y = fwd.y, z = 0 }, fwd)
	local root = pose.add(pose.mad(cam, flat, M.ROOT.ahead), { x = 0, y = 0, z = -M.ROOT.down })
	U.set_local_pose(rig.unit, 0, matrix(root, pose.IDENTITY))
	U.set_local_pose(rig.unit, rig.node.boss, matrix(pose.sub(behind, root), pose.IDENTITY))
	local spine = M4.from_quaternion_position(Qe(pose.IDENTITY), V(behind))
	M4.set_scale(spine, g("Vector3")(M.COLLAPSE, M.COLLAPSE, M.COLLAPSE))
	local spine_inv = M4.inverse(spine)
	-- The character's own arms: from its head and facing to the camera.
	live.w = live.w + ((M.LIVE_STATES[state_name] and 1 or 0) - live.w) * (1 - math.exp(-M.LIVE_RATE * dt))
	local head_pos, turn, anchor
	if live.w > 0.002 and U.has_node(avatar, "head") then
		head_pos = vec(U.world_position(avatar, U.node(avatar, "head")))
		turn = pose.mul(pose.mul(cam_rot, pose.euler(0, M.LIVE_TILT, 0)), pose.conj(quat(U.world_rotation(avatar, 0))))
		anchor = pose.add(cam, pose.rotate(cam_rot, M.LIVE_OFFSET))
	end
	local wrists = {}
	for side, sign in pairs({ r = 1, l = -1 }) do
		local s = pose.add(cam, pose.rotate(cam_rot, { x = sign * M.SHOULDER.side, y = -M.SHOULDER.back, z = -M.SHOULDER.down }))
		local pole = pose.add(s, pose.rotate(cam_rot, { x = sign * M.POLE.side, y = -M.POLE.back, z = -M.POLE.down }))
		local wp, wq
		if side == "r" then wp, wq = rw_pos, rw_rot else wp, wq = lw_pos, lw_rot end
		local arm = rig.arm[side]
		local far = pose.length(pose.sub(wp, s)) - (arm.a + arm.b) * 0.97
		if far > 0 then s = pose.mad(s, pose.normalize(pose.sub(wp, s)), math.min(far, M.REACH)) end
		local sh, el, wr = M.solve_arm(arm, s, wp, wq, pole)
		if head_pos then
			local lsh, lel, lwr = live_arm(avatar, side, head_pos, turn, anchor)
			sh, el, wr = mix(sh, lsh, live.w), mix(el, lel, live.w), mix(wr, lwr, live.w)
		end
		place_arm(rig.arm[side], spine_inv, sh, el, wr)
		wrists[side] = wr
	end
	step_fingers(feel.fists and "fists" or held and held.name or "none", state_name, W and (W.hold == "short" or W.blade) and true or false, live.w > 0.3 or out.throw ~= nil)

	-- The weapon in the right hand: as the character holds it, but while that hand works a bolt.
	if held then
		if out.right_off or held.let_go then
			local p, q = held.rel_pos, held.rel_rot
			if out.right_off then p, q = pose.relative(wrists.r.pos, wrists.r.rot, gun_pos, gun_rot) end
			U.set_local_pose(held.unit, 0, matrix(p, q))
			held.let_go = out.right_off ~= nil
			held.expected = pose.compose(wrists.r.pos, wrists.r.rot, p, q)
		else
			-- Where it should be next frame: anywhere else, the game took it back.
			held.expected = pose.compose(wrists.r.pos, wrists.r.rot, held.rel_pos, held.rel_rot)
		end
		move_parts(held, out.parts)
	end
	for _, it in pairs(items) do
		local wr = wrists[it.side]
		it.expected = pose.compose(wr.pos, wr.rot, it.rel_pos, it.rel_rot)
	end
	if seen.avatar ~= avatar or frame - seen.frame >= M.RECHECK or next(items) or (w and (hidden[w.unit] or held and hidden[held.body])) then
		local keep = {}
		if w then keep[w.unit] = true end
		if held then keep[held.body] = true end -- the model drawn over it, hidden with it in the holster
		for u in pairs(items) do keep[u] = true end
		hide_parts(api, avatar, keep)
	end
	pcall(hide_sights, env, avatar, env.frame and env.frame() or 0)
	-- For the camera and the scope.
	local fp = env.camera and env.camera.fp
	if fp then
		fp.aim, fp.weapon = weights.aim * (1 - live.w), W
	end
	M.last = { cam = cam, rot = cam_rot, gun = gun_pos, right_wrist = rw_pos, left_wrist = lw_pos, feel = feel, live = live.w, out = out }
	M.why = nil
	return true
end

function M.release()
	remove_rig()
	show_parts()
	live.w = 0
	last, strike, fingers = {}, nil, {}
	wall.near, wall.wait = 0, 0
end

function M.active() return rig ~= nil end

function M.start(env)
	env.aim_module = obsidian.module("src/aim")
	-- After an error the rig rests a while before it tries again, and each message is logged once.
	local rest, said = 0, {}
	table.insert(env.on_pose, function(view, cm, dt)
		if rest > 0 then rest = rest - 1 return end
		if not view.first and not rig then return end
		local height = nil
		if cm and cm.viewport then _, height = cm.viewport:window() end
		local ok, on = pcall(M.update, env, view, dt or 0.016, height)
		if not ok then
			local text = tostring(on)
			if not said[text] then
				said[text] = true
				env.log("Eyes of Liberty: first person arms: " .. text)
			end
			M.why = "error"
			rest = 300
		end
		if not (ok and on) then
			local fp = env.camera and env.camera.fp
			if fp then fp.aim, fp.weapon = nil, nil end
			if rig or held or next(hidden) or next(items) then M.release() end
		end
	end)
	table.insert(env.on_release, function() M.release() end)
end

M._state = function() return { rig = rig, held = held, hidden = hidden, anim = anim, items = items, live = live, fingers = fingers, strike = strike } end -- for tests
return M
