-- Road surface only: the five ZZRoadSurface* objects. Walls, cliffs, shoulders
-- and rails are separate stock objects and deliberately do not live here.
-- Alpha-blending just the ground plane looks incoherent, so this group starts
-- disabled and has its own independent settings for anyone who wants to try.
return {
    id = "road",
    label = "Road surface (experimental)",
    default_enabled = false,
    defaults = {
        opacity = 0.55,
        brightness = 1.8,
        tint = 0xFFFFFFFF,
    },
    targets = {
        -- Industrial, All, Minimal and White; the White variant has two draw
        -- objects.
        { group = "Render_IndustrialTunnel", indices = { 157 } },
        { group = "Render_IndustrialTunnel", indices = { 4597, 7388, 7477, 7516 } },
    },
}
