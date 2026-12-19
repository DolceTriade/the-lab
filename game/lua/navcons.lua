local constants = require("bots/consts.lua")

local function distance(start, stop)
    local dx = stop[1] - start[1]
    local dy = stop[2] - start[2]
    local dz = stop[3] - start[3]
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function create_jump_to_end(speed, vertBoost)
    return function(bot, ctx, link, state)
        if not state.started then
            local dx = link.finish[1] - link.start[1]
            local dy = link.finish[2] - link.start[2]
            local dz = link.finish[3] - link.start[3]
            local length = distance(link.start, link.finish)

            if length == 0 then
                return constants.STATUS_FAILURE
            end

            local speed = speed
            local verticalBoost = vertBoost
            bot.velocity = {
                dx / length * speed,
                dy / length * speed,
                dz / length * speed + verticalBoost
            }
            ctx:aimAt(link.finish)
            state.started = true
        end

        return constants.STATUS_SUCCESS
    end
end

local function wallwalk_to_end(bot, ctx, link, state)
    if link.atExit or distance(bot.origin, link.finish) < 50 then
        return constants.STATUS_SUCCESS
    end

    ctx:crouch()
    ctx:aimAt(link.finish)
    ctx:moveInDir(1)
    return constants.STATUS_RUNNING
end

local function wallwalk_and_jump(offset, wallPoint, climbPoint)
    return function(bot, ctx, link, state)
        if link.elapsedMs > 2000 then
            return constants.STATUS_FAILURE
        end

        if link.atExit then
            return constants.STATUS_SUCCESS
        end

        if climbPoint and not state.onWall then
            local normal = bot.client.normal
            if normal then
                if not state.initialNormal then
                    state.initialNormal = { normal[1], normal[2], normal[3] }
                end
                local initial = state.initialNormal
                state.onWall = math.abs(normal[1] - initial[1]) > 0.01
                    or math.abs(normal[2] - initial[2]) > 0.01
                    or math.abs(normal[3] - initial[3]) > 0.01
            end
            if not state.onWall then
                ctx:aimAt(wallPoint or link.finish)
                ctx:crouch()
                ctx:moveInDir(1)
                return constants.STATUS_RUNNING
            end
        end

        local jumpHeight = link.finish[3] + offset
        if not state.jumping and bot.origin[3] >= jumpHeight then
            state.jumping = true
        end

        if state.jumping then
            ctx:aimAt(link.finish)
            ctx:moveInDir(1)
            return ctx:jumpInDir(1)
        else
            if not state.aimed then
                ctx:aimAt(climbPoint or wallPoint or link.finish)
                state.aimed = true
            end
            ctx:crouch()
            ctx:moveInDir(1)
        end

        return constants.STATUS_RUNNING
    end
end

local function jumppad(bot, ctx, link, state)
    if link.elapsedMs > 2000 then
        return constants.STATUS_FAILURE
    end
    if not link.grounded then
        ctx:aimAt(link.finish)
        ctx:moveInDir(1)
        return constants.STATUS_RUNNING
    end
    return constants.STATUS_SUCCESS
end

return {
    distance = distance,
    create_jump_to_end = create_jump_to_end,
    wallwalk_to_end = wallwalk_to_end,
    wallwalk_and_jump = wallwalk_and_jump,
    jumppad = jumppad,
}
