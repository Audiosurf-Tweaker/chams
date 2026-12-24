-- Live fetched traffic colour used by Caramel, Neon and the Neon halo.

local Util = require("chams.util")

local handle = tw.vector_ch("StartGroup", 1536)

local BlockColor = {}

function BlockColor.new(report)
    local function read()
        local ok, r, g, b = pcall(handle.get, handle)
        if not ok then
            report:issue("block_color.read",
                "block colour channel read failed: " .. tostring(r), false)
            return nil
        end
        if not Util.finite(r) or not Util.finite(g) or not Util.finite(b) then
            return nil
        end
        return r, g, b
    end
    return { read = read }
end

return BlockColor
