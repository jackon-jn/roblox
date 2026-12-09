--!strict
-- Test panel (button on the left edge or key T): equip any affinity, put any technique in the 10 ability slots,
-- and read the Combos guide (all 36 reactions: recipe, effect, who sets up the status).
-- It only sends requests (Affinity.Equip, Combat.SetSlot); the server decides and replicates the result.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Affinities = require(ReplicatedStorage.Shared.Affinity.Affinities)
local Attributes = require(ReplicatedStorage.Shared.Affinity.Attributes)
local ComboLookup = require(ReplicatedStorage.Shared.Abilities.ComboLookup)
local Domains = require(ReplicatedStorage.Shared.Abilities.Domains)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Net = require(ReplicatedStorage.Shared.Net)
local Reactions = require(ReplicatedStorage.Shared.Abilities.Reactions)
local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Resonance = require(ReplicatedStorage.Shared.Abilities.Resonance)
local Techniques = require(ReplicatedStorage.Shared.Abilities.Techniques)
local Theme = require(script.Parent.Parent.Theme)

local TestPanel = {}

type Affinity = Affinities.Affinity

local TIER_NAMES = { [0] = "Unbound", [1] = "Awakened", [2] = "Ascended", [3] = "Transcendent", [4] = "Convergent" }
local RANK_NAMES = { "I", "II", "III" }
local GROUPS = { "Elemental", "Mystic", "Arcane" }
local HYBRIDS, UNBOUND = "Convergent", "None" -- family values in Affinities
local TOUCH = UserInputService.TouchEnabled
local ROW = if TOUCH then 44 else Theme.size.row -- touch: every button is a full thumb target
local TOP = ROW + 10 -- where the area under a top row starts
local CLOSE = 44 -- close button: a full thumb target
local FAMILIES = 65 -- family grid: 2 rows of 30 and a gap of 5
local HINT = 16 -- height of one hint line on the Abilities tab (how-to, then the active bonuses)
local TAB = if TOUCH then 72 else 100 -- width of a tab button
local TAB_GAP = if TOUCH then 4 else 6
local TABS = 3 * (TAB + TAB_GAP) -- width of the three tabs
local KEY_NAMES = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" }
local CHIP = 22 -- height of a recipe chip on the Combos tab

local player = Players.LocalPlayer

local selectedFamily = Affinities.families[1]
local selectedAffinity = "Unbound"
local selectedSlot = 1
local selectedDomain = Domains.list[1].id
local loadoutOnly = false -- Combos tab: show only what the equipped techniques can do

-- "maxHealth" -> "max health", "ShieldOnHit" -> "shield on hit"
local function words(key: string): string
	return string.lower((string.gsub(key, "(%l)(%u)", "%1 %2")))
end

local function equipped(): string
	local value = player:GetAttribute("Affinity")
	return if type(value) == "string" then value else "Unbound"
end

local function loadout(): { string }
	local value = player:GetAttribute("Loadout")
	return string.split(if type(value) == "string" then value else "", "|")
end

local function sorted(map: { [string]: any }): { string }
	local keys = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

-- The node and its ancestors, nearest first (the same lineage the server sums). A hybrid stands alone.
local function lineage(entry: Affinity): { Affinity }
	local chain = { entry }
	local parent = if entry.tier == 4 then nil else Affinities.byId[entry.parents[1] or ""]
	while parent do
		table.insert(chain, parent)
		parent = Affinities.byId[parent.parents[1] or ""]
	end
	return chain
end

local function effectText(effect: Affinities.Effect): string
	local params = {}
	for _, key in sorted(effect) do
		if key ~= "p" then
			table.insert(params, `{key} {effect[key]}`)
		end
	end
	return `{words(effect.p)}: {table.concat(params, ", ")}`
end

-- Marks a button as the chosen one: thick gold border.
local function mark(stroke: UIStroke, on: boolean)
	stroke.Color = if on then Theme.color.gold else Theme.color.stroke
	stroke.Thickness = if on then 2 else 1
end

