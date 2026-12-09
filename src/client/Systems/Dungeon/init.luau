--!strict
-- The dungeon on this player's screen: an "Enter Dungeon" prompt on every DungeonEntrance part, and a small run
-- panel (floor, bag, Continue / Leave once the floor is cleared). The server (Systems/Dungeon) decides everything;
-- this only asks and shows.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Theme)

local Dungeon = {}

local ENTRANCE_TAG = "DungeonEntrance"

local prompts: { ProximityPrompt } = {}
local inRun = false

local function promptOn(part: Instance)
	if not part:IsA("BasePart") or part:FindFirstChild("DungeonPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DungeonPrompt"
	prompt.ActionText = "Enter Dungeon"
	prompt.ObjectText = "Endless floors"
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 10 -- inside the server's 12-stud check
	prompt.RequiresLineOfSight = false
	prompt.Enabled = not inRun
	prompt.Triggered:Connect(function()
		Net.fireServer("Dungeon.Enter")
	end)
	prompt.Parent = part
	table.insert(prompts, prompt)
end

local function itemText(items: { [string]: number }): string
	local names = {}
	for id in items do
		table.insert(names, id)
	end
	table.sort(names)
	local parts = {}
	for _, id in names do
		table.insert(parts, `{id} x{items[id]}`)
	end
	return table.concat(parts, ", ")
end

function Dungeon.start()
	local gui = Theme.screen("Dungeon", 4)
	local panel = Theme.panel(gui, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 96 + Theme.size.row + 8), -- under the Bag button (Inventory: top right, y 96)
		Size = UDim2.fromOffset(210, 150),
		Visible = false,
	})
	Theme.pad(panel, 8)
	local floor = Theme.label(panel, "", {
		Size = UDim2.new(1, 0, 0, 24),
		FontFace = Theme.font.bold,
		TextSize = Theme.size.heading,
		TextColor3 = Theme.color.gold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local bag = Theme.label(panel, "", {
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 52),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local buttons = Theme.box(panel, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, Theme.size.row),
		Visible = false,
	})
	local continue = Theme.button(buttons, "Continue", {
		Size = UDim2.new(0.5, -3, 1, 0),
		BackgroundColor3 = Theme.color.gold,
		TextColor3 = Theme.color.ink,
	})
	local leave = Theme.button(buttons, "Leave", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, -3, 1, 0),
	})
	Theme.stroke(leave)
	continue.Activated:Connect(function()
		Net.fireServer("Dungeon.Continue")
	end)
	leave.Activated:Connect(function()
		Net.fireServer("Dungeon.Leave")
	end)

	Net.onClient("Dungeon.State", function(state: any)
		inRun = type(state) == "table"
		for _, prompt in prompts do
			prompt.Enabled = not inRun
		end
		panel.Visible = inRun
		if not inRun then
			return
		end
		floor.Text = `Floor {state.floor}`
		local items = itemText(state.bag.items)
		bag.Text = `Bag: {state.bag.gold} gold` .. (if items ~= "" then `\n{items}` else "")
		buttons.Visible = state.cleared == true
		if state.cleared ~= true then
			bag.Text ..= "\nDefeat every enemy."
		end
	end)

	for _, part in CollectionService:GetTagged(ENTRANCE_TAG) do
		promptOn(part)
	end
	CollectionService:GetInstanceAddedSignal(ENTRANCE_TAG):Connect(promptOn)
end

return Dungeon
