-- unlockteams, lockhumans, lockaliens, firebomboff, kick, defaultrot, fillbots_humans, mute, delaysd, extend, draw, kickbots, map_restart, nextmap, botskill, layout, unmute, map, poll, fillbots_aliens, fillbots, maxminers, alienfunds, minerbp, humanpve, humanraid, spectate, alienpve, firebombon

local chat = require('lua/chat.lua')
local cvars = require('lua/cvars.lua')
local difficulty = require('lua/difficulty.lua')
local highscores = require('lua/highscores.lua')
local mode = require('lua/mode.lua')

require('lua/datarequests.lua')

local function disableModeBotVotes()
    local disabled = Cvar.get('g_disabledVoteCalls') or ''
    local modePath = mode.Mode()
    local modeTeam = mode.Team()
    local toDisable = {}
    if modePath == 'lua/pve.lua' then
        toDisable = { 'fillbots' }
        toDisable[#toDisable + 1] = modeTeam == 'human' and 'fillbots_aliens' or 'fillbots_humans'
    elseif modePath == 'towerdefense/game.lua' then
        toDisable = { 'fillbots', 'fillbots_humans', 'fillbots_aliens' }
    end
    if #toDisable == 0 then return end

    local disabledSet = {}
    for vote in disabled:gmatch('[^,%s]+') do disabledSet[vote:lower()] = true end
    for _, vote in ipairs(toDisable) do disabledSet[vote] = true end
    local votes = {}
    for vote in pairs(disabledSet) do votes[#votes + 1] = vote end
    table.sort(votes)
    cvars.set('g_disabledVoteCalls', table.concat(votes, ','))
end

disableModeBotVotes()

local function validLayout(layout, team)
    if type(layout) ~= 'string' or not layout:match('^[%w_%-]+$') then return false end
    if layout == 'builtin' then return true end
    if team ~= 'human' and team ~= 'alien' then return false end
    if layout:sub(1, #team + 1) ~= team .. '-' then return false end
    local map = Cvar.get('mapname')
    for _, file in ipairs(File.list('layouts/' .. map, '.dat')) do
        if file == layout .. '.dat' then return true end
    end
    return false
end

local function startMode(path, team, args)
    args = args or {}
    if args[1] then
        local selected = difficulty.ParseDifficulty(string.lower(args[1]))
        if not selected then return end
        difficulty.SetDifficulty(selected)
    end
    if args[2] then
        if not validLayout(args[2], team) then return end
        Cvar.set('g_layouts', args[2])
    end
    mode.SetMode(path, team)
    Cmd.exec('map_restart')
end

local function modeVote(command, description, team, args)
    if #args > 2 then return false end
    local selected
    if args[1] then
        selected = difficulty.ParseDifficulty(string.lower(args[1]))
        if not selected then return false end
    else
        selected = difficulty.GuessDifficulty()
    end
    if not selected then return false end
    local selectedName = difficulty.DifficultyString(selected)
    local layout = args[2] or 'builtin'
    if not validLayout(layout, team) then return false end
    return true, command .. ' ' .. selectedName .. ' ' .. layout,
        description .. ' (difficulty: ' .. selectedName .. ', layout: ' .. layout .. ')'
end


sgame.RegisterVote('instabuild', { type = 'V_PUBLIC', target = 'T_NONE' }, function(ent, team, args)
    cvars.addCleanup('g_instantBuilding')
    local instabuild = cvars.parseBool(Cvar.get('g_instantBuilding'))
    local status = instabuild and '^1OFF^*' or '^2ON^*'
    return true, 'toggle g_instantBuilding', 'Toggle instant building: ' .. status
end)

sgame.RegisterVote('devmap', { type = 'V_PUBLIC', target = 'T_NONE' }, function(ent, team, args)
    local layout = ''
    if #args > 0 then
        layout = args[1]
    end
    local map = Cvar.get('mapname')
    return true, 'devmap ' .. map, 'Enable devmap on current map'
end)

sgame.RegisterVote('botskill', { type = 'V_PUBLIC', target = 'T_OTHER' }, function(ent, team, args)
    local skill = tonumber(args[1])
    if not skill or skill < 1 or skill > 9 then
        local num = -2
        if not ent then
            num = ent.number
        end
        chat.Say(ent, 'Must pass in a skill between 1 and 7')
        return false
    end

    return true, 'setg g_bot_defaultSkill ' .. skill .. ';bot skill ' .. skill, 'Set bot skill level to: ' .. skill
end)

sgame.RegisterVote('maxminers', { type = 'V_PUBLIC', target = 'T_OTHER' }, function(ent, team, args)
    local max = tonumber(args[1])
    if not max then
        local num = -2
        if not ent then
            num = ent.number
        end
        chat.Say(ent, 'Must pass a number for max miners or -1 for infinite')
        return false
    end

    return true, 'setg g_maxMiners ' .. max, 'Set max number of miners per team to: ' .. max
end)

sgame.RegisterVote('alienbp', { type = 'V_PUBLIC', target = 'T_OTHER' }, function(ent, team, args)
    local bp = tonumber(args[1])
    if not bp or bp <= 0 then
        local num = -2
        if not ent then
            num = ent.number
        end
        chat.Say(ent, 'Must pass a positive number for alienbp')
        return false
    end

    return true, 'setg g_BPInitialBudgetAliens ' .. bp, 'Set Alien BP to: ' .. bp
end)

sgame.RegisterVote('humanbp', { type = 'V_PUBLIC', target = 'T_OTHER' }, function(ent, team, args)
    local bp = tonumber(args[1])
    if not bp or bp <= 0 then
        local num = -2
        if not ent then
            num = ent.number
        end
        chat.Say(ent, 'Must pass a positive number for humanbp')
        return false
    end

    return true, 'setg g_BPInitialBudgetHumans ' .. bp, 'Set Human BP to: ' .. bp
end)

sgame.RegisterServerCommand('alienpve', 'Start a PVE game with players against human bots', function(args)
    startMode('lua/pve.lua', 'alien', args)
end)

sgame.RegisterVote('alienpve', { type = 'V_PUBLIC', target = 'T_NONE' }, function(ent, team, args)
    return modeVote('alienpve', 'Start Alien PVE mode (Aliens vs Human bots)!', 'alien', args)
end)

sgame.RegisterServerCommand('humanpve', 'Start a PVE game with players against alien bots', function(args)
    startMode('lua/pve.lua', 'human', args)
end)

sgame.RegisterVote('humanpve', { type = 'V_PUBLIC', target = 'T_NONE' }, function(ent, team, args)
    return modeVote('humanpve', 'Start Human PVE mode (Humans vs Alien bots)!', 'human', args)
end)

sgame.RegisterServerCommand('humanraid', 'Start a raid game with humans against an alien boss team', function(args)
    startMode('lua/raid.lua', 'human', args)
end)

sgame.RegisterVote('humanraid', { type = 'V_PUBLIC', target = 'T_NONE' }, function(ent, team, args)
    return modeVote('humanraid', 'Start Human Raid mode (Humans vs Alien boss team)!', 'human', args)
end)

sgame.RegisterServerCommand('alienraid', 'Start a raid game with aliens against an Human boss team', function(args)
    startMode('lua/raid.lua', 'alien', args)
end)

sgame.RegisterVote('alienraid', { type = 'V_PUBLIC', target = 'T_NONE' }, function(ent, team, args)
    return modeVote('alienraid', 'Start Alien Raid mode (Aliens vs Human boss team)!', 'alien', args)
end)

sgame.RegisterServerCommand('juggernaut', 'Start the Juggernaut game mode', function(args)
    startMode('juggernaut/jug.lua')
end)

sgame.RegisterVote('juggernaut', { type = 'V_PUBLIC', target = 'T_NONE' }, function(ent, team, args)
    return true, 'juggernaut', 'Start the Juggernaut game mode!'
end)

sgame.RegisterServerCommand('towerdefense', 'Start the Tower Defense game mode', function(args)
    startMode('towerdefense/game.lua', nil, args)
end)

sgame.RegisterVote('towerdefense', { type = 'V_PUBLIC', target = 'T_NONE' }, function(ent, team, args)
    return modeVote('towerdefense', 'Start the Tower Defense game mode!', nil, args)
end)

local function pairsByKeys(t, f)
    local a = {}
    for n in pairs(t) do table.insert(a, n) end
    table.sort(a, f)
    local i = 0             -- iterator variable
    local iter = function() -- iterator function
        i = i + 1
        if a[i] == nil then
            return nil
        else
            return a[i], t[a[i]]
        end
    end
    return iter
end

HIGHEST_ADMIN_H = 0
HIGHEST_ADMIN_A = 0

_BOTEQUIP_H_CVARS = {
    psaw = 'g_bot_painsaw',
    shotgun = 'g_bot_shotgun',
    lgun = 'g_bot_lasgun',
    mdriver = 'g_bot_mdriver',
    chaingun = 'g_bot_chain',
    prifle = 'g_bot_prifle',
    flamer = 'g_bot_flamer',
    lcannon = 'g_bot_lcannon',
    bsuit = 'g_bot_battlesuit',
    firebomb = 'g_bot_firebomb',
    grenade = 'g_bot_grenade',
    radar = 'g_bot_radar',
    build = 'g_bot_buildHumans',
}

_BOTEQUIP_A_CVARS = {
    level1 = 'g_bot_level1',
    level2 = 'g_bot_level2',
    level2upg = 'g_bot_level2upg',
    levelfly = 'g_bot_levelfly',
    level3 = 'g_bot_level3',
    level3upg = 'g_bot_level3upg',
    level4 = 'g_bot_level4',
    build = 'g_bot_buildAliens',
}

local boolMap = {
    [true] = "ON",
    [false] = "OFF",
}

sgame.RegisterClientCommand('botequip', function(ent, args)
    if not ent or ent.team == 'spectator' then
        chat.Say(ent, 'Must join a team to use botequip.')
        return
    end
    local t = ent.team == 'alien' and _BOTEQUIP_A_CVARS or _BOTEQUIP_H_CVARS
    local status = function()
        local txt = ''

        local first = true
        for k, v in pairsByKeys(t) do
            if first then
                first = false
            else
                txt = txt .. ', '
            end
            local val = Cvar.get(v)
            val = cvars.parseBool(val)
            txt = txt .. k .. ' = ' .. boolMap[val]
        end
        chat.Say(ent, txt)
    end
    if #args < 1 then
        status()
        return
    end

    local cmd = ''
    local txt = ''
    for _, v in ipairs(args) do
        local cvar = t[v]
        if not cvar then
            chat.Say(ent, 'Invalid equipment ' .. v)
            return
        end
        cmd = cmd .. 'toggle ' .. cvar .. '\n'
        cvars.addCleanup(cvar)
        local val = Cvar.get(cvar)
        val = cvars.parseBool(val)
        txt = txt .. v
        if val then
            txt = txt .. ' ^1Denied^*\n'
        else
            txt = txt .. ' ^2Allowed^*\n'
        end
    end
    Cmd.exec(cmd)
    chat.Say(ent, txt)
end)

sgame.RegisterClientCommand('highscore', function(ent, args)
    if #args > 1 then
        chat.Say(ent, 'Usage: /highscore [map]')
        return
    end
    local map = args[1] or Cvar.get('mapname')
    local lines = highscores.FormatMap(map)
    if not lines then
        chat.Say(ent, 'Invalid map name.')
        return
    end
    for _, line in ipairs(lines) do
        chat.Say(ent, line)
    end
end)

sgame.RegisterServerCommand('setg', 'Set a cvar for the duration of the game. After which it will be restored to the previous value.', function(args)
    if #args ~= 2 then
        print('Expected 2 args')
    end
    cvars.set(args[1], tostring(args[2]))
end)
