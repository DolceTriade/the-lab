local constants = require("bots/consts.lua")

local function distance(start, stop)
    local dx = stop[1] - start[1]
    local dy = stop[2] - start[2]
    local dz = stop[3] - start[3]
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function elapsed(state, link, timeoutMs)
    if state.startedAt == nil then
        state.startedAt = link.elapsedMs
    end
    return link.elapsedMs - state.startedAt > timeoutMs
end

local function resolve(point, bot, ctx, link, state)
    if type(point) == "function" then
        return point(bot, ctx, link, state)
    end
    return point
end

local function go_to(point, radius, timeoutMs, floorTolerance)
    radius = radius or 40
    timeoutMs = timeoutMs or 10000
    return function(bot, ctx, link, state)
        if elapsed(state, link, timeoutMs) then
            return constants.STATUS_FAILURE
        end

        local target = resolve(point, bot, ctx, link, state)
        if type(target) ~= "table" or #target < 3 then
            return constants.STATUS_FAILURE
        end
        local origin = bot.origin
        if floorTolerance then
            if math.abs(origin[3] - target[3]) <= floorTolerance then
                target = { target[1], target[2], origin[3] }
            end
        end
        if distance(origin, target) <= radius then
            return constants.STATUS_SUCCESS
        end

        ctx:aimAt(target)
        ctx:moveInDir("forward")
        return constants.STATUS_RUNNING
    end
end

-- An optional first argument, { timeoutMs = milliseconds }, limits the whole run.
local function sequence(...)
    local actions = table.pack(...)
    local firstAction = 1
    local timeoutMs
    if type(actions[1]) == "table" then
        timeoutMs = actions[1].timeoutMs
        assert(type(timeoutMs) == "number" and timeoutMs > 0 and timeoutMs < math.huge,
            "sequence timeoutMs must be a positive, finite number")
        firstAction = 2
    end
    for i = firstAction, actions.n do
        assert(type(actions[i]) == "function",
            "sequence action " .. (i - firstAction + 1) .. " must be a function")
    end

    return function(bot, ctx, link, state)
        if timeoutMs then
            state.deadline = state.deadline or (link.elapsedMs + timeoutMs)
            if link.elapsedMs >= state.deadline then
                return constants.STATUS_FAILURE
            end
        end

        state.sequenceIndex = state.sequenceIndex or firstAction
        state.childStates = state.childStates or {}

        while state.sequenceIndex <= actions.n do
            local index = state.sequenceIndex
            local childState = state.childStates[index]
            if childState == nil then
                childState = {}
                state.childStates[index] = childState
            end
            local status = actions[index](bot, ctx, link, childState)
            if status == constants.STATUS_RUNNING then
                return status
            end
            if status == constants.STATUS_FAILURE then
                return status
            end
            if status ~= constants.STATUS_SUCCESS then
                return constants.STATUS_FAILURE
            end

            state.childStates[index] = nil
            state.sequenceIndex = index + 1
        end

        return constants.STATUS_SUCCESS
    end
end

