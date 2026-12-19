package.loaded["lua/navcons.lua"] = nil
local navcons = require("lua/navcons.lua")

wallwalk_and_jump = navcons.wallwalk_and_jump(
    10,
    { 971, -1841, 120 },
    { 973, -1892, 324 }
)

wallwalk_to_end = navcons.wallwalk_to_end
