local navcons = require("lua/navcons.lua")

jump_to_end = navcons.create_jump_to_end(500, 300)
wallwalk_to_end = navcons.wallwalk_to_end

local constants = require("bots/consts.lua")

function jumppad(bot, ctx, link, state)
    if link.elapsedMs > 250 then
        return constants.STATUS_FAILURE
    end
    if not state.started then
        state.z = bot.origin[2]
        state.started = true
        ctx:aimAt(link.finish)
        ctx:moveInDir(1)
        return constants.STATUS_RUNNING
    end
    if bot.origin[2] - state.z < 25 then
        ctx:aimAt(link.start)
        ctx:moveInDir(1)
        state.started = false
        return constants.STATUS_RUNNING
    end
    return constants.STATUS_SUCCESS
end
