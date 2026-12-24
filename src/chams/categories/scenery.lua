-- Flying scenery along the track: every 3D Object / ImportObject in the six
-- SetPieces theme groups. Its own configuration keeps scenery tuning separate
-- from the player ship and gameplay blocks.
return {
    id = "scenery",
    label = "Scenery",
    default_enabled = true,
    defaults = {
        opacity = 0.55,
        brightness = 1.8,
        tint = 0xFFFFFFFF,
    },
    targets = {
        { group = "SetPieces", indices = { 4, 6, 67, 103, 149, 151, 204 } },
        { group = "SetPiecesBlack", indices = { 561 } },
        { group = "SetPiecesBlack", indices = { 4, 6, 67, 103, 149, 151, 204, 399, 402, 412 } },
        { group = "SetPiecesBlack2", indices = { 710, 735, 753, 961, 1019 } },
        { group = "SetPiecesBlack2", indices = { 4, 6, 85, 149, 151, 204, 413, 508, 510, 633, 727, 816, 857, 975, 1041 } },
        { group = "SetPiecesBlack3", indices = { 4, 6, 80, 103, 149, 151, 204, 399, 402, 510, 521 } },
        { group = "SetPiecesWhite", indices = { 4, 6, 67, 103, 149, 151, 204, 400 } },
        { group = "SetPiecesWhite2", indices = { 4, 6, 67, 103, 149, 151, 204, 400 } },
    },
}
