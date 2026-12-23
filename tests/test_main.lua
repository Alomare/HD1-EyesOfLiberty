-- main.lua: every registration names a part, the export, and the in-game settings rows.
local E = dofile("tests/engine.lua")

local function boot()
	local e = E.install()
	obsidian.ui = { canvas = function() return { rect = function() end } end }
	local export = dofile("main.lua")
	return e, export
end

return {
	{ "every hook, frame function, key and session listener names a part", function()
		boot()
		local count = 0
		for _, h in ipairs(HOOKS) do
			if not h.require then
				assert(type(h.opts) == "table" and type(h.opts.part) == "string",
					"no part on " .. tostring(h.target or "session") .. "." .. tostring(h.method))
				count = count + 1
			end
		end
		for i, f in ipairs(FRAMES) do
			assert(type(f.opts) == "table" and type(f.opts.part) == "string", "no part on frame function " .. i)
		end
		for id, k in pairs(KEYS) do
			assert(type(k.opts) == "table" and k.opts.part == "view" and k.opts.always == true, "key " .. id)
		end
		assert(count > 10, "hooks registered: " .. count)
		assert(KEYS.toggle_view and KEYS.swap_shoulder, "both keys")
		E.remove()
	end },

	{ "the view's own registrations use the view part", function()
		boot()
		for _, h in ipairs(HOOKS) do
			local t = h.target
			if t == "CameraManager" or t == "InputComponent" or t == "ViewportProxy" or t == "CursorManager" or t == "Hud"
				or t == "CharacterStateThrow" then
				-- Patrols stay in view and free movement (a screen for each Helldiver of a split squad) ask
				-- the frustum too, as session parts.
				local session = h.opts.part == "keep_patrols" or h.opts.part == "free_movement"
				local want = (t == "CameraManager" and session) and h.opts.part or "view"
				eq(h.opts.part, want, tostring(t) .. "." .. tostring(h.method))
			end
		end
		E.remove()
	end },

	{ "the export answers nothing in the top-down view and hands the crosshair over", function()
		local e, export = boot()
		eq(export.crosshair(), nil, "top-down")
		eq(export.active(), false)
		eq(export.shoulder(), nil, "no shoulder in the top-down view")
		-- One frame of third person.
		local masters = E.player(e, "me")
		local um = E.hook("InputComponent", "update_masters")
		um(function() end, {}, masters, 0.016)
		E.hook("CameraManager", "update")(function() end, CameraManager, 0.016)
		eq(export.active(), true)
		eq(export.shoulder(), 1, "right shoulder")
		KEYS.swap_shoulder.fn()
		eq(export.shoulder(), -1, "the shoulder being moved to")
		KEYS.swap_shoulder.fn()
		local c = export.crosshair()
		eq(c.x, 960) eq(c.y, 540) eq(c.aiming, false) eq(c.firing, false) eq(c.vehicle, false)
		-- A menu over the HUD (the pause menu): a crosshair drawn by another mod hides.
		local ui = obsidian.ui
		obsidian.ui = { current = function() return { screen = "pause" } end }
		eq(export.crosshair().armed, false, "a menu over the HUD")
		obsidian.ui = { current = function() return { screen = "hud" } end }
		eq(export.crosshair().armed, c.armed, "the HUD again")
		-- Called from the frame of another mod, where obsidian.module finds nothing of this one.
		local module = obsidian.module
		obsidian.module = function() error("no such module") end
		local ok, got = pcall(export.crosshair)
		obsidian.module = module
		eq(ok, true, "no error for the caller")
		eq(got and got.x, 960, "the crosshair is still given")
		obsidian.ui = ui
		eq(export.claim_crosshair("alomare.customcrosshair"), true)
		local cross = obsidian.module("src/crosshair")
		eq(cross.visible({ state = { active = true, crosshair = c, claimed_by = "alomare.customcrosshair" } }), false)
		-- One entry for each view of split screen; the first is as export.crosshair answers.
		eq(#export.crosshairs(), 1) eq(export.crosshairs()[1].view, nil)
		local split, base = obsidian.module("src/split"), obsidian.module("src/slot")
		local view = { viewport = { window = function() return 960, 1080, 960, 0 end, get_camera = function() return "camera" end } }
		split.on, split.active = true, { { unit = "me", cm = view }, { unit = "two", cm = view, modules = {},
			env = { state = { active = true, crosshair = { x = 1440, y = 540 }, firing = true } } } }
		local all = export.crosshairs()
		split.on, split.active = false, {}
		eq(#all, 2) eq(all[1].x, 960) eq(all[2].x, 1440) eq(all[2].unit, "two") eq(all[2].view, 2) eq(all[2].height, 1080) eq(all[2].firing, true)
		eq(base.shared.claimed_by, nil, "a claim of the first view only")
		export.claim_crosshair("alomare.customcrosshair", true)
		eq(cross.visible({ state = { active = true, crosshair = c } }), false, "claimed in every view")
		base.shared.claimed_by = nil
		E.remove()
	end },

	{ "the crosshair says while fire is held", function()
		local e, export = boot()
		local um = E.hook("InputComponent", "update_masters")
		local update = E.hook("CameraManager", "update")
		um(function() end, {}, E.player(e, "me", { fire = 1 }), 0.016)
		update(function() end, CameraManager, 0.016)
		local c = export.crosshair()
		eq(c.firing, true, "fire held")
		eq(c.aiming, false, "not the aim button")
		um(function() end, {}, E.player(e, "me"), 0.016)
		update(function() end, CameraManager, 0.016)
		eq(export.crosshair().firing, false, "fire let go")
		E.remove()
	end },

	{ "the in-game page binds every row to its option and follows changes", function()
		local rows, groups = {}, {}
		local page
		page = setmetatable({}, { __index = function(_, kind)
			if kind == "group" then return function(_, title) groups[#groups + 1] = title.en return page end end
			return function(_, id, opts) rows[#rows + 1] = { kind = kind, id = id, opts = opts } return opts.default end
		end })
		local api = { mod_settings = { BINDS = true, page = function() return page end } }
		OPTIONS.foot_distance = 4
		local config = obsidian.module("src/config")
		config.start({ api = api })
		eq(#rows, #config.ROWS)
		eq(#groups, #config.GROUPS, "a group per part of the page")
		eq(groups[1], "Camera")
		local foot = nil
		for _, r in ipairs(rows) do
			eq(r.opts.option, true, r.id)
			if r.id == "foot_distance" then foot = r end
		end
		eq(config.get("foot_distance"), 4, "starts from the option")
		local heard = nil
		config.on_change("foot_distance", function(v) heard = v end)
		foot.opts.on_change(6)
		eq(heard, 6) eq(config.get("foot_distance"), 6)
	end },

	{ "with the old id loaded too, everything stays off and says so", function()
		local e = E.install()
		obsidian.ui = { canvas = function() return { rect = function() end } end }
		obsidian.import = function(id) if id == "alomare.integratedthirdperson" then return { version = "0.7.0" } end end
		local export = dofile("main.lua")
		local said = false
		for _, l in ipairs(LOGS) do said = said or l:find("toast: Eyes of Liberty stays off", 1, true) ~= nil end
		eq(said, true, "told once")
		local masters = E.player(e, "me")
		E.hook("InputComponent", "update_masters")(function() end, {}, masters, 0.016)
		E.hook("CameraManager", "update")(function() end, CameraManager, 0.016)
		eq(export.active(), false, "the camera stays top-down")
		-- A session part passes straight to the game.
		local got
		for _, h in ipairs(HOOKS) do
			if h.target == "ThrowableComponent" then
				local ctx = { settings = { throwable_info = { throw_distance_min = 2, throw_distance_max = 12 } } }
				h.fn(function(_, _, c) got = c.settings.throwable_info.throw_distance_max end, {}, "g", ctx, "thrown", {})
			end
		end
		eq(got, 12, "the throw stays as in the game")
		E.remove()
	end },

	{ "Unleashed Camera, the id before this one, also keeps this mod off", function()
		local e = E.install()
		obsidian.ui = { canvas = function() return { rect = function() end } end }
		obsidian.import = function(id) if id == "alomare.unleashedcamera" then return { version = "0.9.1" } end end
		local export = dofile("main.lua")
		local said = false
		for _, l in ipairs(LOGS) do said = said or l:find("toast: Eyes of Liberty stays off: Unleashed Camera", 1, true) ~= nil end
		eq(said, true, "told, by name")
		local masters = E.player(e, "me")
		E.hook("InputComponent", "update_masters")(function() end, {}, masters, 0.016)
		E.hook("CameraManager", "update")(function() end, CameraManager, 0.016)
		eq(export.active(), false, "the camera stays top-down")
		E.remove()
	end },
}
