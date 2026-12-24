-- Player postprocess coordinator: projects the player anchor once per frame,
-- captures draw meshes, and hands the frame to the Crystal aura and Echo.

local dx = tw.dx
local c = dx.constants
local Util = require("chams.util")
local finite = Util.finite
local Echo = require("chams.effects.echo")
local CrystalAura = require("chams.effects.crystal_aura")

local PlayerFx = {}

local function apply_matrix(matrix, x, y, z, w)
    local m = matrix[0].m
    return x * m[0][0] + y * m[1][0] + z * m[2][0] + w * m[3][0],
           x * m[0][1] + y * m[1][1] + z * m[2][1] + w * m[3][1],
           x * m[0][2] + y * m[1][2] + z * m[2][2] + w * m[3][2],
           x * m[0][3] + y * m[1][3] + z * m[2][3] + w * m[3][3]
end

function PlayerFx.new(env, category)
    local report = env.report
    local jobs = env.jobs
    local clock = env.clock
    local effects = env.data.effects or {}
    env.data.effects = effects
    local stats = effects.player or {}
    effects.player = stats
    stats.post_calls = stats.post_calls or 0
    stats.anchor_missing = stats.anchor_missing or 0

    local echo = Echo.new(env)
    local crystal_aura = CrystalAura.new(env)
    local world = dx.structs.matrix()
    local view = dx.structs.matrix()
    local projection = dx.structs.matrix()
    local recorded_frame = nil

    local function project_origin(device)
        if device == nil or device.lpVtbl.GetTransform == nil then return nil end
        local hr = device.lpVtbl.GetTransform(device, c.TRANSFORM_WORLD, world)
        if hr < 0 then
            report:fail("player.anchor", "GetTransform(WORLD)", hr)
            return nil
        end
        hr = device.lpVtbl.GetTransform(device, c.TRANSFORM_VIEW, view)
        if hr < 0 then
            report:fail("player.anchor", "GetTransform(VIEW)", hr)
            return nil
        end
        hr = device.lpVtbl.GetTransform(device, c.TRANSFORM_PROJECTION, projection)
        if hr < 0 then
            report:fail("player.anchor", "GetTransform(PROJECTION)", hr)
            return nil
        end

        local x, y, z, w = apply_matrix(world, 0, 0, 0, 1)
        x, y, z, w = apply_matrix(view, x, y, z, w)
        x, y, z, w = apply_matrix(projection, x, y, z, w)
        if not finite(w) or w <= 0.0001 then return nil end

        local view_flat = {}
        local matrix = view[0].m
        for row = 0, 3 do
            for col = 0, 3 do
                view_flat[row * 4 + col + 1] = matrix[row][col]
            end
        end
        return x / w, y / w, z / w, view_flat
    end

    local function on_geometry(cat, state, pass, device)
        if category == nil or cat ~= category or not cat.live.enabled then return end
        local live = cat.live
        if live.echo_enabled or (live.material == "crystal" and live.crystal_halo) then
            local ax, ay, az, view_flat = project_origin(device)
            if ax ~= nil then
                local result = state:set_postprocess_data({
                    ax = ax, ay = ay, az = az, view = view_flat,
                })
                if result < 0 then
                    report:fail("player.anchor_data", "state:set_postprocess_data", result)
                end
            end
        end
        if live.echo_enabled and pass == "main" then
            echo.capture(state)
        end
    end

    local function additive_state(state)
        local hr = state:render_state(c.ALPHABLENDENABLE, 1)
        if hr < 0 then report:fail("player_fx.blend", "render_state", hr); return false end
        hr = state:render_state(c.SRCBLEND, c.BLEND_ONE)
        if hr < 0 then report:fail("player_fx.blend", "render_state", hr); return false end
        hr = state:render_state(c.DESTBLEND, c.BLEND_ONE)
        if hr < 0 then report:fail("player_fx.blend", "render_state", hr); return false end
        hr = state:render_state(c.BLENDOP, c.BLENDOP_ADD)
        if hr < 0 then report:fail("player_fx.blend", "render_state", hr); return false end
        return true
    end

    local function on_postprocess(state)
        if category == nil or not category.live.enabled then return end
        local live = category.live
        stats.post_calls = stats.post_calls + 1

        local first_this_frame = recorded_frame ~= clock.frame
        local anchor = nil
        if first_this_frame then
            anchor = state:postprocess_data()
            if type(anchor) ~= "table" or not finite(anchor.ax)
                or not finite(anchor.ay) or not finite(anchor.az)
                or anchor.az < 0.0 or anchor.az > 1.0 then
                stats.anchor_missing = stats.anchor_missing + 1
                return
            end
            recorded_frame = clock.frame
            echo.prepare(live, anchor)
        end

        local want_echo = live.echo_enabled
        local want_halo = first_this_frame and live.material == "crystal"
            and live.crystal_halo
        if not want_echo and not want_halo then return end
        if not jobs.neon_vs.ready or not jobs.neon_ps.ready then return end
        if not additive_state(state) then return end

        if want_halo then
            if not crystal_aura.draw(state, live, anchor) then return end
        end
        if want_echo then
            echo.draw(state)
        end
    end

    local function on_tick()
        if category ~= nil then echo.on_tick(category.live) end
    end

    local function request(pool, cat)
        if category == nil or cat ~= category or not cat.live.enabled then return end
        local live = cat.live
        if live.echo_enabled or (live.material == "crystal" and live.crystal_halo) then
            pool:want("neon_vs")
            pool:want("neon_ps")
        end
    end

    local function reset()
        recorded_frame = nil
        echo.reset()
    end

    local function subscribe()
        if category == nil then return end
        local seen_targets = {}
        local postprocess_missing = false
        for _, entry in ipairs(category.def.targets) do
            for _, index in ipairs(entry.indices) do
                local key = entry.group .. "#" .. tostring(index)
                if not seen_targets[key] then
                    seen_targets[key] = true
                    local channel = dx.object3d_ch(entry.group, index)
                    if channel.on_postprocess then
                        channel:on_postprocess(on_postprocess)
                    else
                        postprocess_missing = true
                    end
                end
            end
        end
        if postprocess_missing then
            report:issue("player.postprocess",
                "on_postprocess is missing on a player Object3DChannel", false)
        end
        if tw.on_state then
            tw.on_state(function(state)
                if state ~= "ready" then reset() end
            end)
        end
    end

    return {
        on_geometry = on_geometry,
        on_tick = on_tick,
        request = request,
        subscribe = subscribe,
    }
end

return PlayerFx
