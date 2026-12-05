local constants = require("bots/consts.lua")

function jump_to_end(bot, ctx, link, state)
    if not state.started then
        local dx = link.finish[1] - link.start[1]
        local dy = link.finish[2] - link.start[2]
        local dz = link.finish[3] - link.start[3]
        local distance = math.sqrt(dx * dx + dy * dy + dz * dz)

        if distance == 0 then
            return constants.STATUS_FAILURE
        end

        local speed = 500
        local verticalBoost = 300
        bot.velocity = {
            dx / distance * speed,
            dy / distance * speed,
            dz / distance * speed + verticalBoost
        }

        state.started = true
    end

    return constants.STATUS_SUCCESS
end

function wallwalk_to_end(bot, ctx, link, state)
    if link.atExit then
        return constants.STATUS_SUCCESS
    end

    ctx:crouch()
    ctx:aimAt(link.finish)
    ctx:moveInDir(1)
    return constants.STATUS_RUNNING
end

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
