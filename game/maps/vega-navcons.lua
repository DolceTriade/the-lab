package.loaded["lua/navcons.lua"] = nil
local navcons = require("lua/navcons.lua")
local constants = require("bots/consts.lua")

local function automatic_lift(id, lower, upper, center)
    local lift = navcons.define_lift({
        platformId = id,
        floors = { lower = lower, upper = upper },
    })

    local function board(bot, ctx, link, state)
        local car = sgame.entity.find_by_id(id)
        if not car then return constants.STATUS_FAILURE end
        local p = bot.origin
        local world = sgame.world
        local ground = world.trace(p, {0, 0, 0}, {0, 0, 0},
            {p[1], p[2], p[3] - 80}, bot.number, world.MASK_PLAYERSOLID, 0)
        local aboard = link.grounded and ground.entityNum == car.number
        if aboard and (p[1] - center[1])^2 + (p[2] - center[2])^2 <= 16^2 then
            return constants.STATUS_SUCCESS
        end
        if aboard or lift.is_at_floor("lower") then
            ctx:aimAt({ center[1], center[2], p[3] })
            ctx:moveInDir("forward")
        end
        return constants.STATUS_RUNNING
    end

    return navcons.sequence({ timeoutMs = 11000 },
        navcons.go_to(function(_, _, link) return link.start end, 40, 3200, 64),
        board,
        lift.wait_for("upper", 5000, center),
        lift.leave(function(_, _, link) return link.finish end, 20, 3000))
end

vega_north_lift_up = automatic_lift("func_plat_0", 61, 201, {1248, 1516})
vega_west_lift_up = automatic_lift("func_plat_1", -72, 142, {-388, -184})
vega_south_lift_up = automatic_lift("func_plat_2", 42, 188, {1024, -2396})
vega_east_lift_up = automatic_lift("func_plat_3", -11, 177, {3456, -516})
