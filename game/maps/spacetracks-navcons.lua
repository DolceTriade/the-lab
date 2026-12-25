package.loaded["lua/navcons.lua"] = nil
local navcons = require("lua/navcons.lua")

wallwalk_and_jump = navcons.wallwalk_and_jump(
    10,
    { 971, -1841, 120 },
    { 973, -1892, 324 }
)

wallwalk_to_end = navcons.wallwalk_to_end

local constants = require("bots/consts.lua")
local SUCCESS, RUNNING, FAILURE =
    constants.STATUS_SUCCESS, constants.STATUS_RUNNING, constants.STATUS_FAILURE
local world = sgame.world
local movers = {}
local function entity(id)
    if not movers[id] then
        local class = id:match("^(.*)_%d+$")
        for _, mover in ipairs({ sgame.entity.iterate_classname(class) }) do
            movers[mover.id] = mover
        end
    end
    return movers[id]
end

local function at_floor(car, height)
    return math.abs(car.current_origin[3] - height) <= 1
end

local function near_xy(origin, point, radius)
    return (origin[1] - point[1])^2 + (origin[2] - point[2])^2 <= radius^2
end

local function move_towards(bot, ctx, point)
    ctx:aimAt({ point[1], point[2], bot.origin[3] })
    ctx:moveInDir("forward")
end

local function on_car(bot, link, car)
    if not link.grounded then
        return false
    end
    local p = bot.origin
    local hit = world.trace(p, {0, 0, 0}, {0, 0, 0}, {p[1], p[2], p[3] - 80},
        bot.number, world.MASK_PLAYERSOLID, 0)
    return hit.entityNum == car.number
end

local function door_open(floor)
    local door = entity(floor.door)
    return door and math.abs(door.current_origin[floor.axis] - floor.closed) >= 96
end

local function overlaps_call_button(bot, floor)
    local p, mins, maxs = bot.origin, bot.mins, bot.maxs
    local half = floor.callHalf
    return p[1] + maxs[1] >= floor.call[1] - half[1]
        and p[1] + mins[1] <= floor.call[1] + half[1]
        and p[2] + maxs[2] >= floor.call[2] - half[2]
        and p[2] + mins[2] <= floor.call[2] + half[2]
        and p[3] + maxs[3] >= floor.z
        and p[3] + mins[3] <= floor.z + 56
end

-- Send a call with the landing sensor, then yield to normal bot behavior
-- while the car travels. A later route can board once the door opens.
local function call_car(config, from)
    return function(bot, ctx, link, state)
        local car = entity(config.id)
        if not car then return FAILURE end
        local height = car.current_origin[3]
        local moving = state.height and math.abs(height - state.height) > 0.5
        state.height = height
        if moving or (not at_floor(car, config.lower.z) and not at_floor(car, config.upper.z)) then
            return FAILURE
        end
        if at_floor(car, from.z) and door_open(from) then
            return SUCCESS
        end
        local now = sgame.level.time
        if now < (from.retryCallAt or 0) then
            return FAILURE
        end
        if overlaps_call_button(bot, from) then
            state.touchAt = state.touchAt or now
            -- Give the game a few frames to process the touch. The map's
            -- relay can start the car after the bot has moved away.
            if now - state.touchAt >= 100 then
                from.retryCallAt = now + 2000
                return FAILURE
            end
        else
            state.touchAt = nil
        end
        state.startedAt = state.startedAt or link.elapsedMs
        if link.elapsedMs - state.startedAt >= 4000 then
            return FAILURE
        end
        if not near_xy(bot.origin, from.call, 9) then
            move_towards(bot, ctx, from.call)
        end
        return RUNNING
    end
end

