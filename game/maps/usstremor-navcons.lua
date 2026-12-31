package.loaded["lua/navcons.lua"] = nil
local navcons = require("lua/navcons.lua")
local statuses = require("bots/consts.lua")
local SUCCESS, RUNNING, FAILURE =
    statuses.STATUS_SUCCESS, statuses.STATUS_RUNNING, statuses.STATUS_FAILURE
local world = sgame.world

local function move(bot, ctx, point)
    ctx:aimAt({point[1], point[2], bot.origin[3]})
    ctx:moveInDir("forward")
end

local function near_xy(p, target, radius)
    return (p[1] - target[1])^2 + (p[2] - target[2])^2 <= radius^2
end

function usstremor_ladder_jump(bot, ctx, link, state)
    local p = bot.origin
    local above_lip = p[3] + bot.mins[3] >= link.finish[3] - 12
    if p[3] + bot.mins[3] >= link.finish[3] - 40 and near_xy(p, link.finish, 12) then
        local support = world.trace(p, nil, nil,
            {p[1], p[2], p[3] + bot.mins[3] - 8}, bot.number, world.MASK_PLAYERSOLID, 0)
        if link.grounded or (support.normal and support.normal[3] > 0.7) then return SUCCESS end
    end
    state.jumpStartedAt = state.jumpStartedAt or link.elapsedMs
    if link.elapsedMs - state.jumpStartedAt >= 4500 then return FAILURE end
    if not state.launched then
        if not near_xy(p, link.start, 40) then
            move(bot, ctx, link.start)
            return RUNNING
        end
        if not link.grounded or bot.client.normal[3] < 0.7
            or p[3] + bot.mins[3] > link.start[3] + 30 then
            return RUNNING
        end
        -- Rise inside the shaft before steering across its lip.
        local rise = math.max(link.finish[3] - p[3], 0) + 100
        bot.velocity = {0, 0, math.sqrt(2 * 800 * rise)}
        state.launched = true
        return RUNNING
    end
    if link.grounded and link.velocity[3] <= 0 then
        if p[3] < link.finish[3] - 80 then
            state.launched = nil
            state.clearedLip = nil
            return RUNNING
        end
        move(bot, ctx, link.finish)
    else
        state.clearedLip = state.clearedLip or above_lip
        local target = state.clearedLip and link.finish or link.start
        local x, y = (target[1] - p[1]) * 8, (target[2] - p[2]) * 8
        local scale = math.min(1, 260 / math.max(1, math.sqrt(x*x + y*y)))
        bot.velocity = {x * scale, y * scale, link.velocity[3]}
    end
    return RUNNING
end

usstremor_ladder_climb = function(bot, ctx, link, state)
    local p = bot.origin
    local feet = p[3] + bot.mins[3]
    if link.grounded and feet >= link.finish[3] - 16 and near_xy(p, link.finish, 24) then
        return SUCCESS
    end
    if link.elapsedMs > 8500 then return FAILURE end
    if feet >= link.finish[3] - 8 then state.leaving = true end
    if state.leaving then
        move(bot, ctx, link.finish)
        return RUNNING
    end
    local facing = (link.start[1] > 2000 or
        (link.start[1] > 1000 and link.start[2] > -95)) and -1 or 1
    ctx:aimAt({link.start[1], p[2] + facing * 32, p[3] + 128})
    ctx:moveInDir("forward")
    if link.grounded and feet < link.start[3] + 45 then ctx:jump() end
    return RUNNING
end

function usstremor_ladder_drop(bot, ctx, link)
    local p = bot.origin
    local feet = p[3] + bot.mins[3]
    if link.grounded and math.abs(feet - link.finish[3]) <= 24 and near_xy(p, link.finish, 22) then
        return SUCCESS
    end
    if link.elapsedMs >= 5000 then return FAILURE end

    -- Keep the drop inside the ladder opening and limit the landing speed.
    local x, y = (link.finish[1] - p[1]) * 8, (link.finish[2] - p[2]) * 8
    local speed = math.max(1, math.sqrt(x*x + y*y))
    local scale = math.min(1, 210 / speed)
    if link.grounded and feet > link.finish[3] + 64 and speed > 8 then
        scale = math.max(scale, 65 / speed)
    end
    ctx:aimAt({link.finish[1], link.finish[2], p[3]})
    bot.velocity = {x * scale, y * scale, math.max(-380, link.velocity[3])}
    return RUNNING
end

local function mover(id)
    return sgame.entity.find_by_id(id)
end

local function car_at(car, stop)
    return navcons.distance(car.current_origin, stop.car) <= 3
end

local function within_boarding_range(car, stop)
    return navcons.distance(car.current_origin, stop.car) <= 38
end

local function on_car(bot, link, car)
    if not link.grounded then return false end
    local p = bot.origin
    local hit = world.trace(p, {0, 0, 0}, {0, 0, 0},
        {p[1], p[2], p[3] - 80}, bot.number, world.MASK_PLAYERSOLID, 0)
    return hit.entityNum == car.number
end

local lower = {
    car = {-160, -1702, -545}, button = "func_button_1",
    wait = {72, -1704}, lineUp = {20, -1692}, stand = {20, -1675},
    boarding = {24, -1720},
}
local upper = {
    car = {-160, -2376, -104}, wait = {-160, -2560},
}

