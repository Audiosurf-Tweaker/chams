-- First occurrence of each runtime problem: written to diagnostics and
-- announced once in the Tweaker log / Scripts tab.

local Report = {}
Report.__index = Report

function Report.new(version)
    return setmetatable({
        data = { version = version, frame = 0, issues = {} },
        pending = {},
    }, Report)
end

function Report:issue(key, message, fatal)
    if self.data.issues[key] ~= nil then return end
    self.data.issues[key] = message
    self.pending[#self.pending + 1] = {
        message = message,
        fatal = fatal == true,
    }
end

function Report:fail(key, what, result)
    self:issue(key, what .. " returned HRESULT " .. tostring(result), false)
end

function Report:applied(category_id, job_name)
    local applied = self.data.materials.applied
    local counts = applied[category_id]
    if counts == nil then
        counts = {}
        applied[category_id] = counts
    end
    counts[job_name] = (counts[job_name] or 0) + 1
end

function Report:drain()
    local pending = self.pending
    self.pending = {}
    return pending
end

return Report
