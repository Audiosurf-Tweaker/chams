-- Holographic echo: replay captured parts of the player ship at the current
-- pose, shifted only horizontally by the delayed PlayerLateralOffset history.

local Util = require("chams.util")
local finite = Util.finite
local clamp = Util.clamp
local prepare_batch = tw.dx.prepare_captured_batch
local batch_layout = { vertex = { first = 12, registers = 1 }, pixel = { first = 0, registers = 1 } }

local player_lateral_ch = tw.float_ch("Player", "PlayerLateralOffset")
-- Players/PlayerCar.cgr: copy of Player::CarBodyMotion (#5), i.e. the car
-- road basis *before* a particular model's local hover/beat scaling.
local player_body_motion_ch = tw.matrix_ch("PlayerCar", 138)

-- Do not stack holograms on top of the live ship. Lateral separation is in
-- PlayerLateralOffset units (the lane range is about -1.934 .. +1.934); very
-- close samples fade in and exact copies are skipped.
local ECHO_MIN_DELTA = 0.08
local ECHO_FULL_DELTA = 0.22

local Echo = {}

function Echo.new(env)
    local report = env.report
    local jobs = env.jobs
    local clock = env.clock
    local effects = env.data.effects or {}
    env.data.effects = effects
    local stats = effects.echo or {}
    effects.echo = stats
    stats.samples = stats.samples or 0
    stats.history = 0
    stats.draws = stats.draws or 0
    stats.capture_requests = stats.capture_requests or 0
    stats.mesh_missing = stats.mesh_missing or 0
    stats.near_skipped = stats.near_skipped or 0
    stats.view_shift_unit = nil
    stats.shift_error = ""

    local holo_params = { 1, 1, 1, 1, 1, 0, 1, 0, 0, 0, 0, 0 }
    local echo_style = { 0, 0, 0, 0 }
    local echo_options = {
        transforms = 0,
        vertex = { first = 12, values = echo_style },
        pixel = { first = 0, values = holo_params },
    }
    local shared_pixel = { 1, 0, 1, 0, 0, 0, 0, 0 }
    local batch_options = { transforms = 0, pixel = { first = 1, values = shared_pixel } }
    local world_scratch = {}
    local history = {}
    local instance_values = {}
    local instance_count = 0
    local near_count = 0
    local batch = nil
    local last_sample_time = nil
    local last_interval = nil

    local function read_lateral()
        local ok, lateral = pcall(player_lateral_ch.get, player_lateral_ch)
        if ok then
            if finite(lateral) then return lateral end
        else
            report:issue("echo.lateral",
                "PlayerLateralOffset read failed: " .. tostring(lateral), false)
        end
        return nil
    end

    local function compute_shifts(anchor, current_lateral)
        local next_shifts = {}
        local reason = nil
        if current_lateral == nil or player_body_motion_ch == nil then
            reason = "lateral or PlayerCarMotionCopy unavailable"
        else
            -- handle:get() returns sixteen separate numbers, not one table.
            local ok, basis = pcall(function()
                return { player_body_motion_ch:get() }
            end)
            if not ok or #basis < 16
                or not finite(basis[1]) or not finite(basis[2]) or not finite(basis[3]) then
                reason = ok and "PlayerCarMotionCopy unavailable" or tostring(basis)
            else
                -- Row 0 of PlayerCarMotionCopy is the world-space derivative
                -- of the car's local X axis with respect to PlayerLateralOffset.
                -- Rotate it by the live View to get the view-space shift per
                -- unit offset; it is essentially horizontal.
                local vx, vy, vz = Util.apply_flat(anchor.view,
                    basis[1], basis[2], basis[3], 0)
                stats.view_shift_unit = { vx, vy, vz }
                stats.shift_error = ""
                for index = 1, #history - 1 do
                    local sampled = history[index]
                    if sampled.lateral ~= nil then
                        -- Older positions sit behind the direction of travel.
                        local delta = current_lateral - sampled.lateral
                        next_shifts[#next_shifts + 1] = {
                            age = #history - index,
                            delta = delta,
                            x = vx * delta,
                            y = vy * delta,
                            z = vz * delta,
                        }
                    end
                end
                return next_shifts
            end
        end
        stats.shift_error = reason
        report:issue("echo.shift", "Horizontal echo shift unavailable: " .. tostring(reason), false)
        return next_shifts
    end

    local function capture(state)
        if state.capture_mesh == nil then return end
        stats.capture_requests = stats.capture_requests + 1
        local result = state:capture_mesh("overlay")
        if result < 0 then
            report:fail("echo.capture", "state:capture_mesh", result)
        end
    end

    local function prepare_instances(live, shifts)
        local p = live.params
        local strength = 0.55 + 0.45 * p[5]
        local base_gain = p[4] * (0.45 + 0.55 * p[5]) * 0.95
        holo_params[5], holo_params[9] = strength, clock.time
        shared_pixel[1], shared_pixel[5] = strength, clock.time

        for index = 1, #shifts do
            local shift = shifts[index]
            local separation = math.abs(shift.delta)
            if separation < ECHO_MIN_DELTA then
                near_count = near_count + 1
            else
                local near_gain = clamp(
                    (separation - ECHO_MIN_DELTA) / (ECHO_FULL_DELTA - ECHO_MIN_DELTA), 0, 1)
                local fade = live.echo_fade ^ (shift.age - 1)
                local first = instance_count * 8
                instance_values[first + 1], instance_values[first + 2] = 0, shift.x
                instance_values[first + 3], instance_values[first + 4] = shift.y, shift.z
                instance_values[first + 5], instance_values[first + 6] = p[1], p[2]
                instance_values[first + 7], instance_values[first + 8] = p[3], base_gain * fade * near_gain
                instance_count = instance_count + 1
            end
        end

        if instance_count > 0 and live.echo_batch then
            batch = prepare_batch(instance_count, batch_layout, instance_values)
        end
    end

    local function prepare(live, anchor)
        instance_count, near_count, batch = 0, 0, nil
        if not live.echo_enabled then
            return
        end
        local current_lateral = read_lateral()
        local interval = live.echo_interval
        local due = last_sample_time == nil
            or (clock.time - last_sample_time) >= interval - 0.0001
        if due then
            if last_sample_time ~= nil
                and clock.time - last_sample_time > interval * 3.5 then
                history = {}
            end
            history[#history + 1] = { lateral = current_lateral }
            last_sample_time = clock.time
            stats.samples = stats.samples + 1
            local limit = live.echo_count + 1
            while #history > limit do table.remove(history, 1) end
        end
        stats.history = #history
        prepare_instances(live, compute_shifts(anchor, current_lateral))
    end

    local function draw(state)
        -- A captured mesh exists only for the draw this callback belongs to.
        -- Calling captured_world is the cheap, documented validity check.
        local world = state:captured_world(world_scratch)
        if not world then
            stats.mesh_missing = stats.mesh_missing + 1
            return
        end

        stats.near_skipped = stats.near_skipped + near_count
        if batch ~= nil then
            local pair_result = state:shader_pair(jobs.neon_vs.job, jobs.neon_ps.job, batch_options)
            if pair_result < 0 then
                report:fail("echo.shader", "state:shader_pair", pair_result)
                return
            end
            local draw_result, submitted = state:draw_captured_batch(batch)
            stats.draws = stats.draws + submitted
            if draw_result < 0 then
                report:fail("echo.batch", "captured mesh batch", draw_result)
            end
            return
        end

        for instance = 0, instance_count - 1 do
            local first = instance * 8
            for component = 1, 4 do
                echo_style[component] = instance_values[first + component]
                holo_params[component] = instance_values[first + 4 + component]
            end

            local pair_result = state:shader_pair(jobs.neon_vs.job, jobs.neon_ps.job, echo_options)
            if pair_result < 0 then
                report:fail("echo.shader", "state:shader_pair", pair_result)
                return
            end
            local draw_result = state:draw_captured()
            if draw_result < 0 then
                report:fail("echo.draw", "state:draw_captured", draw_result)
                return
            end
            stats.draws = stats.draws + 1
        end
    end

    local function on_tick(live)
        if not live.enabled or not live.echo_enabled then
            history = {}
            last_sample_time = nil
            instance_count, near_count, batch = 0, 0, nil
            stats.history = 0
            return
        end
        local limit = live.echo_count + 1
        while #history > limit do table.remove(history, 1) end
        if last_interval ~= nil and last_interval ~= live.echo_interval then
            history = {}
            last_sample_time = nil
        end
        last_interval = live.echo_interval
        stats.history = #history
    end

    local function reset()
        history = {}
        last_sample_time = nil
        instance_count, near_count, batch = 0, 0, nil
        stats.history = 0
        stats.view_shift_unit = nil
        stats.shift_error = ""
    end

    return {
        capture = capture,
        prepare = prepare,
        draw = draw,
        on_tick = on_tick,
        reset = reset,
    }
end

return Echo
