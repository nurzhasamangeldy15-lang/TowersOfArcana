--!strict

--[[
	Who gets credit for defeating an enemy (pure logic, unit tested; no services, no Roblox objects).

	Several players can fight one enemy (and later one boss). Each hit is recorded per player; when the
	enemy dies, everyone whose contribution is real shares the kill (quest progress, XP). Rules, all checked
	by the server, never by the client:
	  - the damage must be recent (within windowSeconds of the death);
	  - the damage must be at least minDamageFraction of the enemy's max health (and minDamageAbs), so a
	    single scratch from a passer-by does not count;
	  - the player who dealt the final blow always counts if they dealt damage;
	  - the distance check (a player far away does not share the kill) is done by the caller, which knows positions.
	Players with no recorded damage never get credit.
]]

export type Entry = {
	damage: number,
	lastAt: number,
}

export type Config = {
	windowSeconds: number,
	minDamageFraction: number,
	minDamageAbs: number,
	maxDistance: number, -- studs, used by the caller
}

local Contribution = {}

Contribution.Default = {
	windowSeconds = 30,
	minDamageFraction = 0.1,
	minDamageAbs = 1,
	maxDistance = 120,
} :: Config

function Contribution.Record(map: { [any]: Entry }, key: any, amount: number, now: number)
	if amount ~= amount or amount <= 0 then
		return
	end
	local entry = map[key]
	if entry then
		entry.damage += amount
		entry.lastAt = now
	else
		map[key] = { damage = amount, lastAt = now }
	end
end

-- Keys that qualify for credit, killer first. killer may be nil (environmental death).
function Contribution.Qualified(map: { [any]: Entry }, maxHealth: number, now: number, killer: any, config: Config?): { any }
	local cfg = config or Contribution.Default
	local needed = math.max(cfg.minDamageAbs, cfg.minDamageFraction * maxHealth)
	local result: { any } = {}
	local killerEntry = if killer ~= nil then map[killer] else nil
	if killer ~= nil and killerEntry ~= nil and killerEntry.damage > 0 then
		table.insert(result, killer)
	end
	for key, entry in map do
		if key ~= killer and entry.damage >= needed and now - entry.lastAt <= cfg.windowSeconds then
			table.insert(result, key)
		end
	end
	return result
end

return Contribution
