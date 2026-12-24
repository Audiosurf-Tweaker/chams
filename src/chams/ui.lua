-- Chams tab: generic category controls plus live material/effect parameters.

local Settings = require("chams.settings")

local DEFAULT_BRIGHTNESS = 1.8
local DEFAULT_OPACITY = 0.55

local UI = {}

local function new_live(cfg, def)
    local live = {
        enabled = cfg.enabled,
        material = cfg.material,
        params = { 1, 1, 1, DEFAULT_BRIGHTNESS, DEFAULT_OPACITY, 0, 0, 0 },
        solid_params = { 1, 1, 1, DEFAULT_BRIGHTNESS, 1, 0, 0, 0 },
        neon_params = { 1, 1, 1, DEFAULT_BRIGHTNESS, DEFAULT_OPACITY, 0, 0, 0, 0, 0, 0, 0 },
        neon_vertex = { 0, 0, 0, 0 },
    }
    for _, spec in ipairs(def.extras or {}) do
        live[spec.key] = cfg[spec.key]
    end
    live.neon_options = {
        transforms = 0,
        vertex = { first = 12, values = live.neon_vertex },
        pixel = { first = 0, values = live.neon_params },
    }
    return live
end

local function wire(categories, on_change)
    for _, cat in ipairs(categories) do
        local ui = cat.ui
        for _, control in pairs(ui) do
            control:on_change(on_change)
        end
    end
end

local function add_extra(group, spec, options)
    if spec.kind == "toggle" then return group:toggle(options)
    elseif spec.kind == "slider" then return group:slider(options)
    elseif spec.kind == "number" then return group:number(options)
    elseif spec.kind == "color" then return group:color(options)
    elseif spec.kind == "choice" then return group:choice(options)
    end
    error("Chams: unknown extra setting kind " .. tostring(spec.kind))
end

function UI.build(tab, defs, stored)
    local saved = Settings.load(defs, stored)
    local categories = {}

    tab:text("Every category below owns its material settings. Changing one group never changes another. Track blocks are the first group with a material choice; more material types can be added per group later.")

    for _, def in ipairs(defs) do
        local cfg = saved[def.id]
        local cat = { id = def.id, def = def }
        local group = tab:group { label = def.label }
        local ui = {}

        ui.enabled = group:toggle {
            label = "Enabled",
            value = cfg.enabled,
            tooltip = "Draw this category with its own material settings.",
        }

        if def.materials then
            local labels = {}
            local by_label = {}
            local current = labels[1]
            for i, material in ipairs(def.materials) do
                labels[i] = material.label
                by_label[material.label] = material.id
                if material.id == cfg.material then current = material.label end
            end
            cat.material_by_label = by_label
            ui.material = group:choice {
                label = "Material",
                options = labels,
                value = current,
                tooltip = "The material for this category only.",
            }
        end

        ui.opacity = group:slider {
            label = "Opacity",
            min = 0.05,
            max = 1.0,
            value = cfg.opacity,
            tooltip = "Transparency of this category's glow.",
        }
        ui.brightness = group:slider {
            label = "Brightness",
            min = 0.5,
            max = 4.0,
            value = cfg.brightness,
            tooltip = "Brightness of this category's glow colour.",
        }
        ui.tint = group:color {
            label = "Tint",
            value = cfg.tint,
            tooltip = "Multiplies this category's colours. White keeps them unchanged.",
        }

        for _, spec in ipairs(def.extras or {}) do
            local options = {
                label = spec.label,
                value = cfg[spec.key],
                tooltip = spec.tooltip,
            }
            if spec.kind == "number" or spec.kind == "slider" then
                options.min = spec.min
                options.max = spec.max
            end
            ui[spec.key] = add_extra(group, spec, options)
        end

        cat.ui = ui
        cat.live = new_live(cfg, def)
        categories[#categories + 1] = cat
    end

    local function save_settings()
        local out = { schema = Settings.SCHEMA, categories = {} }
        for _, cat in ipairs(categories) do
            local ui = cat.ui
            local material = "glow"
            if cat.def.materials then
                local chosen = ui.material:get()
                material = cat.material_by_label[chosen.text] or cat.live.material
            end
            local saved_category = {
                enabled = ui.enabled:get(),
                tint = ui.tint:get(),
                opacity = ui.opacity:get(),
                brightness = ui.brightness:get(),
                material = material,
            }
            for _, spec in ipairs(cat.def.extras or {}) do
                saved_category[spec.key] = ui[spec.key]:get()
            end
            out.categories[cat.id] = saved_category
        end
        local ok, reason = tw.storage.write_json("settings.json", out)
        if not ok then
            tw.warn("Chams: could not save settings: " .. tostring(reason))
        end
    end

    local function on_setting_change(_, committed)
        if committed then save_settings() end
    end

    wire(categories, on_setting_change)

    local function refresh_live()
        for _, cat in ipairs(categories) do
            local ui = cat.ui
            local live = cat.live
            live.enabled = ui.enabled:get()

            local tint = ui.tint:get()
            local values = live.params
            values[1] = (tint % 256) / 255
            values[2] = (math.floor(tint / 256) % 256) / 255
            values[3] = (math.floor(tint / 65536) % 256) / 255
            values[4] = ui.brightness:get()
            values[5] = ui.opacity:get()

            local solid = live.solid_params
            solid[1], solid[2], solid[3], solid[4] = values[1], values[2], values[3], values[4]
            solid[5] = 1

            if ui.material then
                local chosen = ui.material:get()
                live.material = cat.material_by_label[chosen.text]
                    or cat.def.defaults.material or "ghost"
            else
                live.material = "glow"
            end
            for _, spec in ipairs(cat.def.extras or {}) do
                live[spec.key] = Settings.normalize_extra(spec, ui[spec.key]:get())
            end
        end
    end

    refresh_live()

    local function effective()
        local out = {}
        for _, cat in ipairs(categories) do
            local live = cat.live
            local entry = {
                enabled = live.enabled,
                material = tostring(live.material),
                opacity = live.params[5],
                brightness = live.params[4],
                tint_r = live.params[1],
                tint_g = live.params[2],
                tint_b = live.params[3],
            }
            for _, spec in ipairs(cat.def.extras or {}) do
                entry[spec.key] = live[spec.key]
            end
            out[cat.id] = entry
        end
        return out
    end

    return {
        categories = categories,
        refresh = refresh_live,
        effective = effective,
    }
end

function UI.status_text(snapshot, target_count)
    local state = snapshot
    local ready, wanted, pending = state.ready, state.wanted, state.pending
    local failed = #state.failed
    if wanted == 0 then
        return string.format("Preparing glow shaders... Targets: %d.", target_count)
    elseif pending > 0 or (ready < wanted and state.starved == 0 and failed == 0) then
        return string.format("Preparing glow shaders... %d/%d ready, %d/%d cached. Targets: %d.",
            ready, wanted, state.resident, state.limit, target_count)
    elseif failed == 0 then
        return string.format("Shaders ready: %d/%d active, %d/%d cached. Targets: %d.",
            ready, wanted, state.resident, state.limit, target_count)
    end
    return string.format("Shaders: %d ready, %d failed. See the Scripts tab.", ready, failed)
end

return UI
