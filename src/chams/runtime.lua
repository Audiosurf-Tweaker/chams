-- Chams composition hub.
--
-- It owns no material or effect logic: settings/UI are in ui.lua, shaders and
-- their eight-slot pool in shaders/, materials in materials/, effects in
-- effects/, draw dispatch in pipeline.lua. This file starts the pieces and
-- drives the per-tick lifecycle and diagnostics.

local Catalog = require("chams.shaders.catalog")
local UI = require("chams.ui")
local Report = require("chams.report")
local Materials = require("chams.materials.index")
local BlockAura = require("chams.effects.block_aura")
local PlayerFx = require("chams.effects.player")
local Pipeline = require("chams.pipeline")

local DIAGNOSTICS_VERSION = 21
local DIAGNOSTICS_INTERVAL = 120

local function category_by_id(categories, id)
    for _, category in ipairs(categories) do
        if category.id == id then return category end
    end
    return nil
end

local function start(tab, defs)
    local ui = UI.build(tab, defs, tw.storage.read_json("settings.json"))
    local categories = ui.categories
    local pool = Catalog.pool
    local report = Report.new(DIAGNOSTICS_VERSION)
    local clock = { frame = 0, time = 0 }
    local env = {
        jobs = Catalog.jobs,
        pool = pool,
        report = report,
        clock = clock,
        data = report.data,
    }

    local materials = Materials.new(env)
    local block_category = category_by_id(categories, "blocks")
    local player_category = category_by_id(categories, "player")
    local block_aura = block_category and BlockAura.new(env, block_category) or nil
    local player_fx = player_category and PlayerFx.new(env, player_category) or nil
    local pipeline = Pipeline.new({
        categories = categories,
        materials = materials,
        block_aura = block_aura,
        player_fx = player_fx,
    })
    local target_count = pipeline.subscribe()
    if block_aura then block_aura.subscribe() end
    if player_fx then player_fx.subscribe() end

    local status = tab:text("Preparing glow shaders...")
    local last_status_text = nil
    local function update_status(snapshot)
        local text = UI.status_text(snapshot, target_count)
        if text ~= last_status_text then
            last_status_text = text
            status:set(text)
        end
    end
    update_status(pool:snapshot())

    local function request_shaders()
        pool:begin_tick(1)
        materials.glow.request(pool)
        for _, category in ipairs(categories) do
            materials.neon.request(pool, category)
            materials.crystal.request(pool, category)
            if block_aura then block_aura.request(pool, category) end
            if player_fx then player_fx.request(pool, category) end
        end
    end

    local function write_diagnostics(snapshot)
        report.data.frame = clock.frame
        report.data.settings = ui.effective()
        report.data.shader_pool = snapshot
        local ok, reason = tw.storage.write_json("diagnostics.json", report.data)
        if not ok then
            report:issue("diagnostics.write",
                "could not write diagnostics.json: " .. tostring(reason), false)
        end
    end

    tw.on_tick(function()
        clock.frame = clock.frame + 1
        clock.time = (clock.time + (tw.dt and tw.dt() or 0)) % 3600

        ui.refresh()
        if player_fx then player_fx.on_tick() end
        request_shaders()
        pool:update()

        for _, failed in ipairs(pool:failed()) do
            report:issue("shader." .. failed.name,
                "HLSL compile failed for " .. failed.name .. ": " .. tostring(failed.error),
                true)
        end
        for _, notice in ipairs(report:drain()) do
            local text = "Chams: " .. notice.message
            if notice.fatal then tw.error(text) else tw.warn(text) end
        end

        local snapshot = pool:snapshot()
        update_status(snapshot)
        if clock.frame % DIAGNOSTICS_INTERVAL == 0 then
            write_diagnostics(snapshot)
        end
    end)

    return categories
end

return { start = start }