local function board_car(config, from)
    return function(bot, ctx, link, state)
        local car = entity(config.id)
        if not car then return FAILURE end
        if not at_floor(car, from.z) or not door_open(from) then
            return FAILURE
        end
        -- Line up with the doorway before crossing from the call button.
        local p = bot.origin
        local target = config.center
        if not state.aligned then
            state.aligned = near_xy(p, from.entry, 23) or on_car(bot, link, car)
            if not state.aligned then target = from.entry end
        end
        if on_car(bot, link, car) and near_xy(p, config.center, 32) then
            return SUCCESS
        end
        move_towards(bot, ctx, target)
        return RUNNING
    end
end

local function send_car(config, from)
    return function(bot, ctx, link)
        local car = entity(config.id)
        if not car then return FAILURE end
        if not at_floor(car, from.z) then return SUCCESS end
        if not near_xy(bot.origin, config.send, 8) then
            move_towards(bot, ctx, config.send)
        end
        return RUNNING
    end
end

local function exit_car(config, to)
    return function(bot, ctx, link, state)
        local car = entity(config.id)
        if not car then return FAILURE end
        if not state.exiting then
            if not at_floor(car, to.z) or not door_open(to) then
                return RUNNING
            end
            state.exiting = true
        end
        if not state.clearOfDoor then
            state.clearOfDoor = near_xy(bot.origin, to.entry, 22)
            if not state.clearOfDoor then
                move_towards(bot, ctx, to.entry)
                return RUNNING
            end
        end
        if link.grounded and near_xy(bot.origin, link.finish, 23) and not on_car(bot, link, car) then
            return SUCCESS
        end
        move_towards(bot, ctx, link.finish)
        return RUNNING
    end
end

local function cabin(config, from, to)
    return navcons.sequence({ timeoutMs = 25000 },
        call_car(config, from), board_car(config, from),
        send_car(config, from), exit_car(config, to))
end

local function stop(z, door, axis, closed, entry, call)
    return { z = z, door = "func_train_" .. door, axis = axis,
        closed = closed, entry = entry, call = call,
        callHalf = axis == 2 and {7, 16} or {16, 7} }
end

local cars = {
    nexus_west = {
        id = "func_train_3", center = {320, -832}, send = {229, -832},
        lower = stop(192, 2, 2, -832, {488, -832}, {455, -752}),
        upper = stop(576, 1, 2, -832, {488, -832}, {455, -752}),
    },
    nexus_east = {
        id = "func_train_7", center = {1024, -832}, send = {1115, -832},
        lower = stop(192, 6, 2, -832, {856, -832}, {889, -752}),
        upper = stop(576, 5, 2, -832, {856, -832}, {889, -752}),
    },
    dock_west = {
        id = "func_train_8", center = {256, -2288}, send = {256, -2215},
        lower = stop(128, 9, 1, 256, {256, -2460}, {176, -2407}),
        upper = stop(576, 10, 1, 256, {256, -2460}, {176, -2407}),
    },
    dock_east = {
        id = "func_train_13", center = {704, -2288}, send = {704, -2215},
        lower = stop(128, 12, 1, 704, {704, -2460}, {784, -2407}),
        upper = stop(576, 11, 1, 704, {704, -2460}, {784, -2407}),
    },
}

for name, config in pairs(cars) do
    _G[name .. "_lift_up"] = cabin(config, config.lower, config.upper)
    _G[name .. "_lift_down"] = cabin(config, config.upper, config.lower)
end

-- The duct lift is a timed vertical door. The lower touch trigger calls it
-- down, and the map returns it to the upper stop after a short dwell.
local ductId = "func_door_20"
local ductCenter = { -176, -1136 }
local ductBoardRadius = 12
local ductRideRadius = 20
local ductButton = { -256, -1232 }
local ductApproach = { -292, -1160 }
local ductRiderUntil = 0

