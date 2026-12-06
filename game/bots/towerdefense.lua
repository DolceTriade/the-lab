-- Team-wide assault behavior: bots converge on the enemy base and fight
-- anything they encounter along the way.
local constants = require("bots/consts.lua")
local PMF_QUEUED = constants.PMF_QUEUED
local STATUS_FAILURE = constants.STATUS_FAILURE

local common = require("bots/common.lua")
local cache = require("bots/cache.lua")
local is_alien = common.is_alien
local is_human = common.is_human
local should_spawn = common.should_spawn
local try_evolve_targets = common.try_evolve_targets
local ALIEN_EVOLVE_TARGETS = common.ALIEN_EVOLVE_TARGETS
local COMBAT_RETRY_MS = 5000
local FAILED_COMBAT_TARGETS = {}

local function assault_targets(team)
	if is_human(team) then
		-- Humans push the alien core, then use nearby spawn structures if it is
		-- gone or there is no usable path to it.
		return { "overmind", "eggpod" }
	end

	if is_alien(team) then
		-- Aliens push the human core, then the team's spawn network.
		return { "reactor", "telenode" }
	end

	return nil
end

local function swarm_target(team, mind, ctx)
	local targets = assault_targets(team)
	if not targets then
		return ctx:roam()
	end

	for _, name in ipairs(targets) do
		local target = mind:closestBuilding(name)
		if target and target.kind == "entity" and target.entity then
			local status = ctx:moveTo(name)
			if status ~= STATUS_FAILURE then
				return status
			end
		end
	end

	-- No strategic structure is available or reachable. Roam to recover a
	-- movement goal; the next behavior tick will reconsider the base targets.
	return ctx:roam()
end

local function fight_target(self, enemy, ctx)
	if not enemy then
		return STATUS_FAILURE
	end

	local number = self.number
	local now = sgame.level.time
	local failed = FAILED_COMBAT_TARGETS[number]
	if failed and failed.number == enemy.number then
		if failed.retry_at > now then
			return STATUS_FAILURE
		end
	else
		failed = nil
	end

	local status = ctx:fight()
	if status == STATUS_FAILURE then
		FAILED_COMBAT_TARGETS[number] = {
			number = enemy.number,
			retry_at = now + COMBAT_RETRY_MS,
		}
	else
		FAILED_COMBAT_TARGETS[number] = nil
	end

	return status
end

return function(self, ctx)
	cache.refresh()

	if should_spawn(self, PMF_QUEUED) then
		return common.spawn_as_team_default(self.team, ctx, "level0", "rifle")
	end

	local client = self.client
	local mind = self.bot and self.bot.mind
	if not client or not mind then
		return ctx:roam()
	end

	-- Keep combat responsive while the strategic objective remains shared by
	-- every bot on the team.
	local enemy = common.target_entity(mind.bestEnemy)
	local combat_status = fight_target(self, enemy, ctx)
	if combat_status ~= STATUS_FAILURE then
		return combat_status
	end

	-- The game enables only the current wave's alien classes. The shared
	-- evolve list contains combat classes and deliberately excludes builders.
	if is_alien(self.team) then
		local status = try_evolve_targets(self, ctx, client, sgame.level, ALIEN_EVOLVE_TARGETS)
		if status ~= STATUS_FAILURE then
			return status
		end
	end

	return swarm_target(self.team, mind, ctx)
end
