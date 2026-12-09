--!strict
-- The forge attempt: Begin takes the cost and fills pity, the server runs the heat clock, judges strikes on its own
-- clock, and one quench roll ends it. Part of Inventory (it writes Inventory.Forge and Upgrades). See docs/MVP-SPEC.md,
-- "Forge: heat, strike and quench".

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Forge = require(ReplicatedStorage.Shared.Items.Forge)
local Items = require(ReplicatedStorage.Shared.Items.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Weather = require(ReplicatedStorage.Shared.Weather)

local PlayerData = require(script.Parent.Parent.PlayerData)
local Progression = require(script.Parent.Parent.Progression)
local Story = require(script.Parent.Parent.Story)

-- shortcut: stands in for GateSurge.isForgeCold (#91); swap the require in when #91 merges.
local GateSurge = {
	isForgeCold = function(): boolean
		return false
	end,
}

type ForgeSaved = {
	Pity: { [string]: number },
	History: { [string]: { Attempts: number, Best: number } },
	Elements: { [string]: string },
}
type Saved = { Items: { [string]: number }, Upgrades: { [string]: number }, Forge: ForgeSaved? }
type Attempt = {
	player: Player,
	inv: Saved, -- held so a leaving player's attempt still resolves
	itemId: string,
	reach: number,
	station: Vector3,
	startAt: number,
	hotSeconds: number,
	strikes: number,
	bonus: number,
	lastStrike: number,
	guaranteed: boolean,
	fails: number, -- pity count before this attempt's +1, so a full bar (fails >= needed) means guaranteed
	charm: boolean,
	weather: number, -- weather materials added for +5% each (0 on a pity attempt)
	essence: string?,
	pumps: number,
	lastPump: { [Player]: number },
	paid: { [Player]: boolean },
	done: boolean,
}

export type Context = {
	saved: (Player) -> any,
	changed: (Player, boolean?) -> (),
	alive: (Player) -> boolean,
	free: (Player) -> boolean, -- alive and not in combat
	nextCost: (Player, any) -> (number?, { [string]: number }?),
	count: (Player, string) -> number,
	remove: (Player, string, number) -> boolean,
}

local M = {}

local ctx: Context
local attempts: { [Player]: Attempt } = {}

local function rootOf(player: Player): BasePart?
	local root = if player.Character then player.Character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- The position of the nearest tagged Forge within range of `position`, or nil.
local function stationNear(position: Vector3, range: number): Vector3?
	local best: Vector3? = nil
	local bestDistance = range
	for _, forge in CollectionService:GetTagged("Forge") do
		local at = if forge:IsA("BasePart")
			then forge.Position
			elseif forge:IsA("Model") then forge:GetPivot().Position
			else nil
		if at and (at - position).Magnitude <= bestDistance then
			best, bestDistance = at, (at - position).Magnitude
		end
	end
	return best
end

local function forgeData(inv: Saved): ForgeSaved
	local data = inv.Forge
	if data == nil then
		data = { Pity = {}, History = {}, Elements = {} }
		inv.Forge = data
	end
	return data :: ForgeSaved
end

-- Who sees an attempt: its owner and everyone within WATCH_RANGE of the station.
local function audience(a: Attempt): { Player }
	local list = { a.player }
	for _, other in Players:GetPlayers() do
		local root = rootOf(other)
		if other ~= a.player and root and (root.Position - a.station).Magnitude <= Forge.WATCH_RANGE then
			table.insert(list, other)
		end
	end
	return list
end

-- The chance the quench will roll with: 1 on a guaranteed attempt, else base + strike bonus (capped).
local function shownChance(a: Attempt, bonus: number): number
	return if a.guaranteed then 1 else Forge.chance(a.reach, bonus, a.charm, a.weather)
end

local function sendState(a: Attempt, empty: boolean)
	local payload: any = { owner = a.player.UserId, over = true } -- tells watchers whose attempt ended
	if not empty then
		payload = {
			itemId = a.itemId,
			owner = a.player.UserId,
			reach = a.reach,
			chance = shownChance(a, 0),
			pityFails = a.fails,
			pityNeeded = Forge.pityNeeded(a.reach),
			startAt = a.startAt,
			station = a.station,
			heatEndsAt = a.startAt + Forge.HEAT_SECONDS,
			hotSeconds = a.hotSeconds,
			charm = a.charm,
			weather = a.weather,
			essence = a.essence,
		}
	end
	for _, who in audience(a) do
		Net.fire("Forge.State", who, payload)
	end
end

local function resolve(a: Attempt, reason: string)
	if a.done then
		return
	end
	a.done = true
	if attempts[a.player] == a then
		attempts[a.player] = nil
	end
	local data = forgeData(a.inv)
	local chance = shownChance(a, a.bonus)
	local success = reason ~= "Crack" and (a.guaranteed or math.random() < chance)
	local history: { Attempts: number, Best: number } = data.History[a.itemId] or { Attempts = 0, Best = 0 }
	history.Attempts += 1
	data.History[a.itemId] = history
	if success then
		a.inv.Upgrades[a.itemId] = a.reach
		data.Pity[a.itemId] = 0
		history.Best = math.max(history.Best, a.reach)
		if a.essence then
			data.Elements[a.itemId] = Forge.essences[a.essence]
		end
	end
	local pity = success and a.guaranteed and Forge.pityNeeded(a.reach) > 0
	Net.fire("Forge.Result", a.player, {
		itemId = a.itemId,
		success = success,
		reach = a.reach,
		reason = reason,
		chance = chance,
		pity = pity,
	})
	sendState(a, true)
	if a.player.Parent == Players then
		ctx.changed(a.player, success)
	end
	-- last, so an error here cannot skip the data writes, the result, the state or the save mark above
	if success then
		Story.progress(a.player, "upgrade", nil)
		if a.reach >= Forge.ANNOUNCE_AT then
			Net.fireAll("Forge.Announce", { name = a.player.DisplayName, itemId = a.itemId, reach = a.reach })
		end
	end
end

local function begin(player: Player, itemId: string, essenceId: string?, useCharm: boolean?, weatherMaterials: number?)
	local inv: Saved? = ctx.saved(player)
	local root = rootOf(player)
	local gold, materials = ctx.nextCost(player, itemId)
	if inv == nil or root == nil or gold == nil or materials == nil then
		return
	end
	for material, n in materials do
		if ctx.count(player, material) < n then
			return
		end
	end
	local charm = useCharm == true
	if charm and ctx.count(player, Forge.CHARM) < 1 then
		return
	end
	if essenceId ~= nil and ctx.count(player, essenceId) < 1 then
		return
	end
	local reach = (inv.Upgrades[itemId] or 0) + 1
	local fails = (forgeData(inv).Pity[itemId] or 0)
	local guaranteed = fails >= Forge.pityNeeded(reach)
	-- Any-weather cost of high levels, then the optional bonus count (not used, not taken, on a pity attempt).
	local owned: { [string]: number } = {}
	for _, id in Weather.materials() do
		owned[id] = ctx.count(player, id)
	end
	local anyWeather = (Items.byId[itemId].upgrade.anyWeather or 0) * math.max(0, reach - 3)
	local bonus = if guaranteed then 0 else math.clamp(weatherMaterials or 0, 0, Weather.FORGE_MAX)
	local weatherTaken = Weather.take(owned, anyWeather + bonus)
	if weatherTaken == nil then
		return
	end
	local station = stationNear(root.Position, Forge.RANGE)
	if station == nil or not Progression.spendGold(player, gold, "Forge " .. itemId) then
		return
	end
	for material, n in materials do
		ctx.remove(player, material, n) -- cannot fail: counted above, and nothing yields in between
	end
	for material, n in weatherTaken do
		ctx.remove(player, material, n)
	end
	if charm then
		ctx.remove(player, Forge.CHARM, 1)
	end
	if essenceId then
		ctx.remove(player, essenceId, 1)
	end

	forgeData(inv).Pity[itemId] = fails + 1 -- taken with the cost, so a save never holds one without the other
	local now = workspace:GetServerTimeNow()
	local a: Attempt = {
		player = player,
		inv = inv,
		itemId = itemId,
		reach = reach,
		station = station,
		startAt = now,
		hotSeconds = Forge.HOT_SECONDS,
		strikes = 0,
		bonus = 0,
		lastStrike = -1,
		guaranteed = guaranteed,
		fails = fails,
		charm = charm,
		weather = bonus,
		essence = essenceId,
		pumps = 0,
		lastPump = {},
		paid = {},
		done = false,
	}
	attempts[player] = a
	sendState(a, false)
	ctx.changed(player)
	task.spawn(function()
		while not a.done do
			task.wait(0.25)
			local here = rootOf(player)
			if
				player.Parent ~= Players
				or workspace:GetServerTimeNow() - a.startAt >= Forge.TIMEOUT
				or here == nil
				or (here.Position - a.station).Magnitude > Forge.RANGE
				or not ctx.alive(player)
			then
				resolve(a, if workspace:GetServerTimeNow() - a.startAt >= Forge.TIMEOUT then "Timeout" else "Left")
			end
		end
	end)
end

local function strike(player: Player)
	local a = attempts[player]
	if a == nil or a.done then
		return
	end
	local received = workspace:GetServerTimeNow()
	if received - a.lastStrike < Forge.MIN_GAP or a.strikes >= Forge.MAX_STRIKES then
		return
	end
	local ok, ping = pcall(function()
		return player:GetNetworkPing()
	end)
	local grace = if ok and type(ping) == "number" then math.clamp(ping, 0, Forge.PING_GRACE) else 0
	a.lastStrike = received
	a.strikes += 1
	local quality = Forge.quality(received - grace - a.startAt, a.hotSeconds)
	a.bonus = math.min(Forge.BONUS_CAP, a.bonus + Forge.strikeBonus(quality))
	local cracked = math.random() < Forge.crackChance(a.strikes, quality == "Miss", a.charm)
	Net.fire("Forge.Hit", player, {
		quality = quality,
		strikes = a.strikes,
		bonus = a.bonus,
		chance = shownChance(a, a.bonus),
		crackChance = Forge.crackChance(a.strikes + 1, false, a.charm),
	})
	if cracked then
		resolve(a, "Crack")
	end
end

local function bellows(helper: Player, ownerUserId: number)
	local owner = Players:GetPlayerByUserId(ownerUserId)
	local a = if owner then attempts[owner] else nil
	local root = rootOf(helper)
	local now = workspace:GetServerTimeNow()
	if
		a == nil
		or a.done
		or helper == a.player
		or root == nil
		or (root.Position - a.station).Magnitude > Forge.RANGE
		or not ctx.free(helper)
		or a.pumps >= Forge.BELLOWS_MAX
		or now - (a.lastPump[helper] or -10) < Forge.BELLOWS_COOLDOWN
	then
		return
	end
	a.lastPump[helper] = now
	a.pumps += 1
	a.hotSeconds += Forge.BELLOWS_EXTRA
	sendState(a, false) -- the heat bar follows the longer hot window
	if not a.paid[helper] then
		a.paid[helper] = true
		Progression.addXp(helper, Forge.HELPER_XP, "ForgeBellows")
		if not a.paid[a.player] then
			a.paid[a.player] = true
			Progression.addXp(a.player, Forge.HELPER_XP, "ForgeBellows")
		end
	end
end

function M.start(context: Context)
	ctx = context
	for _, name in { "Forge.State", "Forge.Hit", "Forge.Result", "Forge.Announce" } do
		Net.declare(name)
	end

	Net.on("Forge.Begin", {
		check = function(player, itemId, essenceId, useCharm, weatherMaterials)
			return type(itemId) == "string"
				and (weatherMaterials == nil or type(weatherMaterials) == "number" and weatherMaterials % 1 == 0 and weatherMaterials >= 0 and weatherMaterials <= Weather.FORGE_MAX)
				and (essenceId == nil or type(essenceId) == "string" and Forge.essences[essenceId] ~= nil)
				and (useCharm == nil or type(useCharm) == "boolean")
				and (essenceId == nil or Items.byId[itemId] ~= nil and Items.byId[itemId].slot == "Weapon")
				and attempts[player] == nil
				and ctx.free(player)
				and not GateSurge.isForgeCold()
		end,
		perSecond = 1,
	}, begin)

	Net.on("Forge.Strike", {
		check = function(player)
			return attempts[player] ~= nil
		end,
		perSecond = 6,
	}, strike)

	Net.on("Forge.Quench", {
		check = function(player)
			return attempts[player] ~= nil
		end,
		perSecond = 2,
	}, function(player)
		local a = attempts[player]
		if a then
			resolve(a, "Quench")
		end
	end)

	Net.on("Forge.Bellows", {
		check = function(_, ownerUserId)
			return type(ownerUserId) == "number" and ownerUserId % 1 == 0
		end,
		perSecond = 2,
	}, bellows)

	PlayerData.onLeaving(function(player)
		local a = attempts[player]
		if a then
			resolve(a, "Left")
		end
	end)
end

return M
