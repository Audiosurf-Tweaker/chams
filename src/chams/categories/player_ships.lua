-- Player ships and their visible attachments. Targets and settings belong to
-- this group alone, so changing them never changes blocks or scenery.
return {
    id = "player",
    label = "Player ships",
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
            tooltip = "Normal alpha blending. Opacity controls how see-through the ship is.",
        },
        {
            id = "solid",
            label = "Solid glow",
            tooltip = "Opaque ship surfaces keep their stock opacity; Brightness and Tint still apply.",
        },
        {
            id = "crystal",
            label = "Crystal glass",
            tooltip = "Translucent prismatic glass with internal caustics, bright Fresnel facets and sparse glints. Opacity controls glass density; Brightness scales the glow.",
        },
    },
    -- Extra per-category settings are described once here: the UI builds and
    -- saves them generically, while the player effects read them from live.
    extras = {
        {
            key = "echo_enabled", kind = "toggle", label = "Echo ghosts", default = true,
            tooltip = "Replay older player positions as additive holograms after the main ship draw. Tint, Opacity and Brightness also colour them.",
        },
        {
            key = "echo_batch", kind = "toggle", label = "Batch Echo draws", default = true,
            tooltip = "Reuse the device bindings between copies of each captured mesh.",
        },
        {
            key = "echo_count", kind = "number", label = "Echo count", default = 5,
            min = 1, max = 12, integer = true,
            tooltip = "How many older positions remain visible behind the ship.",
        },
        {
            key = "echo_interval", kind = "slider", label = "Echo interval", default = 0.08,
            min = 0.03, max = 0.30,
            tooltip = "Seconds between saved player positions.",
        },
        {
            key = "echo_fade", kind = "slider", label = "Echo fade", default = 0.62,
            min = 0.20, max = 0.95,
            tooltip = "Brightness multiplier for each older hologram.",
        },
        {
            key = "crystal_halo", kind = "toggle", label = "Crystal aura", default = true,
            tooltip = "Add faceted crystal shards after the ship while Crystal glass is selected.",
        },
    },
    targets = {
        -- All 3D Objects in the 15 PlayerCar_* model groups. Indices pin the
        -- exact draw instance; names repeat inside these groups.
        { group = "PlayerCar_Boomer", indices = { 41, 139 } },
        { group = "PlayerCar_Boomer", indices = { 531, 682, 684, 709, 739, 791, 817, 843 } },
        { group = "PlayerCar_Boomer2", indices = { 1, 63, 314 } },
        { group = "PlayerCar_Boomer2", indices = { 93, 123, 126, 153, 183, 233, 259, 285 } },
        { group = "PlayerCar_DragWarp", indices = { 231, 244 } },
        { group = "PlayerCar_DragWarp", indices = { 271, 294, 314, 334, 371, 414, 436, 458, 549 } },
        { group = "PlayerCar_EraserElite", indices = { 151, 208, 210, 478, 604, 656, 682, 708 } },
        { group = "PlayerCar_EraserElite", indices = { 81, 117, 135 } },
        { group = "PlayerCar_Jetboat", indices = { 1, 60, 114, 128 } },
        { group = "PlayerCar_Ovol", indices = { 116, 288, 334, 381, 382, 428, 473, 519, 565 } },
        { group = "PlayerCar_Ovol2", indices = { 116, 288, 334, 381, 382, 428, 473, 519, 565 } },
        { group = "PlayerCar_Rocket", indices = { 40, 437, 478, 515, 531, 551, 682, 684, 709, 739, 791, 817, 843 } },
        { group = "PlayerCar_Rocket2", indices = { 1, 63, 93, 95, 123, 153, 202, 228, 254, 282, 312, 338, 364 } },
        { group = "PlayerCar_RocketPro", indices = { 599, 629, 631, 656, 686, 738, 764, 790, 818, 848, 874, 900 } },
        { group = "PlayerCar_RocketPro", indices = { 537, 552, 939, 950 } },
        { group = "PlayerCar_Skinny", indices = { 1, 60, 114, 128, 251 } },
        { group = "PlayerCar_Sword", indices = { 29, 285, 357, 386, 509, 531, 566, 616, 682, 684, 709, 739, 791, 817, 843 } },
        { group = "PlayerCar_Sword", indices = { 233 } },
        { group = "PlayerCar_Sword2", indices = { 30, 135 } },
        { group = "PlayerCar_Sword2", indices = { 0, 2, 60, 90, 165, 191, 218, 281 } },
        { group = "PlayerCar_Sword3", indices = { 108, 141 } },
        { group = "PlayerCar_Sword3", indices = { 0, 62, 138, 168, 198, 248, 275, 301 } },
        { group = "PlayerCar_Vegas", indices = { 1, 47, 77, 107, 109, 137, 167, 216, 242, 268 } },

        -- Extra avatars and attachments in RenderCommon: 2249 PlayerObject,
        -- 2356 Hovercar, 4724/4936 tube cars, 5101 tube clone, 1963 hover truck,
        -- 1571 sail, 1646 hammer, 1805 surfboard, 2175/2186/2192/2196 static
        -- parts/fins/steering bar, 2282 composite body.
        { group = "RenderCommon", indices = { 1646, 1805, 1963, 2186, 2192, 2196, 2249, 2282, 2356, 4724, 4936, 5101 } },
        { group = "RenderCommon", indices = { 2175 } },
        { group = "RenderCommon", indices = { 1571 } },
    },
}
