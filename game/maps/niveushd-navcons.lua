local constants = require("bots/consts.lua")
require("lua/navcons.lua")

pounce_up = create_jump_to_end(500, 500)

function wallwalk_to_end(bot, ctx, link, state)
    if link.atExit then
        return constants.STATUS_SUCCESS
    end

    ctx:crouch()
    ctx:aimAt(link.finish)
    ctx:moveInDir(1)
    return constants.STATUS_RUNNING
end
