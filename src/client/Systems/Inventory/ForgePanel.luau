--!strict
-- The forge screen: heat bar, beat bar, Strike and Quench buttons, the exact chance and pity for your own attempt, and
-- a small "Pump bellows" panel for someone else's attempt nearby. It only shows what the server sends (Forge.State /
-- Hit / Result) and sends intent (Strike, Quench, Bellows); every roll and timing is the server's.
-- Also keeps the player's choice of essence and charm for the next Begin. See docs/MVP-SPEC.md, "Forge".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Forge = require(ReplicatedStorage.Shared.Items.Forge)
local Items = require(ReplicatedStorage.Shared.Items.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Banners = require(script.Parent.Parent.Banners)
local Theme = require(script.Parent.Parent.Parent.Theme)

-- `over` is the end of the attempt of `owner`; the other fields are absent then.
type State = {
	owner: number,
	over: boolean?,
	itemId: string,
	reach: number,
	chance: number,
	pityFails: number,
	pityNeeded: number,
	startAt: number,
	station: Vector3,
	heatEndsAt: number,
	hotSeconds: number,
	charm: boolean,
	essence: string?,
}

local ForgePanel = {}

local COST = "A failed or cracked forge loses the materials." -- the status line until a strike or result replaces it

ForgePanel.charm = false
ForgePanel.weather = 0 -- weather materials to add to the next attempt (0 to Weather.FORGE_MAX)
ForgePanel.essence = nil :: string?

local panel: Frame
local title: TextLabel
local info: TextLabel
local status: TextLabel
local heatFill: Frame
local beatFill: Frame
local watchPanel: Frame
local watchLabel: TextLabel
local pumpButton: TextButton
local own: State? = nil
local watched: { [number]: State } = {} -- other players' attempts near us, by owner
local strikes = 0
local chance = 0
local crackChance = 0

-- The watched attempt shown on the bellows panel: the newest one still running.
local function watchedNow(): State?
	local best: State? = nil
	for owner, attempt in watched do
		if workspace:GetServerTimeNow() - attempt.startAt > Forge.TIMEOUT then
			watched[owner] = nil -- a watcher who walked away never gets the end message
		elseif best == nil or attempt.startAt > best.startAt then
			best = attempt
		end
	end
	return best
end

local function render()
	local watching = if own == nil then watchedNow() else nil
	watchPanel.Visible = watching ~= nil
	if watching then
		local item = Items.byId[watching.itemId]
		local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		local near = root ~= nil and ((root :: BasePart).Position - watching.station).Magnitude <= Forge.RANGE
		watchLabel.Text = `Someone is forging {if item then item.name else watching.itemId} +{watching.reach}`
			.. if near then "" else ": get closer"
		pumpButton.Active = near -- the server still checks the distance
		pumpButton.AutoButtonColor = near
		pumpButton.TextTransparency = if near then 0 else 0.6
	end
	panel.Visible = own ~= nil or status.Text ~= COST
	local current = own
	if current == nil then
		return
	end
	local item = Items.byId[current.itemId]
	title.Text = `Forging {if item then item.name else current.itemId} +{current.reach}`
	info.Text = `Chance {math.floor(chance * 100 + 0.5)}%   Bonus luck {current.pityFails}/{current.pityNeeded}`
		.. `   Strikes {strikes}   Crack {math.floor(crackChance * 100 + 0.5)}%`
end

-- The next essence in the cycle none -> each essence -> none, for the bag's selector.
function ForgePanel.cycleEssence()
	local order = {}
	for id in Forge.essences do
		table.insert(order, id)
	end
	table.sort(order)
	local index = if ForgePanel.essence then table.find(order, ForgePanel.essence) else 0
	ForgePanel.essence = order[(index or 0) + 1]
end

function ForgePanel.start()
	local gui = Theme.screen("Forge", 25)
	panel = Theme.panel(gui, {
		Size = UDim2.fromOffset(300, 196),
		-- under the objective banner, clear of the Story dialogue and objective at the bottom centre
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 94),
		Visible = false,
	})
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		Banners.hold("forge", panel.Visible)
	end)
	Theme.pad(panel, 8)
	Theme.list(panel, Enum.FillDirection.Vertical, 4)
	title = Theme.label(panel, "", { Size = UDim2.new(1, 0, 0, 22), FontFace = Theme.font.bold })
	Theme.label(panel, "Strike while it glows. Quench before it cracks.", {
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = Theme.size.small,
		TextColor3 = Theme.color.muted,
	})
	info = Theme.label(panel, "", { Size = UDim2.new(1, 0, 0, 18), TextSize = Theme.size.small })
	local _, heat = Theme.bar(panel, Theme.color.health, { Size = UDim2.new(1, 0, 0, 14) })
	heatFill = heat
	local _, beat = Theme.bar(panel, Theme.color.gold, { Size = UDim2.new(1, 0, 0, 14) })
	beatFill = beat
	status = Theme.label(panel, COST, { Size = UDim2.new(1, 0, 0, 18), TextSize = Theme.size.small })
	local buttons = Theme.box(panel, { Size = UDim2.new(1, 0, 0, 44) }) -- 44 px: a thumb needs it
	Theme.list(buttons, Enum.FillDirection.Horizontal)
	local strike = Theme.button(buttons, "Strike", { Size = UDim2.new(0.5, -3, 1, 0) })
	local quench = Theme.button(buttons, "Quench", { Size = UDim2.new(0.5, -3, 1, 0) })
	strike.Activated:Connect(function()
		Net.fireServer("Forge.Strike")
	end)
	quench.Activated:Connect(function()
		Net.fireServer("Forge.Quench")
	end)

	-- Someone else's attempt within 40 studs: a helper pumps the bellows (the server checks the 12 studs).
	watchPanel = Theme.panel(gui, {
		Size = UDim2.fromOffset(300, 92),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 94),
		Visible = false,
	})
	Theme.pad(watchPanel, 8)
	Theme.list(watchPanel, Enum.FillDirection.Vertical, 4)
	watchLabel = Theme.label(watchPanel, "", { Size = UDim2.new(1, 0, 0, 22), TextSize = Theme.size.small })
	pumpButton = Theme.button(watchPanel, "Pump bellows", { Size = UDim2.new(1, 0, 0, 44) })
	pumpButton.Activated:Connect(function()
		local watching = watchedNow()
		if watching then
			Net.fireServer("Forge.Bellows", watching.owner)
		end
	end)

	local me = Players.LocalPlayer.UserId
	Net.onClient("Forge.State", function(data: State?)
		if data == nil then
			return
		end
		if data.owner ~= me then
			if data.over then
				watched[data.owner] = nil
			else
				watched[data.owner] = data
			end
		elseif data.over then
			own = nil
		else
			if own == nil or own.startAt ~= data.startAt then
				strikes, crackChance = 0, 0
				chance = data.chance
				status.Text = COST
			end
			own = data
		end
		render()
	end)
	Net.onClient("Forge.Hit", function(hit: { quality: string, strikes: number, chance: number, crackChance: number })
		strikes, chance, crackChance = hit.strikes, hit.chance, hit.crackChance
		status.Text = hit.quality .. "!"
		render()
	end)
	Net.onClient("Forge.Result", function(result: { success: boolean, reach: number, reason: string, pity: boolean })
		status.Text = if result.success
			then `Success: +{result.reach}{if result.pity then " (bonus luck)" else ""}`
			else if result.reason == "Crack"
				then "The metal cracked. Materials lost."
				else "Failed. Materials lost."
		render()
		task.delay(4, function()
			if own == nil then
				status.Text = COST
				render()
			end
		end)
	end)
	Net.onClient("Forge.Announce", function(data: { name: string, itemId: string, reach: number })
		local item = Items.byId[data.itemId]
		print(`[Forge] {data.name} forged {if item then item.name else data.itemId} +{data.reach}`)
	end)

	RunService.RenderStepped:Connect(function()
		local current = own
		if current == nil then
			if watchPanel.Visible then
				render() -- hides the bellows panel once the watched attempt is past its timeout
			end
			return
		end
		local elapsed = workspace:GetServerTimeNow() - current.startAt
		heatFill.Size = UDim2.fromScale(math.clamp(1 - elapsed / current.hotSeconds, 0, 1), 1)
		beatFill.Size = UDim2.fromScale((elapsed % Forge.BEAT) / Forge.BEAT, 1)
	end)
end

return ForgePanel
