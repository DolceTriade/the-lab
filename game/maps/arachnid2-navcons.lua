local status = require("bots/consts.lua")

function arachnid2_upper_grail_jump(bot, ctx, link, state)
    local origin = bot.origin
    local feet = origin[3] + bot.mins[3]
    local dx = link.finish[1] - origin[1]
    local dy = link.finish[2] - origin[2]
    local distance = math.sqrt(dx * dx + dy * dy)

    if link.grounded and bot.client.normal[3] >= 0.7
        and feet >= link.finish[3] - 6 and distance <= 24 then
        return status.STATUS_SUCCESS
    end
    if link.elapsedMs > 2500 then
        return status.STATUS_FAILURE
    end

    if not state.launched then
        local sx = link.start[1] - origin[1]
        local sy = link.start[2] - origin[2]
        if sx * sx + sy * sy > 64 then
            ctx:aimAt({link.start[1], link.start[2], origin[3]})
            ctx:moveInDir("forward")
        elseif link.grounded and math.abs(feet - link.start[3]) <= 8 then
            -- Clear the platform lip before crossing it.
            bot.velocity = {0, 0, 750}
            state.launched = true
        end
    elseif feet >= link.finish[3] + 4 or state.clearedLip then
        state.clearedLip = true
        local scale = math.min(8, 300 / math.max(1, distance))
        bot.velocity = {dx * scale, dy * scale, link.velocity[3]}
    elseif link.grounded then
        return status.STATUS_FAILURE
    end
    return status.STATUS_RUNNING
end
