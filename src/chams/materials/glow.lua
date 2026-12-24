-- Shared fixed-function glow path used by translucent/solid materials and as
-- the fallback when a custom material or shader pair is unavailable.

local C = tw.dx.constants

-- D3D9 texture-stage values not named in tw.dx.constants.
local TOP_MODULATE4X = 6
local TA_CURRENT = 1

local FFP_JOBS = { "flat", "modulate", "modulate2x", "modulate4x", "subtract" }

local Glow = {}

function Glow.new(env)
    local jobs = env.jobs
    local report = env.report
    local stats = env.data.materials
    local blend_probe = tw.dx.structs.dword()

    local function is_lit_arg(value)
        return value == C.TA_DIFFUSE or value == TA_CURRENT
    end

    -- Return the shader variant that reproduces this fixed-function texture stage.
    local function choose(stage, group, index)
        if stage == nil or not stage.texture_bound or stage.color_op == C.TOP_DISABLE then
            return jobs.flat
        end

        local op = stage.color_op
        local a1, a2 = stage.color_arg1, stage.color_arg2

        if op == C.TOP_MODULATE then
            return jobs.modulate
        elseif op == C.TOP_MODULATE2X then
            return jobs.modulate2x
        elseif op == TOP_MODULATE4X then
            return jobs.modulate4x
        elseif op == C.TOP_SUBTRACT then
            if is_lit_arg(a1) and a2 == C.TA_TEXTURE then
                return jobs.subtract
            end
        end

        -- Operation not reproduced exactly: keep the surface's lit colour and
        -- texture with MODULATE as a safe fallback (known case: one static-part
        -- surface using BUMPENVMAPLUMINANCE, op 22).
        local key = tostring(op)
        stats.unknown_ops[key] = (stats.unknown_ops[key] or 0) + 1
        if stats.first_unknown == "" then
            stats.first_unknown = string.format("op=%s args=%s,%s at %s#%s",
                tostring(op), tostring(a1), tostring(a2), tostring(group), tostring(index))
        end
        return jobs.modulate
    end

    -- Decide whether the game's blend/depth state is already the right one.
    local function keep_stock(category, live, device)
        local fully_opaque = live.params[5] >= 0.999
        if category.def.materials and live.material == "aura" then
            -- Neon's core must stay opaque: a truly translucent core would
            -- still write stock depth and hide the road behind its faint
            -- pixels. Opacity drives the shells.
            return true
        elseif fully_opaque then
            -- At 100% opacity there is nothing to blend: leave the game's
            -- original blend and depth-write state in place.
            return true
        elseif category.def.materials and live.material == "solid" then
            if device then
                local hr = device.lpVtbl.GetRenderState(device, C.ALPHABLENDENABLE, blend_probe)
                if hr >= 0 then
                    return blend_probe[0] == 0
                end
                report:fail("glow.stock_blend", "GetRenderState(ALPHABLENDENABLE)", hr)
            end
            return true
        end
        return false
    end

    local function draw(state, category, info, keep_stock_state)
        local live = category.live
        local result = state:shader(info.job)
        if result < 0 then
            report:fail("glow.shader", "state:shader", result)
            return
        end

        local params = keep_stock_state and live.solid_params or live.params
        result = state:shader_constants("pixel", 0, params)
        if result < 0 then
            report:fail("glow.constants", "state:shader_constants", result)
            return
        end

        if not keep_stock_state then
            result = state:render_state(C.ALPHABLENDENABLE, 1)
            if result < 0 then
                report:fail("glow.blend", "render_state", result)
                return
            end
            result = state:render_state(C.SRCBLEND, C.BLEND_SRCALPHA)
            if result < 0 then
                report:fail("glow.blend", "render_state", result)
                return
            end
            result = state:render_state(C.DESTBLEND, C.BLEND_INVSRCALPHA)
            if result < 0 then
                report:fail("glow.blend", "render_state", result)
                return
            end
            result = state:render_state(C.BLENDOP, C.BLENDOP_ADD)
            if result < 0 then
                report:fail("glow.blend", "render_state", result)
                return
            end
        end

        report:applied(category.id, info.name)
    end

    local function request(pool)
        for _, name in ipairs(FFP_JOBS) do pool:want(name) end
    end

    return {
        choose = choose,
        keep_stock = keep_stock,
        draw = draw,
        request = request,
    }
end

return Glow
