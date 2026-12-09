--!strict
-- The forge screen: heat bar, beat bar, Strike and Quench buttons, the exact chance and pity. It only shows what the
-- server sends (Forge.State / Hit / Result) and sends intent (Strike, Quench); every roll and timing is the server's.
-- Also keeps the player's choice of essence and charm for the next Begin. See docs/MVP-SPEC.md, "Forge".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Forge = require(ReplicatedStorage.Shared.Items.Forge)
local Items = require(ReplicatedStorage.Shared.Items.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Parent.Theme)

type State = {
	itemId: string,
	reach: number,
	chance: number,
	pityFails: number,
	pityNeeded: number,
	startAt: number,
	heatEndsAt: number,
	charm: boolean,
	essence: string?,
}

local ForgePanel = {}

ForgePanel.charm = false
ForgePanel.essence = nil :: string?

local panel: Frame
local title: TextLabel
local info: TextLabel
local status: TextLabel
local heatFill: Frame
local beatFill: Frame
local state: State? = nil
local strikes = 0
local bonus = 0
local crackChance = 0

local function render()
	local current = state
	panel.Visible = current ~= nil or status.Text ~= ""
	if current == nil then
		return
	end
	local item = Items.byId[current.itemId]
	title.Text = `Forging {if item then item.name else current.itemId} +{current.reach}`
	info.Text = `Chance {math.floor(current.chance * 100 + bonus * 100 + 0.5)}%   Pity {current.pityFails}/{current.pityNeeded}`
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
		Size = UDim2.fromOffset(340, 190),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -90),
		Visible = false,
	})
	Theme.pad(panel, 8)
	Theme.list(panel, Enum.FillDirection.Vertical, 4)
	title = Theme.label(panel, "", { Size = UDim2.new(1, 0, 0, 22), FontFace = Theme.font.bold })
	info = Theme.label(panel, "", { Size = UDim2.new(1, 0, 0, 18), TextSize = Theme.size.small })
	local _, heat = Theme.bar(panel, Theme.color.health, { Size = UDim2.new(1, 0, 0, 14) })
	heatFill = heat
	local _, beat = Theme.bar(panel, Theme.color.gold, { Size = UDim2.new(1, 0, 0, 14) })
	beatFill = beat
	status = Theme.label(panel, "", { Size = UDim2.new(1, 0, 0, 18), TextSize = Theme.size.small })
	local buttons = Theme.box(panel, { Size = UDim2.new(1, 0, 0, Theme.size.row) })
	Theme.list(buttons, Enum.FillDirection.Horizontal)
	local strike = Theme.button(buttons, "Strike", { Size = UDim2.new(0.5, -3, 1, 0) })
	local quench = Theme.button(buttons, "Quench", { Size = UDim2.new(0.5, -3, 1, 0) })
	strike.Activated:Connect(function()
		Net.fireServer("Forge.Strike")
	end)
	quench.Activated:Connect(function()
		Net.fireServer("Forge.Quench")
	end)

	Net.onClient("Forge.State", function(data: State?)
		if data and (state == nil or state.startAt ~= data.startAt) then
			strikes, bonus, crackChance = 0, 0, 0
			status.Text = ""
		end
		state = data
		render()
	end)
	Net.onClient("Forge.Hit", function(hit: { quality: string, strikes: number, bonus: number, crackChance: number })
		strikes, bonus, crackChance = hit.strikes, hit.bonus, hit.crackChance
		status.Text = hit.quality .. "!"
		render()
	end)
	Net.onClient("Forge.Result", function(result: { success: boolean, reach: number, reason: string, pity: boolean })
		status.Text = if result.success
			then `Success: +{result.reach}{if result.pity then " (pity)" else ""}`
			else if result.reason == "Crack"
				then "The metal cracked. Materials lost."
				else "Failed. Materials lost."
		render()
		task.delay(4, function()
			if state == nil then
				status.Text = ""
				render()
			end
		end)
	end)
	Net.onClient("Forge.Announce", function(data: { name: string, itemId: string, reach: number })
		local item = Items.byId[data.itemId]
		print(`[Forge] {data.name} forged {if item then item.name else data.itemId} +{data.reach}`)
	end)

	RunService.RenderStepped:Connect(function()
		local current = state
		if current == nil then
			return
		end
		local elapsed = workspace:GetServerTimeNow() - current.startAt
		heatFill.Size = UDim2.fromScale(math.clamp(1 - elapsed / Forge.HEAT_SECONDS, 0, 1), 1)
		beatFill.Size = UDim2.fromScale((elapsed % Forge.BEAT) / Forge.BEAT, 1)
	end)
end

return ForgePanel
