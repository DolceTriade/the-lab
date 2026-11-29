local constants = require("bots/consts.lua")

local function print_table(tbl, indent, visited)
    indent = indent or 0
    visited = visited or {}

    if type(tbl) ~= "table" then
        print(tostring(tbl))
        return
    end

    if visited[tbl] then
        print(string.rep("  ", indent) .. "<circular reference>")
        return
    end
    visited[tbl] = true

    local prefix = string.rep("  ", indent)
    print(prefix .. "{")

    for k, v in pairs(tbl) do
        local key_str = type(k) == "string" and k or "[" .. tostring(k) .. "]"
        if type(v) == "table" then
            io.write(prefix .. "  " .. key_str .. " = ")
            print_table(v, indent + 1, visited)
        else
            local val_str = type(v) == "string" and string.format("%q", v) or tostring(v)
            print(prefix .. "  " .. key_str .. " = " .. val_str)
        end
    end

    print(prefix .. "}")
end

function jump_to_end2(bot, ctx, link, state)
    print_table(state)
    if state.jumped then
        print('success')
        return constants.STATUS_SUCCESS
    end
    ctx:aimAt(link.finish)

    if link.grounded and not state.jumped then
        state.jumped = ctx:jumpInDir(1) == constants.STATUS_SUCCESS
    else
        ctx:move(127, 0)
    end

    return constants.STATUS_RUNNING
end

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
