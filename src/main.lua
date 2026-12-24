-- Chams entry point. Each 3D group owns a module with its targets, defaults
-- and UI controls. The shared runtime wires those modules to Direct3D.
local runtime = require("chams.runtime")

local blocks = require("chams.categories.blocks")
local player_ships = require("chams.categories.player_ships")
local road_surface = require("chams.categories.road_surface")
local scenery = require("chams.categories.scenery")
local giant_squid = require("chams.categories.giant_squid")

runtime.start(tw.ui.tab { label = "Chams" }, {
    blocks,
    player_ships,
    road_surface,
    scenery,
    giant_squid,
})