function TestPanel.start()
	local gui = Theme.screen("TestPanel", 10)
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets

	-- Left edge, below the chat window: the top-right corner is under the Roblox player list.
	-- Studio only (cosmetic gate; the server gate and a dev allowlist come in a follow-up issue). Outside Studio there is no
	-- button and no T key, so a player never sees the panel.
	if not RunService:IsStudio() then
		return
	end
	local toggle = Theme.button(gui, "Test", {
		Name = "Toggle",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.45, 0),
		Size = UDim2.fromOffset(64, ROW),
	})
	Theme.stroke(toggle, Theme.color.gold)

	local panel = Theme.panel(gui, {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.96, 0.94),
		Active = true, -- clicks on the panel never reach the world (no accidental attacks)
		Visible = false,
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(900, 580)
	limit.Parent = panel
	Theme.pad(panel, 8)

	local function setOpen(open: boolean)
		local body = player:GetAttribute("Body")
		if open and body ~= "Boy" and body ~= "Girl" then
			return -- not spawned yet
		end
		panel.Visible = open
		toggle.Visible = not open
	end
	toggle.Activated:Connect(function()
		setOpen(not panel.Visible)
	end)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.KeyCode == Enum.KeyCode.T and not gameProcessed then
			setOpen(not panel.Visible)
		end
	end)

	-- Header: tabs, change look and close ----------------------------------------------------------------------------------
	local pages: { [string]: Frame } = {}
	local tabStrokes: { [string]: UIStroke } = {}
	local onlyOn: { [GuiObject]: string } = {} -- touch: header controls shown on one tab only
	local function showTab(name: string)
		for tab, page in pages do
			page.Visible = tab == name
			mark(tabStrokes[tab], tab == name)
		end
		for control, tab in onlyOn do
			control.Visible = tab == name
		end
	end
	for index, name in { "Affinity", "Abilities", "Combos" } do
		local tab = Theme.button(panel, name, {
			Name = name .. "Tab",
			Position = UDim2.fromOffset((index - 1) * (TAB + TAB_GAP), 0),
			Size = UDim2.fromOffset(TAB, ROW),
			FontFace = Theme.font.title,
		})
		Theme.fitText(tab, Theme.size.heading)
		Theme.pad(tab, 3)
		tabStrokes[name] = Theme.stroke(tab)
		pages[name] = Theme.box(panel, {
			Name = name,
			Position = UDim2.fromOffset(0, TOP),
			Size = UDim2.new(1, 0, 1, -TOP),
		})
		tab.Activated:Connect(function()
			showTab(name)
		end)
	end
	-- Character creator (test build): the server reopens it with the current look.
	local changeLook = Theme.button(panel, "Change look", {
		Name = "ChangeLook",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -(CLOSE + 6), 0, 0),
		Size = UDim2.fromOffset(118, ROW),
	})
	Theme.stroke(changeLook)
	if TOUCH then
		onlyOn[changeLook] = "Affinity" -- the header row is the Abilities tab's slot row on a phone
	end
	changeLook.Activated:Connect(function()
		setOpen(false)
		Net.fireServer("Avatar.RequestCreator")
	end)
	-- PvP for testing: every player with it on can fight every other player with it on (Duel system)
	local pvp = Theme.button(panel, "PvP: off", {
		Name = "PvPToggle",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -(CLOSE + 6 + 118 + 6), 0, 0),
		Size = UDim2.fromOffset(96, ROW),
	})
	Theme.stroke(pvp)
	if TOUCH then
		onlyOn[pvp] = "Affinity"
	end
	local function showPvP()
		local on = Players.LocalPlayer:GetAttribute("PvP") == true
		pvp.Text = if on then "PvP: ON" else "PvP: off"
		pvp.TextColor3 = if on then Theme.color.health else Theme.color.text
	end
	Players.LocalPlayer:GetAttributeChangedSignal("PvP"):Connect(showPvP)
	showPvP()
	pvp.Activated:Connect(function()
		Net.fireServer("Duel.TestPvP", Players.LocalPlayer:GetAttribute("PvP") ~= true)
	end)

	local close = Theme.button(panel, "X", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(CLOSE, CLOSE),
	})
	Theme.stroke(close)
	close.Activated:Connect(function()
		setOpen(false)
	end)

	-- Affinity tab --------------------------------------------------------------------------------------------
	local affinityPage = pages.Affinity
	-- all ten families visible at once: 5 x 2
	local familyRow = Theme.box(affinityPage, { Name = "Families", Size = UDim2.new(1, 0, 0, FAMILIES) })
	local familyGrid = Instance.new("UIGridLayout")
	familyGrid.CellSize = UDim2.new(0.2, -5, 0, 30)
	familyGrid.CellPadding = UDim2.fromOffset(5, 5)
	familyGrid.SortOrder = Enum.SortOrder.LayoutOrder
	familyGrid.Parent = familyRow
	local tree = Theme.panel(affinityPage, {
		Name = "Tree",
		Position = UDim2.fromOffset(0, FAMILIES + 6),
		Size = UDim2.new(0.6, -4, 1, -(FAMILIES + 6)),
		BackgroundColor3 = Theme.color.ink,
	})
	local details = Theme.scroll(affinityPage, {
		Name = "Details",
		Position = UDim2.new(0.6, 4, 0, FAMILIES + 6),
		Size = UDim2.new(0.4, -4, 1, -(FAMILIES + 6) - (ROW + 6)),
	})
	Theme.list(details, Enum.FillDirection.Vertical)
	Theme.pad(details, 4)
	local equip = Theme.button(affinityPage, "Equip", {
		Name = "Equip",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.6, 4, 1, 0),
		Size = UDim2.new(0.4, -4, 0, ROW),
	})
	local equipStroke = Theme.stroke(equip, Theme.color.gold)
	equip.Activated:Connect(function()
		Net.fireServer("Affinity.Equip", selectedAffinity)
	end)

	local function renderDetails()
		Theme.clear(details)
		local entry = Affinities.byId[selectedAffinity]
		if not entry then
			return
		end
		local function line(text: string, props: { [string]: any }?)
			Theme.paragraph(details, text, props)
		end
		line(entry.name, { FontFace = Theme.font.title, TextSize = 22, TextColor3 = Theme.color.gold })
		local family = if entry.family == UNBOUND then "" else `{entry.family}  -  `
		line(`{family}{TIER_NAMES[entry.tier]}  -  level {entry.level}`, { TextColor3 = Theme.color.muted })
		if #entry.parents > 0 then
			local names = {}
			for _, id in entry.parents do
				table.insert(names, if Affinities.byId[id] then Affinities.byId[id].name else id)
			end
			line("From: " .. table.concat(names, " + "), { TextColor3 = Theme.color.muted })
		end
		line(entry.text)
		if entry.objective ~= "" then
			line("Objective: " .. entry.objective)
		end
		local function heading(text: string)
			line(text, { FontFace = Theme.font.bold, TextColor3 = Theme.color.gold })
		end
		local function attributeLines(attributes: { [string]: number })
			for _, key in sorted(attributes) do
				line(`+{math.round(attributes[key] * 1000) / 10}% {words(key)}`)
			end
		end
		local chain = lineage(entry)
		if next(entry.attributes) then
			heading("Attributes")
			attributeLines(entry.attributes)
		end
		if #chain > 1 then
			-- summed and capped the way the server does it
			local totals: { [string]: number } = {}
			for _, node in chain do
				for key, value in node.attributes do
					local cap = (Attributes :: any)[key]
					if cap then
						totals[key] = math.min((totals[key] or 0) + value, cap)
					end
				end
			end
			if next(totals) then
				heading("Total with lineage")
				attributeLines(totals)
			end
		end
		if #entry.effects > 0 then
			heading("Effects")
			for _, effect in entry.effects do
				line(effectText(effect))
			end
		end
		local inherited = false
		for index = 2, #chain do
			for _, effect in chain[index].effects do
				if not inherited then
					inherited = true
					heading("Inherited effects")
				end
				line(`{effectText(effect)}  ({chain[index].name})`)
			end
		end
		local isEquipped = equipped() == entry.id
		equip.Text = if isEquipped then "Equipped" else "Equip"
		equip.TextColor3 = if isEquipped then Theme.color.muted else Theme.color.text
		equipStroke.Color = if isEquipped then Theme.color.stroke else Theme.color.gold
	end

	local renderTree: () -> ()

	local function nodeCard(parent: Instance, entry: Affinity, props: { [string]: any }): TextButton
		local card = Theme.button(parent, "", props)
		local isEquipped = equipped() == entry.id
		mark(Theme.stroke(card), isEquipped)
		if entry.id == selectedAffinity then
			card.BackgroundColor3 = Theme.color.stroke
		end
		local name = Theme.label(card, entry.name, {
			Position = UDim2.fromOffset(4, 3),
			Size = UDim2.new(1, -8, 0.6, -3),
			FontFace = Theme.font.bold,
		})
		Theme.fitText(name, Theme.size.body)
		local tier = Theme.label(card, if isEquipped then "Equipped" else TIER_NAMES[entry.tier], {
			Position = UDim2.new(0, 4, 0.6, 0),
			Size = UDim2.new(1, -8, 0.4, -3),
			TextColor3 = if isEquipped then Theme.color.gold else Theme.color.muted,
		})
		Theme.fitText(tier, Theme.size.small)
		card.Activated:Connect(function()
			selectedAffinity = entry.id
			renderTree()
			renderDetails()
		end)
		return card
	end

	function renderTree()
		Theme.clear(tree)
		if selectedFamily == HYBRIDS or selectedFamily == UNBOUND then
			-- no tree shape: a plain scrolling grid
			local grid = Theme.scroll(tree, { Size = UDim2.fromScale(1, 1) })
			Theme.pad(grid, 6)
			local layout = Instance.new("UIGridLayout")
			layout.CellSize = UDim2.new(1 / 3, -6, 0, 64)
			layout.CellPadding = UDim2.fromOffset(6, 6)
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Parent = grid
			for index, entry in Affinities.list do
				if entry.family == selectedFamily then
					nodeCard(grid, entry, { LayoutOrder = index })
				end
			end
			return
		end
		-- rows by tier; tier 3 nodes are ordered so each sits under its tier 2 parent
		local rows: { { Affinity } } = { {}, {}, {} }
		for _, entry in Affinities.list do
			if entry.family == selectedFamily and entry.tier <= 2 and rows[entry.tier] then
				table.insert(rows[entry.tier], entry)
			end
		end
		for _, parent in rows[2] do
			for _, id in Affinities.children[parent.id] do
				local child = Affinities.byId[id]
				if child.family == selectedFamily and child.tier == 3 then
					table.insert(rows[3], child)
				end
			end
		end
		for tier, row in rows do
			for index, entry in row do
				nodeCard(tree, entry, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale((index - 0.5) / #row, (tier - 0.5) / 3),
					Size = UDim2.new(0.25, -8, 1 / 3, -10),
				})
			end
		end
	end

	local familyStrokes: { [string]: UIStroke } = {}
	local function familyButton(text: string, family: string, order: number)
		local button = Theme.button(familyRow, text, { LayoutOrder = order })
		Theme.fitText(button, Theme.size.body)
		Theme.pad(button, 3)
		familyStrokes[family] = Theme.stroke(button)
		button.Activated:Connect(function()
			selectedFamily = family
			for name, stroke in familyStrokes do
				mark(stroke, name == family)
			end
			-- select the family's root (tier 1, or the first of a flat family) so the details pane is never stale
			for _, entry in Affinities.list do
				if entry.family == family and (entry.tier == 1 or family == HYBRIDS or family == UNBOUND) then
					selectedAffinity = entry.id
					break
				end
			end
			renderTree()
			renderDetails()
		end)
	end
	familyButton("Unbound", UNBOUND, 0)
	for index, family in Affinities.families do
		familyButton(family, family, index)
	end
	familyButton("Hybrids", HYBRIDS, 100)
	mark(familyStrokes[selectedFamily], true)

	-- Abilities tab -------------------------------------------------------------------------------------------
	local abilitiesPage = pages.Abilities
	local slotViews: { { button: TextButton, stroke: UIStroke, stripe: Frame } } = {}
	local moveCount: TextLabel
	-- PC: the slot row tops the page. Touch: it shares the header row with the tabs, so more cards fit.
	local slotRow = Theme.box(if TOUCH then panel else abilitiesPage, {
		Name = "Slots",
		Position = if TOUCH then UDim2.fromOffset(TABS, 0) else UDim2.fromOffset(0, 0),
		Size = if TOUCH then UDim2.new(1, -TABS - (CLOSE + 6), 0, ROW) else UDim2.new(1, 0, 0, ROW),
	})
	if TOUCH then
		onlyOn[slotRow] = "Abilities"
	end
	local hintTop = if TOUCH then 0 else ROW + 5
	local domainList = Theme.scroll(abilitiesPage, { Name = "Domains" })
	Theme.list(domainList, Enum.FillDirection.Vertical)
	Theme.pad(domainList, 3)
	local techniqueList = Theme.scroll(abilitiesPage, { Name = "Techniques" })
	-- The lists start under the hint lines (one, or two while bonuses are active).
	local function placeLists(lines: number)
		local top = hintTop + lines * HINT + 4
		domainList.Position = UDim2.fromOffset(0, top)
		domainList.Size = UDim2.new(0.42, -4, 1, -top)
		techniqueList.Position = UDim2.new(0.42, 4, 0, top)
		techniqueList.Size = UDim2.new(0.58, -4, 1, -top)
	end
	Theme.list(techniqueList, Enum.FillDirection.Vertical)
	Theme.pad(techniqueList, 3)

	local function renderSlots()
		local ids = loadout()
		local moves = 0
		for slot, view in slotViews do
			local technique = Techniques.byId[ids[slot] or ""]
			local domain = technique and Domains.byId[technique.domain]
			moves += if technique and technique.move then 1 else 0
			-- the key that casts it on PC; on touch the HUD buttons carry the names
			view.button.Text = (if TOUCH then "" else KEY_NAMES[slot] .. "  ")
				.. (if technique then technique.name else "Empty")
			view.button.TextColor3 = if technique then Theme.color.text else Theme.color.muted
			view.stripe.BackgroundColor3 = if domain then domain.color else Theme.color.stroke
			mark(view.stroke, slot == selectedSlot)
		end
		moveCount.Text = `Move {moves}/{Mechanics.MAX_MOVE}`
		moveCount.TextColor3 = if moves >= Mechanics.MAX_MOVE then Theme.color.gold else Theme.color.muted
	end

	local function renderTechniques()
		Theme.clear(techniqueList)
		local ids = loadout()
		local domain = Domains.byId[selectedDomain]
		local bonus = Resonance.domains[selectedDomain]
		Theme.paragraph(
			techniqueList,
			`Class bonus  -  2 {selectedDomain}: {bonus.attuned.text}.  3+: also {string.lower(
				string.sub(bonus.devoted.text, 1, 1)
			)}{string.sub(bonus.devoted.text, 2)}.`,
			{ TextSize = Theme.size.small, TextColor3 = Theme.color.gold, LayoutOrder = 0 }
		)
		for index, technique in Techniques.list do
			if technique.domain ~= selectedDomain then
				continue
			end
			local slot = table.find(ids, technique.id)
			local card = Theme.button(techniqueList, "", {
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = index,
			})
			mark(Theme.stroke(card), slot ~= nil)
			Theme.pad(card, 6)
			Theme.list(card, Enum.FillDirection.Vertical, 3)
			Theme.paragraph(
				card,
				technique.name .. (if slot then `  ({if TOUCH then `slot {slot}` else KEY_NAMES[slot]})` else ""),
				{
					FontFace = Theme.font.bold,
					TextColor3 = if Theme.onColor(domain.color) == Theme.color.ink
						then domain.color
						else Theme.color.text,
				}
			)
			local mechanic = Mechanics.byId[technique.mechanic]
			local input = if mechanic.input == "Hold"
				then (if TOUCH then "  -  hold the button" else "  -  hold the key")
				elseif mechanic.input == "Recast" then (if TOUCH then "  -  tap again" else "  -  press again")
				else ""
			Theme.paragraph(
				card,
				`Rank {RANK_NAMES[technique.rank] or technique.rank}  -  {words(technique.mechanic)}`
					.. (if technique.move then "  -  Move" else "")
					.. input,
				{
					TextSize = Theme.size.small,
					TextColor3 = Theme.color.gold,
				}
			)
			Theme.paragraph(card, technique.text, { TextSize = Theme.size.small })
			Theme.paragraph(card, "Counter: " .. mechanic.counter, {
				TextSize = Theme.size.small,
				TextColor3 = Theme.color.muted,
			})
			if technique.synergy ~= "" then
				-- "(R01)" is the reaction's internal id
				Theme.paragraph(card, "Synergy: " .. string.gsub(technique.synergy, "%s*%(R%d+%)", ""), {
					TextSize = Theme.size.small,
					TextColor3 = Theme.color.muted,
				})
			end
			card.Activated:Connect(function()
				Net.fireServer("Combat.SetSlot", selectedSlot, technique.id)
				selectedSlot = selectedSlot % Frames.SLOTS + 1 -- the next tap fills the next slot
				renderSlots()
			end)
		end
	end

	local slotWidth = 0.78 / Frames.SLOTS -- the slots share the row's first 78% (then the move count, Clear)
	for slot = 1, Frames.SLOTS do
		local button = Theme.button(slotRow, "", {
			Name = `Slot{slot}`,
			Position = UDim2.fromScale((slot - 1) * slotWidth, 0),
			Size = UDim2.new(slotWidth, -TAB_GAP, 1, 0),
			ClipsDescendants = true,
		})
		Theme.fitText(button, Theme.size.body)
		Theme.pad(button, 3)
		local stripe = Theme.box(button, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 4),
			BackgroundTransparency = 0,
		})
		slotViews[slot] = { button = button, stroke = Theme.stroke(button), stripe = stripe }
		button.Activated:Connect(function()
			selectedSlot = slot
			renderSlots()
		end)
	end
	moveCount = Theme.label(slotRow, "", {
		Name = "Moves",
		Position = UDim2.fromScale(0.78, 0),
		Size = UDim2.new(0.1, -TAB_GAP, 1, 0),
		FontFace = Theme.font.bold,
	})
	Theme.fitText(moveCount, Theme.size.small)
	local hintLabel = Theme.label(
		abilitiesPage,
		"Pick a slot, then tap a technique. 2+ from one domain or 3+ from one group earn bonuses.",
		{
			Name = "Hint",
			Position = UDim2.fromOffset(0, hintTop),
			Size = UDim2.new(1, 0, 0, HINT),
			TextColor3 = Theme.color.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
		}
	)
	Theme.fitText(hintLabel, Theme.size.small)
	local bonusLabel = Theme.label(abilitiesPage, "", {
		Name = "Bonuses",
		Position = UDim2.fromOffset(0, hintTop + HINT),
		Size = UDim2.new(1, 0, 0, HINT),
		TextColor3 = Theme.color.gold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Theme.fitText(bonusLabel, Theme.size.small)
	-- The class bonuses the server granted (player attribute Resonance, names only), each with what it does.
	local function renderBonuses()
		local value = player:GetAttribute("Resonance")
		local granted: { string } = if type(value) == "string" and value ~= "" then string.split(value, "|") else {}
		local texts: { [string]: string } = {}
		for _, entry in Resonance.active(loadout()).bonuses do
			texts[`{entry.source} {entry.bonus.name}`] = entry.bonus.text
		end
		local lines: { string } = {}
		for _, name in granted do
			table.insert(lines, if texts[name] then `{name}: {texts[name]}` else name)
		end
		bonusLabel.Text = table.concat(lines, "  ·  ")
		bonusLabel.Visible = #lines > 0
		placeLists(if #lines > 0 then 2 else 1)
	end
	player:GetAttributeChangedSignal("Resonance"):Connect(renderBonuses)
	renderBonuses()
	local clear = Theme.button(slotRow, if TOUCH then "Clear" else "Clear slot", {
		Name = "Clear",
		Position = UDim2.fromScale(0.88, 0),
		Size = UDim2.fromScale(0.12, 1),
	})
	Theme.fitText(clear, Theme.size.body)
	Theme.stroke(clear)
	clear.Activated:Connect(function()
		Net.fireServer("Combat.SetSlot", selectedSlot, "")
	end)

	local domainStrokes: { [string]: UIStroke } = {}
	for groupIndex, group in GROUPS do
		Theme.paragraph(domainList, group, {
			FontFace = Theme.font.title,
			TextSize = Theme.size.heading,
			TextColor3 = Theme.color.gold,
			LayoutOrder = groupIndex * 2 - 1,
		})
		local grid = Theme.box(domainList, {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = groupIndex * 2,
		})
		local layout = Instance.new("UIGridLayout")
		layout.CellSize = UDim2.new(1 / 3, -4, 0, ROW)
		layout.CellPadding = UDim2.fromOffset(6, 6)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = grid
		for index, domain in Domains.list do
			if domain.group ~= group then
				continue
			end
			local button = Theme.button(grid, domain.id, {
				BackgroundColor3 = domain.color,
				TextColor3 = Theme.onColor(domain.color),
				LayoutOrder = index,
			})
			Theme.fitText(button, Theme.size.body)
			Theme.pad(button, 3)
			local stroke = Theme.stroke(button, Theme.color.ink, 1)
			domainStrokes[domain.id] = stroke
			button.Activated:Connect(function()
				selectedDomain = domain.id
				for id, other in domainStrokes do
					other.Color = if id == selectedDomain then Theme.color.text else Theme.color.ink
					other.Thickness = if id == selectedDomain then 3 else 1
				end
				renderTechniques()
			end)
		end
	end
	domainStrokes[selectedDomain].Color = Theme.color.text
	domainStrokes[selectedDomain].Thickness = 3

	-- Combos tab ----------------------------------------------------------------------------------------------
	local combosPage = pages.Combos
	local filter = Theme.button(combosPage, "", {
		Name = "Filter",
		Size = UDim2.fromOffset(150, ROW),
	})
	local filterStroke = Theme.stroke(filter)
	local combosHint = Theme.label(combosPage, "", {
		Name = "Hint",
		Position = UDim2.fromOffset(158, 0),
		Size = UDim2.new(1, -158, 0, ROW),
		TextSize = Theme.size.small,
		TextColor3 = Theme.color.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local comboList = Theme.scroll(combosPage, {
		Name = "List",
		Position = UDim2.fromOffset(0, TOP),
		Size = UDim2.new(1, 0, 1, -TOP),
	})
	Theme.list(comboList, Enum.FillDirection.Vertical)
	Theme.pad(comboList, 3)

	-- A row of small labels that wraps: chips, "+" and "or".
	local function chipRow(parent: Instance, order: number): Frame
		local row = Theme.box(parent, {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
		})
		local layout = Theme.list(row, Enum.FillDirection.Horizontal, 5)
		layout.Wraps = true
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		return row
	end
	local function word(row: Instance, text: string, order: number, props: { [string]: any }?): TextLabel
		local label = Theme.label(row, text, {
			Size = UDim2.fromOffset(0, CHIP),
			AutomaticSize = Enum.AutomaticSize.X,
			TextWrapped = false,
			TextSize = Theme.size.small,
			TextColor3 = Theme.color.muted,
			LayoutOrder = order,
		})
		for key, value in (props or {}) :: { [string]: any } do
			(label :: any)[key] = value
		end
		return label
	end
	-- A status or domain in its own colour; a gold border when an equipped technique supplies it.
	local function chip(row: Instance, term: ComboLookup.Term, order: number, have: boolean)
		local label = word(row, term.text, order, {
			BackgroundTransparency = 0,
			BackgroundColor3 = term.color,
			TextColor3 = Theme.onColor(term.color),
			FontFace = Theme.font.bold,
		})
		Theme.corner(label)
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 7), UDim.new(0, 7)
		padding.Parent = label
		Theme.stroke(label, if have then Theme.color.gold else Theme.color.ink, if have then 2 else 1)
	end

	-- "Wet from: Water" / "Oilcoat from: Poison (Tar Snare)" / "Frozen from: the Freeze combo"
	local function sourceText(status: string): string
		local names = {}
		for _, setter in ComboLookup.setters(status) do
			table.insert(names, if setter.technique then `{setter.domain} ({setter.technique})` else setter.domain)
		end
		for _, reaction in Reactions.list do
			if reaction.applyStatus == status or (status == "Frozen" and reaction.freeze) then
				table.insert(names, `the {reaction.name} combo`)
			end
		end
		return `{status} from: {if #names > 0 then table.concat(names, ", ") else "nothing yet"}`
	end

	local function renderCombos()
		Theme.clear(comboList)
		-- on: a gold fill, like a pressed switch
		mark(filterStroke, loadoutOnly)
		filter.Text = if loadoutOnly then "My loadout: ON" else "My loadout: OFF"
		filter.BackgroundColor3 = if loadoutOnly then Theme.color.gold else Theme.color.raised
		filter.TextColor3 = if loadoutOnly then Theme.color.ink else Theme.color.text
		local techniques = {}
		for _, id in loadout() do
			table.insert(techniques, Techniques.byId[id]) -- nil for an empty slot: nothing is added
		end
		local function have(term: ComboLookup.Term): boolean
			for _, technique in techniques do
				if ComboLookup.provides(technique, term) then
					return true
				end
			end
			return false
		end
		local doable = ComboLookup.loadoutCombos(loadout())
		local shown, total = 0, 0
		for index, reaction in Reactions.list do
			total += if doable[reaction.id] then 1 else 0
			if loadoutOnly and not doable[reaction.id] then
				continue
			end
			shown += 1
			local card = Theme.panel(comboList, {
				Name = reaction.id,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = Theme.color.raised,
				LayoutOrder = index,
			})
			mark(card:FindFirstChildOfClass("UIStroke") :: UIStroke, doable[reaction.id] == true)
			Theme.pad(card, 6)
			Theme.list(card, Enum.FillDirection.Vertical, 4)
			local color = ComboLookup.color(reaction)
			Theme.paragraph(
				card,
				reaction.name .. (if doable[reaction.id] then "   (your loadout can do this)" else ""),
				{
					Name = "Title",
					FontFace = Theme.font.title,
					TextSize = Theme.size.heading,
					TextColor3 = if Theme.onColor(color) == Theme.color.ink then color else Theme.color.text,
					LayoutOrder = 1,
				}
			)
			local row = chipRow(card, 2)
			row.Name = "Recipe"
			local sources, seen = {}, {}
			local order = 0
			for recipeIndex, terms in ComboLookup.recipes(reaction) do
				if recipeIndex > 1 then
					order += 1
					word(row, "or", order)
				end
				for termIndex, term in terms do
					if termIndex > 1 then
						order += 1
						word(row, "+", order, { FontFace = Theme.font.bold, TextColor3 = Theme.color.text })
					end
					order += 1
					chip(row, term, order, have(term))
					if term.status and not seen[term.status] then
						seen[term.status] = true
						table.insert(sources, sourceText(term.status))
					end
				end
			end
			Theme.paragraph(card, ComboLookup.summary(reaction), {
				Name = "Effect",
				TextSize = Theme.size.small,
				LayoutOrder = 3,
			})
			if #sources > 0 then
				Theme.paragraph(card, table.concat(sources, "\n"), {
					Name = "Sources",
					TextSize = Theme.size.small,
					TextColor3 = Theme.color.muted,
					LayoutOrder = 4,
				})
			end
		end
		if shown == 0 then
			Theme.paragraph(
				comboList,
				"No combos with this loadout yet. Equip one technique that applies a status and another whose domain triggers it (Abilities tab).",
				{ TextColor3 = Theme.color.muted }
			)
		end
		combosHint.Text =
			`Mark an enemy with the first, hit it with the second. Gold border = equipped. Your loadout can do {total} of {#Reactions.list}.`
	end
	filter.Activated:Connect(function()
		loadoutOnly = not loadoutOnly
		renderCombos()
	end)

	-- Replicated state -> UI -----------------------------------------------------------------------------------
	player:GetAttributeChangedSignal("Affinity"):Connect(function()
		renderTree()
		renderDetails()
	end)
	player:GetAttributeChangedSignal("Loadout"):Connect(function()
		renderSlots()
		renderTechniques()
		renderCombos()
	end)

	-- open on what is equipped now
	local current = Affinities.byId[equipped()]
	if current then
		selectedAffinity = current.id
		if familyStrokes[current.family] then
			mark(familyStrokes[selectedFamily], false)
			selectedFamily = current.family
			mark(familyStrokes[selectedFamily], true)
		end
	end
	showTab("Affinity")
	renderTree()
	renderDetails()
	renderSlots()
	renderTechniques()
	renderCombos()
end

return TestPanel
