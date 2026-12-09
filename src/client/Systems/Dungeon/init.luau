--!strict
-- The dungeon on this player's screen: an "Enter Dungeon" prompt on every DungeonEntrance part, and a small run
-- panel (floor, bag, Continue / Leave once the floor is cleared). The server (Systems/Dungeon) decides everything;
-- this only asks and shows.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Items = require(ReplicatedStorage.Shared.Items.Items)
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
		local item = Items.byId[id]
		table.insert(parts, `{if item then item.name else id} x{items[id]}`)
	end
	return table.concat(parts, ", ")
end

function Dungeon.start()
	-- floor cleared: a modal in the middle with a dark scrim (the scrim covers the whole screen, Dock included)
	local scrimGui = Theme.screen("DungeonScrim", 4)
	scrimGui.ScreenInsets = Enum.ScreenInsets.None
	local scrim = Instance.new("TextButton") -- no handler: it only keeps taps off what is behind it
	scrim.Name = "Scrim"
	scrim.Text = ""
	scrim.AutoButtonColor = false
	scrim.BackgroundColor3 = Color3.new(0, 0, 0)
	scrim.BackgroundTransparency = 0.3
	scrim.BorderSizePixel = 0
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.Visible = false
	scrim.Parent = scrimGui
	local gui = Theme.screen("Dungeon", 5)
	local panel = Theme.panel(gui, {
		Size = UDim2.fromOffset(210, 150),
		Visible = false,
	})
	local cleared = false
	-- cleared: centred. Running: top right under the Bag button, or on a phone top centre below the objective banner
	-- (the right edge is the jump / Attack / Dodge cluster)
	local function place()
		panel.Size = UDim2.fromOffset(if cleared then 210 else 170, if cleared then 150 else 100)
		if cleared then
			panel.AnchorPoint = Vector2.new(0.5, 0.5)
			panel.Position = UDim2.fromScale(0.5, 0.5)
		elseif UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			-- between the XP panel (left) and the Dock (right), under the objective banner
			panel.AnchorPoint = Vector2.new(0, 0)
			panel.Position = UDim2.fromOffset(210, 80)
		else
			panel.AnchorPoint = Vector2.new(1, 0)
			panel.Position = UDim2.new(1, -8, 0, 96 + Theme.size.row + 8)
		end
	end
	place()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(place)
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
		Size = UDim2.new(1, 0, 0, 44), -- thumb size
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

	-- one line that says why the run is over, centred under the banners; gone after a few seconds
	local overGui = Theme.screen("DungeonOver", 5)
	local over = Theme.panel(overGui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(300, 44),
		Visible = false,
	})
	Theme.pad(over, 8)
	local overText = Theme.label(over, "", { Size = UDim2.fromScale(1, 1), TextSize = Theme.size.body })
	Theme.fitText(overText, Theme.size.body)
	local overId = 0
	local function showOver(text: string)
		overId += 1
		local id = overId
		overText.Text = text
		over.Visible = true
		task.delay(5, function()
			if id == overId then
				over.Visible = false
			end
		end)
	end

	local function show(state: any)
		local wasRun, wasCleared = inRun, cleared
		inRun = type(state) == "table"
		if wasRun and not inRun then
			showOver(if wasCleared then "Run over: bag banked." else "You were defeated. The run's bag is lost.")
		end
		for _, prompt in prompts do
			prompt.Enabled = not inRun
		end
		panel.Visible = inRun
		cleared = inRun and state.cleared == true
		scrim.Visible = cleared
		place()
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
	end

	Net.onClient("Dungeon.State", show)
	-- Safety net: a new character means the player is back in the overworld, so the run HUD goes even if the server's
	-- "run over" message never arrived.
	Players.LocalPlayer.CharacterAdded:Connect(function()
		if inRun then
			show(nil)
		end
	end)

	for _, part in CollectionService:GetTagged(ENTRANCE_TAG) do
		promptOn(part)
	end
	CollectionService:GetInstanceAddedSignal(ENTRANCE_TAG):Connect(promptOn)
end

return Dungeon
