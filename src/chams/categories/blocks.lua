-- Track blocks and bonuses. This group owns its targets, defaults and UI.
--
-- The material choice is local to this group: changing it never touches the
-- player ship or scenery materials. "ghost" is the translucent glow;
-- "solid" keeps blocks that the game drew opaque at their original opacity.
return {
    id = "blocks",
    label = "Track blocks and bonuses",
    default_enabled = true,
    defaults = {
        opacity = 0.55,
        brightness = 1.8,
        tint = 0xFFFFFFFF,
        material = "ghost",
    },
    materials = {
        {
            id = "ghost",
            label = "Translucent glow",
            tooltip = "Normal alpha blending. Opacity controls how see-through the blocks are.",
        },
        {
            id = "solid",
            label = "Solid glow",
            tooltip = "Blocks that the game drew opaque keep their stock opacity; Brightness and Tint still apply. Originally transparent block effects stay translucent.",
        },
        {
            id = "neon",
            label = "Caramel",
            tooltip = "Smooth glowing plasma body with drifting veins, moving scanlines, twinkling flecks and a hot Fresnel rim. Uses the live fetched traffic colour; Opacity scales glow intensity.",
        },
        {
            id = "aura",
            label = "Neon",
            tooltip = "Custom opaque plasma core (same proven shader_pair path as Caramel) with a true depth-tested neon halo. After the road, on_postprocess draws inflated copies of the block mesh additively around it with the colour attached to that exact draw. Opacity scales the core glow and the halo.",
        },
    },
    -- RenderCommon geometry channels that are indexed triangle 3D ObjectData
    -- with FVF 0x112 (XYZ|NORMAL|TEX1), as needed by shader_pair for Caramel / Neon aura.
    -- Primitive/Tune_Car branches are deliberately absent and use FFP fallback.
    neon_geometry = {
        [66] = true, [85] = true, [101] = true, [133] = true, [149] = true,
        [150] = true, [275] = true, [302] = true, [323] = true, [325] = true,
        [327] = true, [329] = true, [385] = true, [414] = true, [657] = true,
        [1212] = true, [1263] = true, [1265] = true, [1410] = true,
        [1677] = true, [1799] = true, [1837] = true, [1851] = true,
        [1864] = true, [1900] = true, [1927] = true, [1954] = true,
        [2016] = true, [2020] = true, [2029] = true, [2033] = true,
        [2037] = true, [2042] = true, [2178] = true, [2181] = true,
        [2195] = true, [2199] = true, [2205] = true, [2211] = true,
        [2251] = true, [2253] = true, [2255] = true, [2257] = true,
        [2299] = true, [2302] = true, [2304] = true, [2306] = true,
        [2308] = true, [2364] = true, [2366] = true, [2368] = true,
        [2370] = true, [2480] = true, [2485] = true, [2530] = true,
        [2723] = true, [3119] = true, [3189] = true, [3220] = true,
        [3251] = true, [3282] = true, [3289] = true, [3290] = true,
        [3447] = true, [3472] = true, [3480] = true, [4343] = true,
        [4368] = true, [4392] = true, [4393] = true, [4394] = true,
        [4395] = true, [5093] = true, [5096] = true, [5124] = true,
        [5125] = true, [5167] = true, [5198] = true, [5203] = true,
        [5378] = true, [5385] = true, [5536] = true, [5539] = true, [5549] = true,
    },
    targets = {
        -- 63/82/98/131/147/1861/1796/321 vehicle-shape blocks, 115 RenderedTraffic,
        -- 164/653/1257/2604/591/182/1953/5133/4364 block geometry and frames,
        -- 5803/5821/5822 traffic stacks, 4339/5489 block-carrier truck + mirror,
        -- 5578 PowerupIcon, 1176/1183/1215 collectible overlays, 5314 bonus points,
        -- 3419/3448 question-mark bonus visuals, 2902/2984 dynamic traffic cars,
        -- 248/1873/1901 hoverboard and stickman traffic shapes, 2635 PlayerBrick,
        -- 2678 colorwind traffic box.
        { group = "RenderCommon", indices = { 63, 82, 98, 131, 147, 248, 1796, 1861, 1873, 1901, 1953, 2635, 2678, 2902, 2984, 3419, 3448, 4339, 4364, 5133, 5314, 5489 } },
        { group = "RenderCommon", indices = { 164, 321, 591, 653, 2604, 5578, 5803, 5821, 5822 } },
        { group = "RenderCommon", indices = { 115, 182, 1176, 1183, 1215 } },
        { group = "RenderCommon", indices = { 1257 } },
    },
}
