-- Instanced baked holographic echo.
--
-- Two independent cars can share one model in Double Vision. Instance 0 is
-- the primary car and reads PlayerLateralOffset; instance 1 is its clone and
-- reads CloneLateralOffset. Each has its own sampled history and instance
-- batch, while BakedEcho owns the shared geometry and tells us when a root
-- can draw. All copies of one chunk for one car are one hardware-instanced draw.

local Util = require("chams.util")
local finite = Util.finite
local clamp = Util.clamp
local prepare_instances = tw.dx.prepare_instances
-- TEXCOORD3 = { inflation, view_x, view_y, view_z }
-- TEXCOORD4 = { tint_r, tint_g, tint_b, gain }
local instance_layout = { [3] = 4, [4] = 4 }

local player_lateral_ch = tw.float_ch("Player", "PlayerLateralOffset")
local clone_lateral_ch = tw.float_ch("Player", "CloneLateralOffset")
-- Players/PlayerCar.cgr: copy of Player::CarBodyMotion (#5), i.e. the car
-- road basis *before* a particular model's local hover/beat scaling.
local player_body_motion_ch = tw.matrix_ch("PlayerCar", 138)

-- Do not stack holograms on top of the live ship. Lateral separation is in
-- lateral-offset units; very close samples fade in and exact copies are skipped.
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
    stats.clone_history = 0
    stats.draws = stats.draws or 0
    stats.copies = stats.copies or 0
    stats.near_skipped = stats.near_skipped or 0
    stats.capture_requests = stats.capture_requests or 0
    stats.draw_failures = stats.draw_failures or 0
    stats.view_shift_unit = nil
    stats.shift_error = ""

    -- c1 = hologram strength / mode, c2 = animation time. Color and view
    -- offset are per-instance vertex attributes forwarded by the instanced
    -- neon pixel shader.
    local shared_pixel = { 1, 0, 1, 0, 0, 0, 0, 0 }
    local batch_options = { transforms = 0, pixel = { first = 1, values = shared_pixel } }

    local function new_slot(handle, key)
        return {
            handle = handle,
            key = key,
            history = {},
            last_sample_time = nil,
            last_interval = nil,
            values = {},
            count = 0,
            near = 0,
            instances = nil,
        }
    end
    local slots = {
        new_slot(player_lateral_ch, "echo.lateral"),
        new_slot(clone_lateral_ch, "echo.clone_lateral"),
    }

    local function read_lateral(slot)
        local ok, lateral = pcall(slot.handle.get, slot.handle)
        if ok then
            if finite(lateral) then return lateral end
        else
            report:issue(slot.key, "Player lateral read failed: " .. tostring(lateral), false)
        end
        return nil
    end

    local function compute_shifts(slot, anchor, current_lateral)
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
                -- unit offset; it is essentially horizontal. Both Double Vision
                -- cars share the road's lateral axis; only their offsets differ.
                local vx, vy, vz = Util.apply_flat(anchor.view,
                    basis[1], basis[2], basis[3], 0)
                stats.view_shift_unit = { vx, vy, vz }
                stats.shift_error = ""
                for index = 1, #slot.history - 1 do
                    local sampled = slot.history[index]
                    if sampled.lateral ~= nil then
                        -- Older positions sit behind the direction of travel.
                        local delta = current_lateral - sampled.lateral
                        next_shifts[#next_shifts + 1] = {
                            age = #slot.history - index,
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

    local function prepare_rows(slot, live, shifts)
        local p = live.params
        local strength = 0.55 + 0.45 * p[5]
        local base_gain = p[4] * (0.45 + 0.55 * p[5]) * 0.95
        shared_pixel[1], shared_pixel[5] = strength, clock.time

        for index = 1, #shifts do
            local shift = shifts[index]
            local separation = math.abs(shift.delta)
            if separation < ECHO_MIN_DELTA then
                slot.near = slot.near + 1
            else
                local near_gain = clamp(
                    (separation - ECHO_MIN_DELTA) / (ECHO_FULL_DELTA - ECHO_MIN_DELTA), 0, 1)
                local fade = live.echo_fade ^ (shift.age - 1)
                local first = slot.count * 8
                slot.values[first + 1], slot.values[first + 2] = 0, shift.x
                slot.values[first + 3], slot.values[first + 4] = shift.y, shift.z
                slot.values[first + 5], slot.values[first + 6] = p[1], p[2]
                slot.values[first + 7], slot.values[first + 8] = p[3], base_gain * fade * near_gain
                slot.count = slot.count + 1
            end
        end

        if slot.count > 0 then
            local used = slot.count * 8
            for i = #slot.values, used + 1, -1 do slot.values[i] = nil end
            slot.instances = prepare_instances(slot.count, instance_layout, slot.values)
            if slot.instances == nil then
                report:issue("echo.instances",
                    "tw.dx.prepare_instances did not return a batch", false)
            end
        else
            slot.instances = nil
        end
    end

    local function prepare(live, anchor, instance)
        local slot = slots[instance + 1]
        slot.count, slot.near, slot.instances = 0, 0, nil
        if not live.echo_enabled then return end
        local current_lateral = read_lateral(slot)
        local interval = live.echo_interval
        local due = slot.last_sample_time == nil
            or (clock.time - slot.last_sample_time) >= interval - 0.0001
        if due then
            if slot.last_sample_time ~= nil
                and clock.time - slot.last_sample_time > interval * 3.5 then
                slot.history = {}
            end
            slot.history[#slot.history + 1] = { lateral = current_lateral }
            slot.last_sample_time = clock.time
            stats.samples = stats.samples + 1
            local limit = live.echo_count + 1
            while #slot.history > limit do table.remove(slot.history, 1) end
        end
        stats.history = #slots[1].history
        stats.clone_history = #slots[2].history
        prepare_rows(slot, live, compute_shifts(slot, anchor, current_lateral))
        stats.near_skipped = stats.near_skipped + slot.near
    end

    local function draw_baked(state, mesh, instance)
        local slot = slots[instance + 1]
        if slot.count == 0 then return true end
        if slot.instances == nil then return nil end
        if not jobs.echo_vs.ready or not jobs.echo_ps.ready then return nil end

        local result = state:shader_pair(jobs.echo_vs.job, jobs.echo_ps.job, batch_options)
        if result >= 0 then result = state:draw_mesh_instanced(mesh, slot.instances) end
        if result < 0 then
            stats.draw_failures = stats.draw_failures + 1
            report:fail("echo.draw", "instanced baked echo draw", result)
            return false
        end

        stats.draws = stats.draws + 1
        stats.copies = stats.copies + slot.count
        return true
    end

    local function on_tick(live)
        for _, slot in ipairs(slots) do
            if not live.enabled or not live.echo_enabled then
                slot.history = {}
                slot.last_sample_time = nil
                slot.count, slot.near, slot.instances = 0, 0, nil
            else
                local limit = live.echo_count + 1
                while #slot.history > limit do table.remove(slot.history, 1) end
                if slot.last_interval ~= nil and slot.last_interval ~= live.echo_interval then
                    slot.history = {}
                    slot.last_sample_time = nil
                end
                slot.last_interval = live.echo_interval
            end
        end
        stats.history = #slots[1].history
        stats.clone_history = #slots[2].history
    end

    local function reset()
        for _, slot in ipairs(slots) do
            slot.history = {}
            slot.last_sample_time = nil
            slot.last_interval = nil
            slot.count, slot.near, slot.instances = 0, 0, nil
        end
        stats.history = 0
        stats.clone_history = 0
        stats.view_shift_unit = nil
        stats.shift_error = ""
    end

    return {
        capture = capture,
        prepare = prepare,
        draw_baked = draw_baked,
        on_tick = on_tick,
        reset = reset,
    }
end

return Echo
