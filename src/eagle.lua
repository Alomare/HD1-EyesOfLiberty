-- Eagle-1 visual extension
-- Independent aircraft and client-side flybys

local M = {}

M.UNIT = "eyesofliberty/eagle_01"
M.PACKAGE = "resource_packages/mission_common"
M.ALTITUDE = 20
M.SPEED = 45
M.DURATION = 4
M.SCALE = 0.78
M.ENGINE_FX = "eyesofliberty/eagle/engine_fx"


local function g(name)
    return rawget(_G, name)
end

function M.start(env)
    local aircraft = {}
    local pending = {}
    local waiting = {}

    local function enabled()
        return env.config.get("eagle_flybys") == true
    end

    local function report(message)
        env.log("[Eagle-1] " .. tostring(message))
    end


    local function create_engine_fx(a)
        local W = g("World")
        local U = g("Unit")
        local M4 = g("Matrix4x4")
        local V = g("Vector3")

        a.engine_fx = {}

        if not W.create_particles or not W.link_particles
            or not M4 or not M4.set_translation then
            report("Engine FX: required API unavailable")
            return
        end

        local nozzles = {
            {-1.47370, -5.8140, 3.2851},
            { 1.49105, -5.8140, 3.2851}
        }

        for i, nozzle in ipairs(nozzles) do

            local ok, id = pcall(
                W.create_particles,
                a.world,
                M.ENGINE_FX,
                U.world_position(a.unit, 0)
            )

            if ok and id then
                a.engine_fx[#a.engine_fx + 1] = id

                local linked, err = pcall(function()
                    local m = M4.identity()

                    M4.set_translation(
                        m,
                        V(nozzle[1], nozzle[2], nozzle[3])
                    )

                    W.link_particles(
                        a.world, id, a.unit, 0, m, "destroy"
                    )
                end)


                if not linked then
                    report("Engine FX error: " .. tostring(err))
                    pcall(W.destroy_particles, a.world, id)
                    table.remove(a.engine_fx)
                end
            else
                report("Engine FX creation failed: " .. tostring(id))
            end
        end
    end

    local function remove(world, index)
        local a = table.remove(aircraft, index)

        if a and a.world == world then
            for _, id in ipairs(a.engine_fx or {}) do
                pcall(g("World").destroy_particles, world, id)
            end

            pcall(function()
                if g("Unit").alive(a.unit) then
                    g("World").destroy_unit(world, a.unit)
                end
            end)
        end
    end

    local function remove_all(world)
        for i = #aircraft, 1, -1 do
            remove(world, i)
        end
    end

    local function spawn(view, target)
        local U = g("Unit")
        local W = g("World")
        local V = g("Vector3")
        local Q = g("Quaternion")

        local boot = g("Boot")
        local pm = boot and boot.package_manager

        if not pm or not pm:is_package_online(M.PACKAGE) then
            report("Spawn cancelled: package offline")
            return
        end

        if not U.num_actors or not U.destroy_actor then
            report("Spawn cancelled: physics API unavailable")
            return
        end

        local strafing = target.name == "gameobjects/strafingrun_01"
            or target.name == "gameobjects/strafingrun_02"

        local speed = M.SPEED
        local duration = M.DURATION
        local distance = speed * 0.5

        if target.name == "gameobjects/dive_bomb_01" then
            speed = 65
        end

        local x = target.x - target.dx * distance
        local y = target.y - target.dy * distance
        local altitude = M.ALTITUDE

        if strafing then
            altitude = 8

        end


        local z = target.z + altitude


        local ok, available = pcall(
            W.can_spawn_unit, view.world, M.UNIT
        )

        if not ok or available ~= true then
            report("Independent aircraft unavailable")
            return
        end



        local unit = W.spawn_unit(
            view.world,
            M.UNIT,
            V(x, y, z),
            Q.look(V(target.dx, target.dy, 0), V(0, 0, 1))
        )

        if not unit then
            report("Spawn failed")
            return
        end

        aircraft[#aircraft + 1] = {
            unit = unit,
            world = view.world,
            x = x,
            y = y,
            z = z,
            dx = target.dx,
            dy = target.dy,
            speed = speed,
            duration = duration,
            elapsed = 0,
            climb = strafing and (M.ALTITUDE - altitude) or 0
        }

        for i = U.num_actors(unit) - 1, 0, -1 do
            U.destroy_actor(unit, i)
        end

        U.set_local_scale(
            unit, 0,
            V(M.SCALE, M.SCALE, M.SCALE)
        )

        for i = 0, U.num_meshes(unit) - 1 do
            pcall(
                U.set_mesh_visibility,
                unit, i, false, "shadow_caster"
            )
        end


        create_engine_fx(aircraft[#aircraft])

        report("Aircraft created successfully | Active: " .. #aircraft)
    end

    local function update()
        local view = env.view

        if env.off or not enabled() or not env.api.game.in_mission() then
            remove_all(view and view.world)
            pending = {}
            waiting = {}
            return
        end

        if not view then return end

        local U = g("Unit")
        local V = g("Vector3")
        local W = g("World")

        local queue = pending
        pending = {}

        for _, target in ipairs(queue) do
            if target.world == view.world then
                spawn(view, target)
            end
        end

        local dt = tonumber(g("ENGINE_DT")) or 0.016
        dt = math.max(0, math.min(dt, 0.1))

        for i = #aircraft, 1, -1 do
            local a = aircraft[i]

            if a.world ~= view.world then
                table.remove(aircraft, i)
            elseif not U.alive(a.unit) then
                remove(view.world, i)
            else
                a.elapsed = a.elapsed + dt

                if a.elapsed >= a.duration then
                    remove(view.world, i)
                    report("Flyby completed | Active: " .. #aircraft)
                else
                    local t = math.max(0, math.min(
                        (a.elapsed - 0.5) / 1.5, 1
                    ))

                    local climb = a.climb * t * t * (3 - 2 * t)

                    -- Rapid departure after the attack.
                    local exit_t = math.max(0, math.min(
                        (a.elapsed - 1.0) / 3.0, 1
                    ))

                    local exit_climb = 180 * exit_t * exit_t
                        * exit_t * (2 - exit_t)

                    climb = climb + exit_climb

                    U.teleport_local_position(
                        a.unit, 0,
                        V(
                            a.x + a.dx * a.speed * a.elapsed,
                            a.y + a.dy * a.speed * a.elapsed,
                            a.z + climb
                        )
                    )

                    -- Align aircraft nose with flight trajectory.
                    local vertical_speed =
                        a.climb * 6 * t * (1 - t) / 1.5
                        + 60 * exit_t * exit_t * (6 - 4 * exit_t)

                    local Q = g("Quaternion")

                    local direction = V(
                        a.dx * a.speed,
                        a.dy * a.speed,
                        vertical_speed
                    )

                    direction = V.normalize(direction)

                    U.teleport_local_rotation(
                        a.unit, 0,
                        Q.look(direction, V(0, 0, 1))
                    )

                    W.update_unit(a.world, a.unit)
                end
            end
        end
    end

    obsidian.hook("World", "spawn_unit",
        function(original, world, path, position, rotation, ...)
            local deferred
            pcall(function()
                if env.off or not enabled() then return end
                if not env.api.game.in_mission() then return end
                if not env.view then return end

                local name = tostring(path)


                if name ~= "gameobjects/strafingrun_01"
                    and name ~= "gameobjects/airstrike_01"
                    and name ~= "gameobjects/napalmstrike_01"
                    and name ~= "gameobjects/strafingrun_02"
                    and name ~= "gameobjects/dive_bomb_01" then
                    return
                end

                local V = g("Vector3")

                local Q = g("Quaternion")
                local forward = Q.forward(rotation)
                local dx = V.x(forward)
                local dy = V.y(forward)
                local length = math.sqrt(dx * dx + dy * dy)

                if length < 0.001 then return end

                dx = dx / length
                dy = dy / length


                local target = {
                    name = name,
                    dx = dx,
                    dy = dy,
                    world = world,
                    x = V.x(position),
                    y = V.y(position),
                    z = V.z(position)
                }

                if name == "gameobjects/strafingrun_01"
                    or name == "gameobjects/strafingrun_02" then
                    deferred = target
                else
                    pending[#pending + 1] = target
                end

                report("Air attack detected: " .. name)
            end)

            local unit = original(
                world, path, position, rotation, ...
            )

            if deferred and unit then
                waiting[unit] = deferred
            end

            return unit
        end, env.VIEW)

    obsidian.on_frame(function()
        local ok, err = pcall(update)

        if not ok then
            report("Update error: " .. tostring(err))
            pending = {}
            waiting = {}
            remove_all(env.view and env.view.world)
        end
    end, env.VIEW)

    table.insert(env.on_release, function()
        pending = {}
        waiting = {}
        remove_all(env.view and env.view.world)
    end)

    obsidian.hook("Unit", "flow_event",
        function(original, unit, event, ...)
            if event == "fire_end" then
                local target = waiting[unit]

                if target then
                    waiting[unit] = nil

                    if not env.off and enabled()
                        and env.api.game.in_mission()
                        and env.view
                        and target.world == env.view.world then
                        pending[#pending + 1] = target
                    end
                end
            end

            return original(unit, event, ...)
        end, env.VIEW)

    report("Eagle-1 initialized")
end

return M
