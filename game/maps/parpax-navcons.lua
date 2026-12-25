package.loaded["lua/navcons.lua"] = nil
local navcons = require("lua/navcons.lua")
local rideTimeout = { timeoutMs = 3000 }

-- The main up car must be down to reach its touch button.
local upLift = navcons.define_lift({
    platformId = "func_plat_3",
    floors = { lower = 130, upper = 834 },
    callPoints = { lower = { 1132, -2828, 130 } },
    jumpPoints = { lower = { 1132, -2840 } },
    boardPoints = {
        lower = { 1134, -2922, 130 },
        upper = { 1134, -2922, 834 },
    },
})

-- The main down car must be up to reach its touch button.
local downLift = navcons.define_lift({
    platformId = "func_plat_0",
    floors = { lower = 130, upper = 834 },
    callPoints = { upper = { 916, -2828, 834 } },
    jumpPoints = { upper = { 916, -2840 } },
    boardPoints = {
        lower = { 914, -2922, 130 },
        upper = { 914, -2922, 834 },
    },
})

-- Board the side-storage lift only when it is down. Its touch button is
-- across the platform from the route entrance.
local sideLift = navcons.define_lift({
    platformId = "func_plat_2",
    floors = { lower = 98, upper = 834 },
    callPoints = { lower = { 2563, -2324, 146 } },
    jumpPoints = { lower = { 2560, -2318 } },
    boardPoints = {
        lower = { 2560, -2256, 98 },
        upper = { 2560, -2240, 834 },
    },
    boardRadius = 28,
})

-- The short tank-room platform returns to its lower landing automatically.
local shortLift = navcons.define_lift({
    platformId = "func_plat_1",
    automatic = true,
    floors = { lower = 642, upper = 834 },
    boardPoints = {
        lower = { 860, -380, 642 },
        upper = { 860, -380, 834 },
    },
    boardRadius = 34,
})

local function button_ride(lift, fromFloor, toFloor, ridePoint, approach, boardTimeoutMs)
    return navcons.sequence(
        rideTimeout,
        lift.require_floor(fromFloor, approach),
        lift.require_floor(fromFloor, lift.board(fromFloor, boardTimeoutMs)),
        lift.depart(fromFloor, toFloor),
        lift.wait_for(toFloor, 3000, ridePoint),
        lift.leave(function(_, _, link) return link.finish end, 22, 8000)
    )
end

local approach = navcons.go_to(function(_, _, link) return link.start end, 48, 8000, 64)
elevator_up = button_ride(upLift, "lower", "upper", { 1134, -2922 }, approach, 8000)
elevator_down = button_ride(downLift, "upper", "lower", { 914, -2922 }, approach, 8000)
side_lift_up = button_ride(sideLift, "lower", "upper", { 2560, -2240 }, nil, 1000)

-- Reloads replace the controller and release the previous obstacle handles.
local workflow = sgame.workflow
local world = sgame.world
if parpaxSideLiftGate then
    workflow.cancel(parpaxSideLiftGate)
end
if parpaxLiftObstacles then
    for _, handles in pairs(parpaxLiftObstacles) do
        for _, handle in ipairs(handles) do
            world.remove_obstacle(handle)
        end
    end
end
local obstacles = {}
parpaxLiftObstacles = obstacles

local classes = {
    "builder", "builderupg", "level0", "level1", "level2", "level2upg",
    "level3", "level3upg", "level4", "levelfly", "human_naked", "human_bsuit",
}
local buttonLifts = {
    { lift = upLift, handler = "elevator_up", departure = "lower", blockedAt = "lower" },
    { lift = downLift, handler = "elevator_down", departure = "upper", blockedAt = "lower" },
    {
        lift = sideLift, handler = "side_lift_up", departure = "lower",
        blockedAt = "upper", obstacleFloor = "lower",
    },
}

local function update_obstacle(entry)
    local id = entry.lift.config.platformId
    local handles = obstacles[id]
    if not entry.lift.is_at_floor(entry.blockedAt) then
        if handles then
            for _, handle in ipairs(handles) do
                world.remove_obstacle(handle)
            end
            obstacles[id] = nil
        end
        return
    end
    if handles then
        return
    end

    local mover = sgame.entity.find_by_id(id)
    local origin, mins, maxs = mover.current_origin, mover.mins, mover.maxs
    for axis = 1, 3 do
        mins[axis] = mins[axis] + origin[axis]
        maxs[axis] = maxs[axis] + origin[axis]
    end
    handles = {}
    local function add_obstacles(lower, upper)
        for _, class in ipairs(classes) do
            local handle = world.add_obstacle(class, lower, upper)
            if handle then
                handles[#handles + 1] = handle
            end
        end
    end
    add_obstacles(mins, maxs)
    if entry.obstacleFloor then
        -- Also block the exposed floor beneath the car while it is away.
        local dz = entry.lift.config.floors[entry.obstacleFloor] - mover.origin[3]
        add_obstacles({ mins[1], mins[2], mins[3] + dz }, { maxs[1], maxs[2], maxs[3] + dz })
    end
    obstacles[id] = handles
end

local function update_lifts()
    for _, entry in ipairs(buttonLifts) do
        if world.set_navcon_enabled then
            world.set_navcon_enabled(entry.handler, entry.lift.is_at_floor(entry.departure))
        end
        update_obstacle(entry)
    end
end
update_lifts()
parpaxSideLiftGate = workflow.run(function()
    while true do
        workflow.wait_ms(25)
        update_lifts()
    end
end)

short_lift_up = navcons.sequence(
    rideTimeout,
    navcons.go_to(function(_, _, link) return link.start end, 48, 8000, 64),
    shortLift.wait_for("lower", 15000),
    shortLift.board("lower", 8000),
    shortLift.wait_for("upper", 15000),
    shortLift.leave(function(_, _, link) return link.finish end, 22, 8000)
)

wallwalk_to_end = navcons.wallwalk_to_end
bigger_jump = navcons.create_jump_to_end(300, 300)
