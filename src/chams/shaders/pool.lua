-- Logical shader jobs mapped onto the fixed eight-handle budget.
--
-- The plugin's job API only lets a script retain eight ShaderJob handles.
-- Materials are defined here as logical shaders instead: any number may be
-- declared, the active ones are requested each tick, and the pool keeps the
-- highest-priority working set resident. Cold shaders are cancelled to make
-- room and transparently compiled again when their material is selected.

local ShaderPool = {}
ShaderPool.__index = ShaderPool

local function new(limit)
    return setmetatable({
        limit = limit or 8,
        defs = {},
        names = {},
        clock = 0,
        stats = {
            definitions = 0,
            resident = 0,
            ready = 0,
            pending = 0,
            wanted = 0,
            evictions = 0,
            starved = 0,
            last_error = "",
        },
    }, ShaderPool)
end

function ShaderPool:define(name, source, profile, priority)
    assert(self.defs[name] == nil, "duplicate shader definition " .. tostring(name))
    local info = {
        name = name,
        source = source,
        profile = profile,
        priority = priority or 50,
        status = "idle",
        ready = false,
        job = nil,
        error = nil,
        wanted = false,
        last_requested = 0,
    }
    self.defs[name] = info
    self.names[#self.names + 1] = name
    self.stats.definitions = self.stats.definitions + 1
    return info
end

function ShaderPool:begin_tick(delta)
    self.clock = self.clock + (delta or 1)
    for _, name in ipairs(self.names) do
        self.defs[name].wanted = false
    end
end

function ShaderPool:want(name, priority)
    local info = self.defs[name]
    if info == nil then return nil end
    info.wanted = true
    if priority ~= nil then info.priority = priority end
    info.last_requested = self.clock
    return info
end

function ShaderPool:release(info, count_eviction)
    if info.job ~= nil then
        local ok, result = pcall(function() return info.job:cancel() end)
        if not ok and self.stats.last_error == "" then
            self.stats.last_error = tostring(result)
        end
        info.job = nil
    end
    info.ready = false
    info.status = "idle"
    if count_eviction then
        self.stats.evictions = self.stats.evictions + 1
    end
end

function ShaderPool:update()
    -- First advance compilations that were submitted on earlier ticks.
    for _, name in ipairs(self.names) do
        local info = self.defs[name]
        if info.job ~= nil and info.status == "pending" then
            local state, message = info.job:poll()
            if state == "ready" then
                info.status = "ready"
                info.ready = true
                info.error = message
            elseif state == "failed" or state == "cancelled" then
                info.status = "failed"
                info.ready = false
                info.error = message or ("shader compiler state: " .. tostring(state))
                self:release(info, false)
                info.status = "failed"
            end
        end
    end

    local active = {}
    for _, name in ipairs(self.names) do
        local info = self.defs[name]
        if info.wanted and info.status ~= "failed" then
            active[#active + 1] = info
        end
    end
    table.sort(active, function(a, b)
        if a.priority ~= b.priority then return a.priority > b.priority end
        if a.last_requested ~= b.last_requested then return a.last_requested > b.last_requested end
        return a.name < b.name
    end)

    local keep = {}
    for index = 1, math.min(#active, self.limit) do
        keep[active[index].name] = true
    end

    -- Jobs outside the selected working set are evicted; those are either
    -- cold or below the active priority cut and will recompile on demand.
    for _, name in ipairs(self.names) do
        local info = self.defs[name]
        if info.job ~= nil and not keep[name] then
            self:release(info, true)
        end
    end

    local resident = 0
    for _, name in ipairs(self.names) do
        if self.defs[name].job ~= nil then resident = resident + 1 end
    end

    for _, info in ipairs(active) do
        if keep[info.name] and info.job == nil and info.status ~= "failed" then
            if resident >= self.limit then
                -- This can only happen when the wanted working set exceeds
                -- the physical limit. Leave the lower-priority logical job
                -- unloaded; its material sees nil from job() and falls back.
                break
            end
            local job, reason = tw.dx.compile_shader(info.source, { profile = info.profile })
            if job ~= nil then
                info.job = job
                info.status = "pending"
                info.ready = false
                info.error = nil
                resident = resident + 1
            else
                -- Immediate submission failures are commonly transient
                -- (another script/compiler still owns the shared slot).
                -- Keep the logical shader retryable; a real compiler error
                -- arrives asynchronously as poll() == "failed".
                info.status = "idle"
                info.ready = false
                info.error = reason or "could not submit shader"
                self.stats.last_error = info.name .. ": " .. tostring(info.error)
            end
        end
    end

    local ready, pending, wanted, starved = 0, 0, 0, math.max(0, #active - self.limit)
    for _, info in ipairs(active) do
        wanted = wanted + 1
        if info.ready then
            ready = ready + 1
        elseif info.status == "pending" then
            pending = pending + 1
        end
    end
    local r = self.stats
    r.resident = resident
    r.ready = ready
    r.pending = pending
    r.wanted = wanted
    r.starved = starved
end

function ShaderPool:failed()
    local out = {}
    for _, name in ipairs(self.names) do
        local info = self.defs[name]
        if info.status == "failed" then
            out[#out + 1] = { name = name, error = tostring(info.error or "shader compile failed") }
        end
    end
    return out
end

function ShaderPool:snapshot()
    local resident, states = {}, {}
    for _, name in ipairs(self.names) do
        local info = self.defs[name]
        if info.job ~= nil then resident[#resident + 1] = name end
        states[name] = info.ready and "ready" or info.status
    end
    return {
        limit = self.limit,
        definitions = self.stats.definitions,
        resident = self.stats.resident,
        ready = self.stats.ready,
        pending = self.stats.pending,
        wanted = self.stats.wanted,
        starved = self.stats.starved,
        evictions = self.stats.evictions,
        resident_names = resident,
        state = states,
        failed = self:failed(),
        last_error = self.stats.last_error,
    }
end

return { new = new }
