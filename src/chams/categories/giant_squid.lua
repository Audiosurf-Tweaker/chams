-- End-of-track squids: the giant ImportObjects (not their surrounding skull
-- wires/vines). Own targets, own UI group, own configuration.
return {
    id = "squid",
    label = "Giant squid",
    default_enabled = true,
    defaults = {
        opacity = 0.55,
        brightness = 1.8,
        tint = 0xFFFFFFFF,
    },
    targets = {
        -- Black Squid has 113 surfaces, White Squid 114.
        { group = "Squid_Black", indices = { 0 } },
        { group = "Squid_White", indices = { 463 } },
    },
}