local function duct_board(bot, ctx, link, state)
    local car = entity(ductId)
    if not car then return FAILURE end
    if on_car(bot, link, car) then
        -- Contact at the lip is not enough. The rider needs clearance from
        -- the overhang before the platform starts rising.
        if near_xy(bot.origin, ductCenter, ductBoardRadius) then
            return SUCCESS
        end
        move_towards(bot, ctx, ductCenter)
        return RUNNING
    end
    local height = car.current_origin[3]
    if height < -1 then state.called = true end
    if not state.called then
        move_towards(bot, ctx, ductButton)
        if (link.class == "level0" or link.class == "level1") and link.grounded
            and near_xy(bot.origin, ductButton, 28) then
            ctx:jump()
        end
        return RUNNING
    end
    if not state.aligned then
        state.aligned = near_xy(bot.origin, ductApproach, 17)
        if not state.aligned then move_towards(bot, ctx, ductApproach) end
    elseif height < -230 then
        move_towards(bot, ctx, ductCenter)
    end
    return RUNNING
end

local function duct_exit(bot, ctx, link)
    local car = entity(ductId)
    if not car then return FAILURE end
    if car.current_origin[3] < -1 then
        if on_car(bot, link, car) and not near_xy(bot.origin, ductCenter, ductRideRadius) then
            move_towards(bot, ctx, ductCenter)
        end
        return RUNNING
    end
    if link.grounded and near_xy(bot.origin, link.finish, 24) then return SUCCESS end
    move_towards(bot, ctx, link.finish)
    if link.grounded and bot.origin[3] < link.finish[3] then
        ctx:jump()
    end
    return RUNNING
end

-- Some class meshes place the near entrance in the tile the duct mover
-- rebuilds. Their links begin farther south on the same lower corridor.
local duct_lower_approach = navcons.go_to({ -380, -1280, 576 }, 28, 5000, 64)
local function approach_duct(bot, ctx, link, state)
    if link.start[2] > -1500 then return SUCCESS end
    return duct_lower_approach(bot, ctx, link, state)
end

local ride_duct = navcons.sequence({ timeoutMs = 12000 }, approach_duct, duct_board, duct_exit)
duct_lift_up = function(bot, ctx, link, state)
    ductRiderUntil = sgame.level.time + 100
    return ride_duct(bot, ctx, link, state)
end

-- Mark the empty shaft at each landing. Use the mover's horizontal bounds,
-- but carve only the landing elevation, so the two stops remain independent.
local classes = {
    "builder", "builderupg", "level0", "level1", "level2", "level2upg",
    "level3", "level3upg", "level4", "levelfly", "human_naked", "human_bsuit",
}
local workflow = sgame.workflow
if spacetracksDuctLift then
    workflow.cancel(spacetracksDuctLift.task)
    for _, handles in pairs(spacetracksDuctLift.obstacles) do
        for _, handle in ipairs(handles) do world.remove_obstacle(handle) end
    end
end
local ductState = { obstacles = {} }
spacetracksDuctLift = ductState

local function update_duct_obstacle(car, floor, blocked)
    local handles = ductState.obstacles[floor]
    if not blocked then
        if handles then
            for _, handle in ipairs(handles) do world.remove_obstacle(handle) end
            ductState.obstacles[floor] = nil
        end
        return
    end
    if handles then return end
    local origin, mins, maxs = car.current_origin, car.mins, car.maxs
    local lower = { origin[1] + mins[1], origin[2] + mins[2], floor - 8 }
    local upper = { origin[1] + maxs[1], origin[2] + maxs[2], floor + 8 }
    handles = {}
    for _, class in ipairs(classes) do
        local handle = world.add_obstacle(class, lower, upper)
        if handle then handles[#handles + 1] = handle end
    end
    ductState.obstacles[floor] = handles
end

local function update_duct()
    -- Tile cache rebuilds can invalidate the active off-mesh polygon.
    if sgame.level.time < ductRiderUntil then return end
    local car = entity(ductId)
    if car then
        local z = car.current_origin[3]
        update_duct_obstacle(car, 578, z > -235)
        update_duct_obstacle(car, 816, z < -1)
    end
end

update_duct()
ductState.task = workflow.run(function()
    while true do
        workflow.wait_ms(25)
        update_duct()
    end
end)
