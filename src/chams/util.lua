-- Small numeric helpers shared by settings, projection and effects.

local Util = {}

function Util.finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

function Util.clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

-- Multiply a column vector by a flat row-major 4x4 matrix (16 numbers).
function Util.apply_flat(values, x, y, z, w)
    return x * values[1] + y * values[5] + z * values[9] + w * values[13],
           x * values[2] + y * values[6] + z * values[10] + w * values[14],
           x * values[3] + y * values[7] + z * values[11] + w * values[15],
           x * values[4] + y * values[8] + z * values[12] + w * values[16]
end

return Util
