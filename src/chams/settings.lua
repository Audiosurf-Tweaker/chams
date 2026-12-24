-- Settings model and schema migration.
--
-- Schema 4 stores one table per category. Older schemas had global Touch/
-- Brightness/Opacity and a per-category enabled map; those values become the
-- starting values of every new per-category config. The old blocks_solid hack
-- is intentionally not carried over: blocks start with their own translucent
-- glow and can switch material inside their own group.

local Util = require("chams.util")
local finite = Util.finite
local clamp = Util.clamp

local Settings = {}
Settings.SCHEMA = 4

local MAX_COLOR = 0xFFFFFFFF
local DEFAULT_TINT = MAX_COLOR
local DEFAULT_OPACITY = 0.55
local DEFAULT_BRIGHTNESS = 1.8

local function valid_tint(value)
    return finite(value) and value >= 0 and value <= MAX_COLOR
        and value == math.floor(value)
end

local function has_material(def, id)
    for _, material in ipairs(def.materials or {}) do
        if material.id == id then return true end
    end
    return false
end

local function normalize_extra(spec, value)
    if spec.kind == "toggle" then
        return value ~= false and value ~= 0
    end
    if not finite(value) then return spec.default end
    value = clamp(value, spec.min or value, spec.max or value)
    if spec.integer then
        value = math.floor(value + 0.5)
    end
    return value
end

Settings.normalize_extra = normalize_extra

local function default_config(def)
    local d = def.defaults or {}
    local material = d.material or "glow"
    if def.materials and not has_material(def, material) then
        material = def.materials[1].id
    end
    local cfg = {
        enabled = def.default_enabled ~= false,
        tint = valid_tint(d.tint) and d.tint or DEFAULT_TINT,
        opacity = finite(d.opacity) and clamp(d.opacity, 0.05, 1.0) or DEFAULT_OPACITY,
        brightness = finite(d.brightness) and clamp(d.brightness, 0.5, 4.0) or DEFAULT_BRIGHTNESS,
        material = material,
    }
    for _, spec in ipairs(def.extras or {}) do
        cfg[spec.key] = normalize_extra(spec, spec.default)
    end
    return cfg
end

function Settings.load(defs, stored)
    if type(stored) ~= "table" then stored = {} end
    local legacy = stored.schema ~= Settings.SCHEMA
    local legacy_categories = type(stored.categories) == "table" and stored.categories or {}
    local categories = {}

    for _, def in ipairs(defs) do
        local cfg = default_config(def)
        if legacy then
            if stored.enabled ~= nil then
                cfg.enabled = stored.enabled ~= false and stored.enabled ~= 0
            end
            if valid_tint(stored.tint) then cfg.tint = stored.tint end
            if finite(stored.opacity) then cfg.opacity = clamp(stored.opacity, 0.05, 1.0) end
            if finite(stored.brightness) then cfg.brightness = clamp(stored.brightness, 0.5, 4.0) end
            local enabled = legacy_categories[def.id]
            if enabled ~= nil then cfg.enabled = enabled ~= false and enabled ~= 0 end
        else
            local saved = type(stored.categories) == "table" and stored.categories[def.id] or nil
            if type(saved) == "table" then
                if saved.enabled ~= nil then
                    cfg.enabled = saved.enabled ~= false and saved.enabled ~= 0
                end
                if valid_tint(saved.tint) then cfg.tint = saved.tint end
                if finite(saved.opacity) then cfg.opacity = clamp(saved.opacity, 0.05, 1.0) end
                if finite(saved.brightness) then cfg.brightness = clamp(saved.brightness, 0.5, 4.0) end
                if def.materials and has_material(def, saved.material) then
                    cfg.material = saved.material
                end
                for _, spec in ipairs(def.extras or {}) do
                    local value = saved[spec.key]
                    if value ~= nil then
                        cfg[spec.key] = normalize_extra(spec, value)
                    end
                end
            end
        end
        if not def.materials then cfg.material = "glow" end
        categories[def.id] = cfg
    end
    return categories
end

return Settings