local function button_down(button)
    return math.abs(button.current_origin[3]) > 0.5
end

local function approach_slowly(bot, ctx, link, point, speed, vertical)
    local p = bot.origin
    local x, y = (point[1] - p[1]) * 7, (point[2] - p[2]) * 7
    local scale = math.min(1, speed / math.max(1, math.sqrt(x*x + y*y)))
    bot.velocity = {x * scale, y * scale, vertical or link.velocity[3]}
    ctx:aimAt({point[1], point[2], p[3]})
end

local function press_button(bot, ctx, link, from, state)
    local p = bot.origin
    if not state.linedUp then
        if not state.atApproach then
            state.atApproach = near_xy(p, from.wait, 27)
            if not state.atApproach then
                approach_slowly(bot, ctx, link, from.wait, 150)
                return
            end
        end
        state.linedUp = near_xy(p, from.lineUp, 15)
        if not state.linedUp then
            approach_slowly(bot, ctx, link, from.lineUp, 150)
            return
        end
    end

    state.nextHop = state.nextHop or link.elapsedMs + 700
    local hop
    if link.grounded and near_xy(p, from.stand, 23) and link.elapsedMs >= state.nextHop then
        -- A low hop lets shorter hulls and hulls stopped by the sill reach
        -- the button face without overshooting the ledge.
        hop = 185
        state.nextHop = link.elapsedMs + 650
    end
    approach_slowly(bot, ctx, link, from.stand, 105, hop)
end

local function call_then_send(from, to)
    return function(bot, ctx, link, state)
        local car, button = mover("func_train_0"), mover(from.button)
        if not car or not button then return FAILURE end

        local atDeparture = car_at(car, from)
        if button_down(button) then
            -- A call can start the car after the bot has left the button.
            if atDeparture and state.sending then return SUCCESS end
            return FAILURE
        end
        if not atDeparture and not car_at(car, to) then return FAILURE end
        if link.elapsedMs >= 4000 then return FAILURE end

        state.sending = atDeparture
        press_button(bot, ctx, link, from, state)
        return RUNNING
    end
end

local function board(from)
    return function(bot, ctx, link, state)
        local car = mover("func_train_0")
        if not car then return FAILURE end
        local center = car.current_origin
        if on_car(bot, link, car) then
            if near_xy(bot.origin, center, 40) then return SUCCESS end
            move(bot, ctx, center)
        elseif within_boarding_range(car, from) then
            if from.boarding and not state.aligned then
                state.aligned = near_xy(bot.origin, from.boarding, 16)
                if not state.aligned then
                    approach_slowly(bot, ctx, link, from.boarding, 220)
                    return RUNNING
                end
            end
            approach_slowly(bot, ctx, link, from.car, 300)
        else
            return FAILURE
        end
        return RUNNING
    end
end

local function ride_to(to)
    return function(bot, ctx, link)
        local car = mover("func_train_0")
        if not car then return FAILURE end
        if car_at(car, to) then return SUCCESS end
        if on_car(bot, link, car) and not near_xy(bot.origin, car.current_origin, 48) then
            move(bot, ctx, car.current_origin)
        end
        return RUNNING
    end
end

local function elevator(from, to)
    return navcons.sequence({timeoutMs = 33000}, call_then_send(from, to), board(from),
        ride_to(to), navcons.go_to({to.wait[1], to.wait[2], to.car[3] + 24}, 24, 4000, 64),
        navcons.go_to(function(_, _, link) return link.finish end, 22, 4000, 64))
end

usstremor_elevator_up = elevator(lower, upper)

local classes = {
    "builder", "builderupg", "level0", "level1", "level2", "level2upg",
    "level3", "level3upg", "level4", "levelfly", "human_naked", "human_bsuit",
}
local workflow = sgame.workflow
if usstremorDoor then
    workflow.cancel(usstremorDoor.task)
    for _, handle in ipairs(usstremorDoor.handles or {}) do world.remove_obstacle(handle) end
    for _, handles in pairs(usstremorDoor.obstacles or {}) do
        for _, handle in ipairs(handles) do world.remove_obstacle(handle) end
    end
end
local door = {obstacles = {}}
usstremorDoor = door
local function sync_obstacle(id, closed, mins, maxs)
    local handles = door.obstacles[id]
    if closed and not handles then
        handles = {}
        for _, class in ipairs(classes) do
            local handle = world.add_obstacle(class, mins, maxs)
            if handle then handles[#handles + 1] = handle end
        end
        door.obstacles[id] = handles
    elseif not closed and handles then
        for _, handle in ipairs(handles) do world.remove_obstacle(handle) end
        door.obstacles[id] = nil
    end
end

local function update_obstacles()
    local car = mover("func_train_0")
    if not car then return end

    -- Use the entire brush, including the walls beside the shaft links.
    local x, y, z = table.unpack(upper.car)
    local mins, maxs = car.mins, car.maxs
    sync_obstacle("upper_deck", car_at(car, upper),
        {x + mins[1], y + mins[2], z + mins[3]},
        {x + maxs[1], y + maxs[2], z + maxs[3]})
end
update_obstacles()
door.task = workflow.run(function()
    while true do
        workflow.wait_ms(25)
        update_obstacles()
    end
end)
