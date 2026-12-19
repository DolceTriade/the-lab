package.loaded["lua/navcons.lua"] = nil
local navcons = require("lua/navcons.lua")

jump_up_to_spaceship = navcons.create_jump_to_end(200, 300)

bigger_jump = navcons.create_jump_to_end(300, 300)

small_jump = navcons.create_jump_to_end(100, 100)
