local navcons = require("lua/navcons.lua")
local status = require("bots/consts.lua")

local function landed(bot, link)
    local p, finish = bot.origin, link.finish
    local feet = p[3] + bot.mins[3]
    return link.grounded and bot.client.normal[3] >= 0.7
        and math.abs(feet - finish[3]) <= 12
        and (p[1] - finish[1])^2 + (p[2] - finish[2])^2 <= 18^2
end

local function steer(bot, ctx, finish, rise)
    local p = bot.origin
    local dx, dy = finish[1] - p[1], finish[2] - p[2]
    local length = math.sqrt(dx^2 + dy^2)
    if length > 2 then
        ctx:aimAt({p[1] + 512 * dx / length, p[2] + 512 * dy / length, p[3] + rise})
        ctx:moveInDir("forward")
    end
end

local function steer_air(bot, link, speed)
    local p = bot.origin
    local dx, dy = link.finish[1] - p[1], link.finish[2] - p[2]
    local scale = math.min(8, speed / math.max(1, math.sqrt(dx^2 + dy^2)))
    bot.velocity = {dx * scale, dy * scale, link.velocity[3]}
end

function kolonia_rock_drop(bot, ctx, link)
    if landed(bot, link) then return status.STATUS_SUCCESS end
    if link.elapsedMs > 3000 then return status.STATUS_FAILURE end

    local p, finish = bot.origin, link.finish
    local dx, dy = (finish[1] - p[1]) * 8, (finish[2] - p[2]) * 8
    if p[3] + bot.mins[3] >= link.start[3] - 12 then
        -- Keep walking out past the lip until the entire hull clears it.
        dx, dy = finish[1] - link.start[1], finish[2] - link.start[2]
        local scale = 180 / math.max(1, math.sqrt(dx^2 + dy^2))
        dx, dy = dx * scale, dy * scale
    end
    local scale = math.min(1, 180 / math.max(1, math.sqrt(dx^2 + dy^2)))
    ctx:aimAt({finish[1], finish[2], p[3]})
    bot.velocity = {dx * scale, dy * scale, math.max(-400, link.velocity[3])}
    return status.STATUS_RUNNING
end

function kolonia_rock_climb(bot, ctx, link, state)
    if landed(bot, link) then return status.STATUS_SUCCESS end
    if link.elapsedMs > 3500 then return status.STATUS_FAILURE end

    local p = bot.origin
    local finish = link.finish
    if link.grounded and bot.client.normal[3] >= 0.7
        and math.abs(p[3] + bot.mins[3] - finish[3]) <= 12
        and (p[1] - finish[1])^2 + (p[2] - finish[2])^2 <= 48^2 then
        steer(bot, ctx, finish, 0)
        return status.STATUS_RUNNING
    end

    -- The shared climber can complete at the navmesh exit before the hull
    -- has support. Continue steering until the bot is standing on the rock.
    local attempt = {
        start = link.start, finish = link.finish, elapsedMs = link.elapsedMs,
        grounded = link.grounded, velocity = link.velocity, atExit = false,
    }
    return navcons.walk_to_wall_and_wallwalk(bot, ctx, attempt, state)
end

function kolonia_rock_jump(bot, ctx, link)
    if landed(bot, link) then return status.STATUS_SUCCESS end
    if link.elapsedMs > 3500 then return status.STATUS_FAILURE end

    local feet = bot.origin[3] + bot.mins[3]
    local belowTop = feet < link.finish[3] + 4
    steer(bot, ctx, link.finish, belowTop and 420 or 0)
    if belowTop then ctx:jump() end
    if not link.grounded then
        -- Preserve the jump's vertical impulse while steering toward the rock.
        steer_air(bot, link, 170)
    end
    return status.STATUS_RUNNING
end

function kolonia_rock_pounce(bot, ctx, link, state)
    if landed(bot, link) then return status.STATUS_SUCCESS end
    if link.elapsedMs > 3500 then return status.STATUS_FAILURE end

    local p = bot.origin
    if not state.airborne and link.grounded then
        local dx, dy = link.finish[1] - p[1], link.finish[2] - p[2]
        local length = math.max(1, math.sqrt(dx^2 + dy^2))
        ctx:aimAt({p[1] + 256 * dx / length, p[2] + 256 * dy / length, p[3] + 800})
        if link.elapsedMs < 850 then ctx:fireSecondary() end
    else
        state.airborne = true
        steer_air(bot, link, 180)
    end
    return status.STATUS_RUNNING
end

function kolonia_rock_scramble(bot, ctx, link, state)
    if landed(bot, link) then return status.STATUS_SUCCESS end
    if link.elapsedMs > 3500 then return status.STATUS_FAILURE end

    local p = bot.origin
    local feet = p[3] + bot.mins[3]
    if not state.leavingWall then
        if not link.grounded or bot.client.normal[3] >= 0.7
            or feet < link.finish[3] - 26 then
            return kolonia_rock_climb(bot, ctx, link, state)
        end
        -- At the lip, release the wall and rise before crossing the edge.
        state.leavingWall = true
        bot.velocity = {0, 0, 260}
        return status.STATUS_RUNNING
    end

    state.aboveLip = state.aboveLip or feet >= link.finish[3] + 2
    if state.aboveLip then
        steer_air(bot, link, 250)
    elseif link.velocity[3] <= 0 then
        return status.STATUS_FAILURE
    end
    return status.STATUS_RUNNING
end
