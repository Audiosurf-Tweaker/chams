-- Tiny screen-space crystal glyph used by the Crystal aura effect.
--
-- The echo uses captured player meshes; this synthetic 24-vertex glyph is only
-- for the orbiting shards. Vertices are in normalised display coordinates
-- (x, y in about -1..1, z unused) and are positioned around a projected player
-- anchor each frame, independent of the model's local scale.

local outline = {
    { 0.00, 1.00 },
    { -0.94, -0.22 },
    { -0.35, -0.15 },
    { -0.47, -0.95 },
    { 0.00, -0.52 },
    { 0.47, -0.95 },
    { 0.35, -0.15 },
    { 0.94, -0.22 },
}

-- Indices into outline; every triangle shares the centre vertex.
local fans = {
    { 0, 1 }, { 1, 2 }, { 2, 3 }, { 3, 4 },
    { 4, 5 }, { 5, 6 }, { 6, 7 }, { 7, 0 },
}

local vertices = {}
for _, pair in ipairs(fans) do
    local a, b = outline[pair[1] + 1], outline[pair[2] + 1]
    local cx, cy = (a[1] + b[1]) / 3, (a[2] + b[2]) / 3
    local nlen = math.sqrt(cx * cx + cy * cy + 1.0)
    local nx, ny, nz = cx / nlen, cy / nlen, -1.0 / nlen
    vertices[#vertices + 1] = { 0.0, 0.06, nx, ny, nz }
    vertices[#vertices + 1] = { a[1], a[2], nx, ny, nz }
    vertices[#vertices + 1] = { b[1], b[2], nx, ny, nz }
end

return { vertices = vertices }
