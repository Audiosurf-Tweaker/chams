-- Ordinary world geometry pipeline: filter the draw, give effects their early
-- hooks, then let a custom material or the shared glow path take the draw.

local dx = tw.dx
local c = dx.constants

local TOP_MODULATE4X = 6
local TOP_ADDSMOOTH = 11

local Pipeline = {}

function Pipeline.new(opts)
    local materials = opts.materials
    local block_aura = opts.block_aura
    local player_fx = opts.player_fx

    local function make_handler(category, target_group, target_index)
        return function(device, state)
            local live = category.live
            if not live.enabled then return end

            local pass = state:render_pass()
            if pass == nil then return end
            -- Road, blocks, scenery and squid report "unknown" during the run
            -- while the player reports main/radial/reflection/bloom. They are
            -- still the subscribed world meshes, so accept main and unknown.
            if pass ~= "main" and pass ~= "unknown" then return end

            local geometry_group, geometry_index = nil, nil
            if materials.neon.applies(live) then
                geometry_group, geometry_index = state:geometry()
            end

            local aura_r, aura_g, aura_b = nil, nil, nil
            if block_aura then
                aura_r, aura_g, aura_b = block_aura.on_geometry(category, state,
                    geometry_group, geometry_index, target_index)
            end

            if player_fx then
                player_fx.on_geometry(category, state, pass, device, target_group, target_index)
            end

            local stage = state:texture_stage(0)
            if stage ~= nil and stage.texture_bound then
                local next_stage = state:texture_stage(1)
                if next_stage ~= nil and next_stage.color_op ~= nil
                    and next_stage.color_op ~= c.TOP_DISABLE then
                    return
                end
            end

            if materials.crystal.applies(category, live) then
                if materials.crystal.queue(state, category) then return end
            elseif materials.neon.applies(live) then
                if materials.neon.queue(state, category,
                    geometry_group, geometry_index, aura_r, aura_g, aura_b) then
                    return
                end
            end

            local group, index = nil, nil
            if stage ~= nil and stage.texture_bound then
                local op = stage.color_op
                if op ~= c.TOP_MODULATE and op ~= c.TOP_MODULATE2X
                    and op ~= TOP_MODULATE4X and op ~= c.TOP_ADDSIGNED
                    and op ~= c.TOP_SUBTRACT and op ~= TOP_ADDSMOOTH then
                    group, index = state:geometry()
                end
            end

            local info = materials.glow.choose(stage, group, index)
            if not info or not info.ready then return end
            local keep_stock = materials.glow.keep_stock(category, live, device)
            materials.glow.draw(state, category, info, keep_stock)
        end
    end

    local function subscribe()
        local count = 0
        for _, category in ipairs(opts.categories) do
            for _, entry in ipairs(category.def.targets) do
                for _, index in ipairs(entry.indices) do
                    local handler = make_handler(category, entry.group, index)
                    dx.object3d_ch(entry.group, index):on_geometry(handler)
                    count = count + 1
                end
            end
        end
        return count
    end

    return { subscribe = subscribe }
end

return Pipeline