local function define_lift(config)
    assert(type(config) == "table", "define_lift expects a configuration table")
    assert(type(config.platformId) == "string", "lift platformId is required")
    assert(type(config.floors) == "table", "lift floors are required")

    local lift = { config = config }

    local function platform()
        return sgame.entity.find_by_id(config.platformId)
    end

    local function at_floor(ent, floor, tolerance)
        local height = config.floors[floor]
        return ent and height ~= nil and math.abs(ent.origin[3] - height) <= (tolerance or 20)
    end

    function lift.is_at_floor(floor, tolerance)
        return not not at_floor(platform(), floor, tolerance or 2)
    end

    function lift.require_floor(floor, action)
        return function(...)
            if not lift.is_at_floor(floor) then
                return constants.STATUS_FAILURE
            end
            if action then
                return action(...)
            end
            return constants.STATUS_SUCCESS
        end
    end

    function lift.call_if_needed(floor, timeoutMs)
        timeoutMs = timeoutMs or 12000
        return function(bot, ctx, link, state)
            if elapsed(state, link, timeoutMs) then
                return constants.STATUS_FAILURE
            end
            local ent = platform()
            if not ent or config.floors[floor] == nil then
                return constants.STATUS_FAILURE
            end
            if at_floor(ent, floor, config.floorTolerance) then
                return constants.STATUS_SUCCESS
            end

            local callPoint = config.callPoints and config.callPoints[floor]
            if not callPoint then
                return constants.STATUS_FAILURE
            end
            local target = resolve(callPoint, bot, ctx, link, state)
            if type(target) ~= "table" or #target < 3 then
                return constants.STATUS_FAILURE
            end
            local currentHeight = ent.origin[3]
            if state.lastHeight ~= nil and math.abs(currentHeight - state.lastHeight) > 1 then
                state.platformMoving = true
            end
            state.lastHeight = currentHeight
            if not state.platformMoving then
                -- Stay in contact with the touch sensor until the platform moves.
                ctx:aimAt(target)
                ctx:moveInDir("forward")
            end
            return constants.STATUS_RUNNING
        end
    end

    function lift.board(floor, timeoutMs)
        timeoutMs = timeoutMs or 8000
        return function(bot, ctx, link, state)
            if elapsed(state, link, timeoutMs) then
                return constants.STATUS_FAILURE
            end
            local ent = platform()
            local point = config.boardPoints and config.boardPoints[floor]
            if not ent or not point then
                return constants.STATUS_FAILURE
            end
            if not at_floor(ent, floor, config.floorTolerance) then
                if config.automatic and state.approached and link.grounded then
                    local origin = bot.origin
                    local world = sgame.world
                    local hit = world.trace(origin, { 0, 0, 0 }, { 0, 0, 0 },
                        { origin[1], origin[2], origin[3] - 72 }, bot.number, world.MASK_PLAYERSOLID, 0)
                    if hit.entityNum == ent.number then
                        return constants.STATUS_SUCCESS
                    end
                end
                return constants.STATUS_RUNNING
            end
            state.approached = true
            return go_to(point, config.boardRadius or 28, timeoutMs, 55)(bot, ctx, link, state)
        end
    end

    -- A named platform may need its touch sensor even after boarding.
    function lift.depart(fromFloor, toFloor, timeoutMs)
        local trigger = assert(config.callPoints and config.callPoints[fromFloor])
        return function(bot, ctx, link, state)
            local ent = platform()
            if not ent or elapsed(state, link, timeoutMs or 8000) then
                return constants.STATUS_FAILURE
            end
            if not at_floor(ent, fromFloor, 3) or at_floor(ent, toFloor, 3) then
                return constants.STATUS_SUCCESS
            end
            local origin = bot.origin
            local jumpPoint = config.jumpPoints and config.jumpPoints[fromFloor]
            if jumpPoint and (link.class == "level0" or link.class == "level1") then
                local point = { jumpPoint[1], jumpPoint[2], origin[3] }
                if not state.atSwitch and distance(origin, point) > 12 then
                    ctx:aimAt(point)
                    ctx:moveInDir("forward")
                else
                    state.atSwitch = true
                    if link.grounded then
                        ctx:jump()
                    end
                end
            else
                ctx:aimAt({ trigger[1], trigger[2], origin[3] })
                ctx:moveInDir("forward")
            end
            return constants.STATUS_RUNNING
        end
    end

    function lift.wait_for(floor, timeoutMs, ridePoint)
        timeoutMs = timeoutMs or 12000
        return function(bot, ctx, link, state)
            if elapsed(state, link, timeoutMs) then
                return constants.STATUS_FAILURE
            end
            local ent = platform()
            if not ent or config.floors[floor] == nil then
                return constants.STATUS_FAILURE
            end
            if at_floor(ent, floor, config.floorTolerance or 2) then
                return constants.STATUS_SUCCESS
            end
            if ridePoint then
                local origin = bot.origin
                local target = { ridePoint[1], ridePoint[2], origin[3] }
                if distance(origin, target) > 36 then
                    ctx:aimAt(target)
                    ctx:moveInDir("forward")
                end
            end
            return constants.STATUS_RUNNING
        end
    end

    function lift.leave(point, radius, timeoutMs)
        return go_to(point, radius or config.exitRadius or 22, timeoutMs or 8000, 55)
    end

    return lift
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
            bot.velocity = {
                dx / length * speed,
                dy / length * speed,
                dz / length * speed + vertBoost
            }
            ctx:aimAt(link.finish)
            state.started = true
        end
        return constants.STATUS_SUCCESS
    end
end

local function wallwalk_to_end(bot, ctx, link)
    if link.atExit or distance(bot.origin, link.finish) < 50 then
        return constants.STATUS_SUCCESS
    end
    ctx:crouch()
    ctx:aimAt(link.finish)
    ctx:moveInDir("forward")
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
                ctx:moveInDir("forward")
                return constants.STATUS_RUNNING
            end
        end
        local jumpHeight = link.finish[3] + offset
        if not state.jumping and bot.origin[3] >= jumpHeight then
            state.jumping = true
        end
        if state.jumping then
            ctx:aimAt(link.finish)
            ctx:moveInDir("forward")
            return ctx:jumpInDir("forward")
        end
        if not state.aimed then
            ctx:aimAt(climbPoint or wallPoint or link.finish)
            state.aimed = true
        end
        ctx:crouch()
        ctx:moveInDir("forward")
        return constants.STATUS_RUNNING
    end
end

local function jumppad(bot, ctx, link)
    if link.elapsedMs > 2000 then
        return constants.STATUS_FAILURE
    end
    if not link.grounded then
        ctx:aimAt(link.finish)
        ctx:moveInDir("forward")
        return constants.STATUS_RUNNING
    end
    return constants.STATUS_SUCCESS
end

return {
    distance = distance,
    sequence = sequence,
    go_to = go_to,
    define_lift = define_lift,
    create_jump_to_end = create_jump_to_end,
    wallwalk_to_end = wallwalk_to_end,
    wallwalk_and_jump = wallwalk_and_jump,
    jumppad = jumppad,
}
