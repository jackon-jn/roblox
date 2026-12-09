--!strict
-- Combat HUD: health, shield, energy and stamina bars, 10 ability buttons (keys 1-0) with cooldowns, and combat input.
-- Each slot shows how it is used (HOLD / AGAIN / move tag, a charge bar while held, a press-again window).
-- A slot glows gold and a chip names the combo when its technique would react with a status on the aimed-at enemy.
-- PC: one block at the bottom centre. Touch: slots in an arc around the jump button, bars in a strip at the top
-- left, a centre reticle, and the aim soft-locks to the enemy nearest the screen centre.
-- The client only sends intent (cast, basic attack, dodge); the server decides everything.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ComboLookup = require(ReplicatedStorage.Shared.Abilities.ComboLookup)
local Domains = require(ReplicatedStorage.Shared.Abilities.Domains)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Predict = require(ReplicatedStorage.Shared.Abilities.Predict)
local Fx = require(script.Parent.Fx)
local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Net = require(ReplicatedStorage.Shared.Net)
local Techniques = require(ReplicatedStorage.Shared.Abilities.Techniques)
local Theme = require(script.Parent.Parent.Theme)

local Hud = {}

local AIM_RANGE = 300
local NOTICE_SECONDS = 2.5
local TEACH_SECONDS = 5 -- the one-time "how to use this technique" notice stays longer
local MOVE_FORCE = 1e6
local TOUCH = UserInputService.TouchEnabled
local ROOT_WIDTH = 574 -- PC block: 10 slots of 52 with 6 between
local ROOT_HEIGHT = 94 -- PC block: slots 52, health 20, energy and stamina 8, gaps
local SLOT_SIZE = if TOUCH then 50 else 52
local SLOT_GAP = 6
local PRIMED_INTERVAL = 0.1 -- seconds between checks of the aimed-at enemy
local TOUCH_GAP = 8 -- between the touch buttons and the jump button
local ATTACK_SIZE = 70
local DODGE_SIZE = Vector2.new(70, 56)
local TOUCH_BARS = 200 -- width of the bar strip on touch
local TOUCH_MESSAGES = 280 -- widest hint or notice on touch (they sit left of the ability arc)
local SOFT_LOCK = math.cos(math.rad(12)) -- touch aim snaps to an enemy within 12 degrees of the screen centre
local CHARGE_FLASH = 0.3 -- seconds a full charge bar flashes
local PILL_TRANSPARENCY = 0.35
local FADE = 0.15
local WAKE_SECONDS = 4 -- the bars stay fully shown this long after damage or a cast
local BAR_WIDTH = 280 -- PC: the three bars under the ability row
local HEALTH_IDLE = 0.55 -- GroupTransparency of the health bar out of combat
local MOVE_GLYPH = "»"
-- the "T: test panel" part is only for Studio, where that panel exists
local CONTROLS_HINT = "Click: attack   1-0: abilities   Shift: dodge"
	.. if RunService:IsStudio() then "   T: test panel" else ""
local TOUCH_HINT = "Tap an ability. Hold the ones marked HOLD."
local TOUCH_HINT_CASTS = 5 -- the touch hint goes away after this many casts
local KEY_NAMES = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" }
local SHIFT_LOCK_KEYS = "LeftControl,RightControl" -- Shift is dodge, so Roblox Shift Lock moves to Ctrl
local SLOT_KEYS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
	[Enum.KeyCode.Zero] = 10,
}

type SlotView = {
	button: TextButton,
	key: TextLabel?, -- the key chip (PC layout only), shown while the player uses a keyboard
	name: TextLabel,
	stroke: UIStroke,
	stripe: Frame,
	sweep: Frame,
	seconds: TextLabel,
	tag: TextLabel, -- top right: HOLD, AGAIN or the movement glyph
	meter: Frame, -- bar across the slot bottom: fills while a Hold charges, drains while a press-again window is open
	meterFill: Frame,
	color: Color3, -- the border colour when not primed
	label: string, -- what the primed chip calls this slot: the key on PC, the technique on touch
	technique: string, -- id, "" when empty
	mechanic: Mechanics.Mechanic?,
	domain: string?, -- of a technique whose hits can trigger combos
	primed: boolean, -- its technique would trigger a combo on the aimed-at enemy
	down: boolean, -- its key or button is held
	charging: number?, -- os.clock() when the server accepted a Hold cast with the key still down (or latched)
	downAt: number, -- os.clock() of the last press
	latchedUntil: number, -- a Hold tapped (not held) keeps charging until a click, a second press, or this time
	thrown: boolean, -- the charge was already let go by a click while the key was still down
	recastFinish: number, -- os.clock() when the open press-again window closes
	recastTotal: number,
	recastCount: number, -- windows opened in a row (Combo: the next press is hit count + 1)
	finish: number, -- os.clock() when the cooldown ends
	total: number,
}

local player = Players.LocalPlayer
local slots: { SlotView } = {}
local hint: TextLabel? = nil
local chip: TextLabel? = nil -- "E → Steam Veil": takes the hint's place while a combo is primed
local reticle: UIStroke? = nil -- touch only
local hintWanted = false
local noticeUp = false -- a notice is showing: the hint steps aside so the two never overlap
local casts = 0 -- touch: counts toward TOUCH_HINT_CASTS
local taught: { [string]: boolean } = {} -- input kinds (Hold, Recast) already explained this session
local shown: { [TextLabel]: boolean } = {}
local showNotice: (text: string, seconds: number?) -> () = function() end

local awakeUntil = 0 -- os.clock() until which the bars are fully shown
local fadeGoals: { [CanvasGroup]: number } = {}

local function wake()
	awakeUntil = os.clock() + WAKE_SECONDS
end

-- Fades a bar group to a GroupTransparency: quick in (0.1 s), slower out (0.25 s). Does nothing if already there.
local function fadeTo(group: CanvasGroup, goal: number)
	local current = fadeGoals[group] or 0
	if current == goal then
		return
	end
	fadeGoals[group] = goal
	Theme.tween(group, if goal < current then 0.1 else 0.25, { GroupTransparency = goal })
end

-- A progress bar inside a CanvasGroup, so one tween fades the bar, its border and its text together. The group is
-- 3 px bigger on every side so the border is not clipped. Returns the group, the bar and its fill.
local function fadingBar(
	parent: Instance,
	color: Color3,
	name: string,
	position: UDim2,
	size: UDim2
): (CanvasGroup, Frame, Frame)
	local group = Instance.new("CanvasGroup")
	group.Name = name
	group.BackgroundTransparency = 1
	group.BorderSizePixel = 0
	group.Position = UDim2.new(position.X.Scale, position.X.Offset - 3, position.Y.Scale, position.Y.Offset - 3)
	group.Size = UDim2.new(size.X.Scale, size.X.Offset + 6, size.Y.Scale, size.Y.Offset + 6)
	group.Parent = parent
	local bar, fill = Theme.bar(group, color, { Position = UDim2.fromOffset(3, 3), Size = UDim2.new(1, -6, 1, -6) })
	return group, bar, fill
end

local function numberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- Text on an ink pill, so it reads on light ground. Starts hidden; `show` fades it in and out.
local function pill(parent: Instance, props: { [string]: any }): TextLabel
	local label = Theme.label(parent, "", {
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = Theme.color.ink,
		BackgroundTransparency = 1,
		TextTransparency = 1,
		TextWrapped = TOUCH, -- touch pills wrap at TOUCH_MESSAGES; PC lines are short
		Visible = false,
	})
	Theme.corner(label)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 3), UDim.new(0, 3)
	padding.Parent = label
	if TOUCH then
		local limit = Instance.new("UISizeConstraint")
		limit.MaxSize = Vector2.new(TOUCH_MESSAGES, math.huge)
		limit.Parent = label
	end
	for key, value in props do
		(label :: any)[key] = value
	end
	return label
end

-- Keys and mouse (not touch or a gamepad): hints and slot labels name keys only then.
local function usesKeys(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end

local function show(label: TextLabel, on: boolean)
	if shown[label] == on then
		return
	end
	shown[label] = on
	if on then
		label.Visible = true
	end
	local tween = Theme.tween(label, FADE, {
		BackgroundTransparency = if on then PILL_TRANSPARENCY else 1,
		TextTransparency = if on then 0 else 1,
	})
	if not on then
		tween.Completed:Connect(function()
			if shown[label] == false then
				label.Visible = false
			end
		end)
	end
end

-- The combat model (enemy or player: anything with a Statuses attribute) that owns a part.
local function combatModel(node: Instance?): Instance?
	while node and node ~= workspace do
		if type(node:GetAttribute("Statuses")) == "string" then
			return node
		end
		node = node.Parent
	end
	return nil
end

-- The aim: under the mouse on PC, under the screen centre on touch. Returns the combat model aimed at (if any)
-- and the aim point. On touch a ray that misses soft-locks to the enemy nearest the centre ray, within 12 degrees;
-- the server still validates the point like any other.
local function aim(useMouse: boolean): (Instance?, Vector3)
	local camera = workspace.CurrentCamera
	local point = if useMouse then UserInputService:GetMouseLocation() else camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * AIM_RANGE, params)
	local target = combatModel(if hit then hit.Instance else nil)
	local best, bestDot = nil :: Model?, SOFT_LOCK
	if not target and not useMouse then
		for _, enemy in CollectionService:GetTagged("Enemy") do
			if enemy:IsA("Model") and enemy:IsDescendantOf(workspace) then
				local offset = enemy:GetPivot().Position - ray.Origin
				local dot = if offset.Magnitude > 0.1 then offset.Unit:Dot(ray.Direction) else 0
				if dot > bestDot and offset.Magnitude <= AIM_RANGE then
					best, bestDot = enemy, dot
				end
			end
		end
	end
	if best then
		return best, best:GetPivot().Position
	end
	return target, if hit then hit.Position else ray.Origin + ray.Direction * AIM_RANGE
end

local function aimPoint(useMouse: boolean): Vector3
	local sky = Fx.SkyAim.point()
	if sky then
		return sky -- Sky Strike: the circle on the ground is the aim
	end
	local _, point = aim(useMouse)
	return point
end

-- Marks each slot whose technique would trigger a combo on the aimed-at target and names the combos in one chip,
-- which takes the controls hint's place (cross-fade).
local function refreshPrimed()
	local target = aim(not TOUCH)
	local value = if target then target:GetAttribute("Statuses") else nil
	local statuses = if type(value) == "string" and value ~= "" then string.split(value, ",") else {}
	local names = {}
	for _, view in slots do
		local reaction = if view.domain and #statuses > 0 then ComboLookup.hitReaction(statuses, view.domain) else nil
		view.primed = reaction ~= nil
		if reaction then
			table.insert(names, `{view.label} → {reaction.name}`)
		end
	end
	if reticle then
		reticle.Color = if target then Theme.color.gold else Theme.color.text
	end
	if chip and #names > 0 then
		chip.Text = table.concat(names, "     ")
	end
	if chip and hint then
		show(chip, #names > 0)
		show(hint, hintWanted and #names == 0 and not noticeUp)
	end
end

-- The line above the HUD: what to do with an empty loadout, the PC controls, or the first-casts touch hint.
-- The Test panel is a Studio tool (its button is hidden elsewhere), so only Studio is told about it.
local function emptyHint(): string
	if not RunService:IsStudio() then
		return ""
	end
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.KeyboardAndMouse then
		return "Press T to pick abilities"
	elseif preferred == Enum.PreferredInput.Touch then
		return "Tap Test to pick abilities"
	end
	return "" -- gamepad: the panel has no gamepad path
end

local function refreshHint()
	local empty = true
	for _, view in slots do
		empty = empty and view.technique == ""
	end
	local text = if empty
		then emptyHint()
		elseif usesKeys() then CONTROLS_HINT
		elseif casts < TOUCH_HINT_CASTS then TOUCH_HINT
		else ""
	hintWanted = text ~= ""
	if hint and hintWanted then
		hint.Text = text -- an outgoing hint keeps its text while it fades
	end
end

local function dodgeDirection(): Vector3
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.MoveDirection.Magnitude > 0.1 then
		return humanoid.MoveDirection
	end
	local look = workspace.CurrentCamera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
end

local TAP = 0.3 -- a Hold key let go sooner than this latches the charge instead of firing it
-- What each mouse button does to a charge, shown by the cursor while charging (like an alt-fire prompt). A Hold
-- technique not listed only has the left: let it go.
local CLICK_HINTS: { [string]: { string } } = {
	["Fire.EmberBolt"] = { "THROW", "LOB" },
}

-- What the second press of a Recast technique does: the word its slot shows while the window is open, and the
-- prompt shown by the cursor for a moment when the window opens (then only the slot word stays, so a long window,
-- like a summon's, never nags). Combo keeps its hit count.
local RECASTS: { [string]: { string } } = {
	Fuse = { "BLOW", "Blow up the fuse" },
	Charges = { "DASH", "Dash again" },
	Swap = { "SWAP", "Swap places with the marked target" },
	Grapple = { "PULL", "Pull yourself to the anchor" },
	SkyDrop = { "STRIKE", "Click to strike the circle" },
	Recall = { "RETURN", "Return to your anchor" },
	Minion = { "SEND", "Send your summon where you point" },
	Horde = { "SEND", "Send the pack where you point" },
}
local RECAST_PROMPT = 2.5 -- seconds the recast prompt stays by the cursor
local recastPrompt: { slot: number, until_: number }? = nil

type ClickHint = {
	gui: ScreenGui,
	root: Frame,
	right: Frame,
	leftText: TextLabel,
	rightText: TextLabel,
	recast: Frame, -- the recast prompt: a key cap and what that press does
	recastKey: TextLabel,
	recastText: TextLabel,
}

-- A small mouse drawn in UI with one button lit (left or right), and what that button does next to it.
local function mouseChip(parent: Instance, lit: "left" | "right", order: number): (Frame, TextLabel)
	local mouseRow = Theme.box(parent, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 38) })
	mouseRow.LayoutOrder = order
	Theme.list(mouseRow, Enum.FillDirection.Horizontal, 6).VerticalAlignment = Enum.VerticalAlignment.Center
	local body = Theme.box(mouseRow, {
		Size = UDim2.fromOffset(26, 36),
		BackgroundTransparency = 0.25,
		BackgroundColor3 = Theme.color.ink,
		ClipsDescendants = true,
	})
	Theme.corner(body, 12)
	Theme.stroke(body, Theme.color.text, 1.5)
	for _, side in { "left", "right" } do
		local button = Theme.box(body, {
			Position = UDim2.fromScale(if side == "left" then 0 else 0.5, 0),
			Size = UDim2.fromScale(0.5, 0.45),
			BackgroundTransparency = if side == lit then 0 else 1,
			BackgroundColor3 = Theme.color.gold,
		})
		Theme.stroke(button, Theme.color.text, 1)
	end
	local text = Theme.label(mouseRow, "", {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 36),
		TextWrapped = false,
		FontFace = Theme.font.bold,
		TextSize = Theme.size.heading,
		TextStrokeTransparency = 0.4,
	})
	return mouseRow, text
end

local function buildClickHint(): ClickHint
	local gui = Theme.screen("ChargeHint", 2)
	gui.IgnoreGuiInset = true -- placed by the mouse position, which counts the top bar
	gui.Enabled = false
	-- a dark plate, so it reads over fire and sky
	local root = Theme.box(gui, {
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 0.35,
		BackgroundColor3 = Theme.color.ink,
	})
	Theme.corner(root, 8)
	Theme.pad(root, 6)
	Theme.list(root, Enum.FillDirection.Horizontal, 14)
	local left, leftText = mouseChip(root, "left", 1)
	local right, rightText = mouseChip(root, "right", 2)
	local recast = Theme.box(root, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 38) })
	recast.LayoutOrder = 3
	Theme.list(recast, Enum.FillDirection.Horizontal, 8).VerticalAlignment = Enum.VerticalAlignment.Center
	local cap = Theme.box(recast, {
		Size = UDim2.fromOffset(30, 30),
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.color.gold,
	})
	Theme.corner(cap, 6)
	Theme.stroke(cap, Theme.color.text, 1.5)
	local recastKey = Theme.label(cap, "", {
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.font.bold,
		TextSize = Theme.size.heading,
		TextColor3 = Theme.color.ink,
	})
	local recastText = Theme.label(recast, "", {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 36),
		TextWrapped = false,
		FontFace = Theme.font.bold,
		TextSize = Theme.size.heading,
		TextStrokeTransparency = 0.4,
	})
	left:SetAttribute("Charge", true)
	right:SetAttribute("Charge", true)
	return {
		gui = gui,
		root = root,
		right = right,
		leftText = leftText,
		rightText = rightText,
		recast = recast,
		recastKey = recastKey,
		recastText = recastText,
	}
end

-- Lets go of a charging Hold technique: `lob` (right click) throws it close in an arc instead of straight.
local function letGo(slot: number, useMouse: boolean, lob: boolean)
	local view = slots[slot]
	view.charging = nil
	view.latchedUntil = 0
	view.thrown = view.down
	Net.fireServer("Combat.Release", slot, aimPoint(useMouse), lob)
end

-- The slot whose Hold technique is charging now (key held, or tapped and latched), if any.
local function chargingSlot(): number?
	local now = os.clock()
	for slot, view in slots do
		local hold = view.mechanic ~= nil and view.mechanic.input == "Hold"
		if hold and not view.thrown and ((view.down and view.charging) or view.latchedUntil > now) then
			return slot
		end
	end
	return nil
end

local predictMove: (slot: number, useMouse: boolean) -> boolean -- defined with the movement code below
local predictChase: () -> boolean
local skyPredictedAt = 0 -- when this client last started Sky Strike on its own (a refusal also ends its aim view)

local function cast(slot: number, useMouse: boolean)
	local view = slots[slot]
	if view.latchedUntil > os.clock() then
		letGo(slot, useMouse, false) -- a second press throws a latched charge
		return
	end
	wake()
	view.down = true
	view.downAt = os.clock()
	view.thrown = false
	if view.technique ~= "" and casts < TOUCH_HINT_CASTS then
		casts += 1
		refreshHint()
	end
	local aimed = aimPoint(useMouse)
	local predicted = predictMove(slot, useMouse) -- a movement technique starts on this screen at once
	Net.fireServer("Combat.Cast", slot, aimed, if predicted then true else nil)
	if view.technique ~= "" and view.technique == Fx.SkyAim.technique() then
		Fx.SkyAim.dived() -- that press was the dive
	end
end

-- The slot holding a technique, if equipped.
local function slotOf(technique: string): number?
	for slot, view in slots do
		if view.technique == technique then
			return slot
		end
	end
	return nil
end

-- The end of a hold (key or button up). Only Hold techniques listen for it.
local function release(slot: number, useMouse: boolean)
	local view = slots[slot]
	local mechanic = view.mechanic
	if not view.down then
		return
	end
	view.down = false
	if mechanic == nil or mechanic.input ~= "Hold" or view.thrown then
		view.thrown = false
		return
	end
	if os.clock() - view.downAt < TAP and mechanic.id ~= "Block" then
		-- a tap: the charge goes on by itself (moving freely) until a click or a second press, or it fires at full
		view.latchedUntil = view.downAt + mechanic.windup + (mechanic.maxHold or 0) + 0.3
		return
	end
	letGo(slot, useMouse, false)
end

local function basic(useMouse: boolean)
	local charging = chargingSlot()
	if charging then
		letGo(charging, useMouse, false) -- a click throws the charge
		return
	end
	local sky = Fx.SkyAim.technique()
	local skySlot = if sky then slotOf(sky) else nil
	if skySlot then
		cast(skySlot, useMouse) -- aiming from the sky: a click dives
		return
	end
	if predictChase() then
		Net.fireServer("Combat.Basic", aimPoint(useMouse), true)
		return
	end
	Net.fireServer("Combat.Basic", aimPoint(useMouse))
end

local move: (direction: any, distance: any, duration: any, steer: any, stop: any) -> ()
local current: Attachment? = nil -- the move running now (a new one replaces it)
local predicted: Attachment? = nil -- the dodge this client started itself (Combat.Halt stops it)
local DODGE_LOCKOUT = 0.6 -- same as the server's; a press inside it is not predicted
local dodgeReady = 0

--[[
	Movement techniques start on this client at once (like the dodge) when this screen says they may: off
	cooldown, enough energy, and for a dive the open window. Sky Strike's rise and hover and its dive, and the
	Fuse sprint. The server runs the same move from Shared.Abilities.Predict without moving the body again, and
	sends Combat.Halt if it refused, which stops the predicted move. Returns true if it started one.
]]
function predictMove(slot: number, useMouse: boolean): boolean
	local view = slots[slot]
	local technique = Techniques.byId[view.technique]
	local mechanic = view.mechanic
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if technique == nil or mechanic == nil or root == nil or not root:IsA("BasePart") then
		return false
	end
	local now = os.clock()
	local open = view.recastFinish > now
	local energy = character and character:GetAttribute("Energy")
	local ready = view.finish <= now
		and not open
		and type(energy) == "number"
		and energy >= Frames.byId[technique.frame].energy
	if mechanic.id == "SkyDrop" then
		local sky = Predict.SkyDrop
		if open then
			-- the dive: at the circle, clamped to the reach like the server does
			local point = Fx.SkyAim.point() or aimPoint(useMouse)
			local flat = (point - root.Position) * Vector3.new(1, 0, 1)
			if flat.Magnitude > sky.reach then
				point = Vector3.new(root.Position.X, point.Y, root.Position.Z) + flat.Unit * sky.reach
			end
			local dive = point + Vector3.new(0, sky.stand, 0) - root.Position
			move(dive.Unit, dive.Magnitude, math.clamp(dive.Magnitude / sky.diveSpeed, 0.15, 0.5), false)
			predicted = current
			return true
		elseif ready then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { character :: Instance }
			local ceiling = workspace:Raycast(root.Position, Vector3.new(0, sky.up + 3, 0), params)
			local up = if ceiling then math.max(ceiling.Distance - 4, 0) else sky.up
			move(Vector3.yAxis, up, sky.time, false, true)
			predicted = current
			skyPredictedAt = now
			Fx.SkyAim.aim(technique.id, root, sky.time, sky.hover, sky.reach, 9)
			task.delay(sky.time, function()
				if Fx.SkyAim.technique() == technique.id then
					move(Vector3.yAxis, 0.01, sky.hover, false) -- hang in the sky while aiming
					predicted = current
				end
			end)
			return true
		end
	elseif mechanic.id == "Fuse" and ready then
		local fuse = Predict.Fuse
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		move(if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis, fuse.speed * fuse.run, fuse.run, true)
		predicted = current
		return true
	end
	return false
end

-- A launched enemy in reach of the chase: fly at it now; the server grabs it (or halts the flight).
function predictChase(): boolean
	local target = Fx.chaseCue()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local targetRoot = target and target:FindFirstChild("HumanoidRootPart")
	if
		target == nil
		or root == nil
		or not root:IsA("BasePart")
		or targetRoot == nil
		or not targetRoot:IsA("BasePart")
	then
		return false
	end
	local chase = Predict.Chase
	local offset = targetRoot.Position + Vector3.new(0, chase.lift, 0) - root.Position
	local flight = math.clamp(offset.Magnitude / chase.speed, chase.minFlight, chase.maxFlight)
	move(offset.Unit, math.max(offset.Magnitude - chase.short, 0), flight, false, true)
	predicted = current
	return true
end

-- Shift: the dodge starts on this client at once (no wait for the server); the server pays for it and sends
-- Combat.Halt if it refuses, which stops it.
local function dodge()
	local direction = dodgeDirection()
	local character = player.Character
	local stamina = if character then character:GetAttribute("Stamina") else nil
	local now = os.clock()
	if now >= dodgeReady and type(stamina) == "number" and stamina >= 20 then
		dodgeReady = now + DODGE_LOCKOUT
		move(direction, Frames.DODGE_DISTANCE, Frames.DODGE_TIME, nil)
		predicted = current -- only this move is stopped if the server refuses the dodge
		Fx.dashed(direction, Frames.DODGE_DISTANCE, Frames.DODGE_TIME)
	end
	Net.fireServer("Combat.Dodge", direction)
end

-- Combat.Move: the server asks this client to move its own character (dash, dodge, leap).
-- A flat direction moves along the ground and leaves gravity and jumps alone. A direction with a vertical part
-- moves in 3D (launches, floats, dives). With `steer` true the move follows the player's movement input each
-- frame; with `steer` false it is a precise move that brakes at its end (not after an upward launch), so the
-- character stops where the server meant. Without `steer` (dodge) the character keeps its momentum, as before.
-- `stop` true brakes at the end whatever the direction (the chase stops dead at its target in the air).
function move(direction: any, distance: any, duration: any, steer: any, stop: any)
	if typeof(direction) ~= "Vector3" or type(distance) ~= "number" or type(duration) ~= "number" then
		return
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local vertical = math.abs(direction.Y) > 0.01
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or duration <= 0 or (flat.Magnitude < 0.01 and not vertical) then
		return
	end
	local speed = distance / duration
	local attachment = Instance.new("Attachment")
	attachment.Name = "CombatMove"
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis -- horizontal only: gravity and jumps still work
	velocity.MaxAxesForce = Vector3.new(MOVE_FORCE, if vertical then MOVE_FORCE else 0, MOVE_FORCE)
	velocity.VectorVelocity = (if vertical then direction.Unit else flat.Unit) * speed
	velocity.Parent = attachment
	attachment.Parent = root
	if current then
		current:Destroy()
	end
	current = attachment
	local steering = if steer == true
		then RunService.RenderStepped:Connect(function()
			-- movement input (or the camera's look) turns the horizontal part; a glide keeps its sink
			local unit = if vertical then direction.Unit else flat.Unit
			local across = Vector3.new(unit.X, 0, unit.Z).Magnitude
			velocity.VectorVelocity = dodgeDirection() * speed * across + Vector3.new(0, unit.Y * speed, 0)
		end)
		else nil
	task.delay(duration, function()
		if steering then
			steering:Disconnect()
		end
		-- a move that another one already replaced must not brake the new one
		local stillMine = current == attachment
		if stillMine then
			current = nil
		end
		local brake = stop == true or (steer == false and direction.Y <= 0.01)
		if stillMine and brake and root:IsA("BasePart") and root.Parent then
			-- a dive (pointing down) lands dead still, so the body does not bounce or trip on the impact
			local keepFall = if direction.Y < -0.3 or stop == true then 0 else root.AssemblyLinearVelocity.Y
			root.AssemblyLinearVelocity = Vector3.new(0, keepFall, 0)
		end
		attachment:Destroy() -- takes the LinearVelocity with it; harmless if the character is already gone
	end)
end

-- How to use a Hold or Recast technique, said once per session when the first one is equipped.
local function teach(slot: number, technique: Techniques.Technique, mechanic: Mechanics.Mechanic)
	-- each kind of recast says what it does once; a Hold says how to charge once
	local lesson = if mechanic.input == "Recast" then mechanic.id else mechanic.input
	if mechanic.input == "Tap" or taught[lesson] then
		return
	end
	taught[lesson] = true
	local key = if usesKeys() then KEY_NAMES[slot] else "the button"
	local how = if mechanic.input == "Recast"
		then `recast it ({if usesKeys() then `press {key}` else "tap it"} again): {string.lower(
			(RECASTS[mechanic.id] or { "", "it goes again" })[2]
		)}`
		elseif mechanic.id == "Block" then `hold {key} to block`
		elseif usesKeys() then `tap {key} to charge as you move, then click to throw (right click: lob it close)`
		else "hold the button to charge, let go to throw (or tap it, then tap Attack to throw)"
	showNotice(`{technique.name}: {how}`, TEACH_SECONDS)
end

local function refreshLoadout(initial: boolean?)
	local loadout = player:GetAttribute("Loadout")
	local ids = string.split(if type(loadout) == "string" then loadout else "", "|")
	for slot, view in slots do
		local technique = Techniques.byId[ids[slot] or ""]
		local mechanic = if technique then Mechanics.byId[technique.mechanic] else nil
		local domain = technique and Domains.byId[technique.domain]
		local color = if domain then domain.color else Theme.color.stroke
		local changed = view.technique ~= (if technique then technique.id else "")
		view.name.Text = if technique then technique.name else ""
		view.button.Visible = technique ~= nil -- only equipped abilities are drawn
		if view.key then
			view.key.Visible = usesKeys()
		end
		view.color = color
		view.label = if technique and not usesKeys() then technique.name else KEY_NAMES[slot]
		view.technique = if technique then technique.id else ""
		view.mechanic = mechanic
		view.domain = if technique and ComboLookup.triggers(technique) then technique.domain else nil
		view.tag.Text = if not mechanic
			then ""
			elseif mechanic.input == "Hold" then "HOLD"
			elseif mechanic.input == "Recast" then "RECAST"
			elseif mechanic.move then MOVE_GLYPH
			else ""
		view.tag.TextSize = if view.tag.Text == MOVE_GLYPH then 15 else 11
		view.tag.Visible = view.tag.Text ~= ""
		view.stripe.BackgroundColor3 = color
		if changed then
			view.charging, view.recastFinish, view.recastCount = nil, 0, 0
			view.latchedUntil = 0
			if technique and mechanic and not initial then
				teach(slot, technique, mechanic)
			end
		end
	end
	refreshHint()
end

-- The Roblox touch jump button, once the default controls have made it.
local function jumpButton(playerGui: Instance): GuiObject?
	local touchGui = playerGui:FindFirstChild("TouchGui")
	local frame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	local jump = frame and frame:FindFirstChild("JumpButton")
	return if jump and jump:IsA("GuiObject") and jump.AbsoluteSize.X > 0 then jump else nil
end

-- Touch layout, all in reach of the right thumb: Attack just above the jump button, Dodge to its left, and the 4
-- ability buttons in an arc around those three (left of Dodge, two on the diagonal, above Attack). Hints and
-- notices sit at the bottom, left of the arc. Without a jump button: the phone default, 70 px.
local function layoutTouch(
	gui: ScreenGui,
	buttons: { GuiObject },
	messages: { GuiObject },
	attack: GuiObject,
	dodgeButton: GuiObject,
	jump: GuiObject?
)
	local size = gui.AbsoluteSize
	local jumpSize = if jump then jump.AbsoluteSize else Vector2.new(70, 70)
	local jumpPosition = if jump then jump.AbsolutePosition - gui.AbsolutePosition else size - Vector2.new(95, 90)
	local centre = jumpPosition + jumpSize / 2
	attack.Position = UDim2.fromOffset(centre.X, jumpPosition.Y - TOUCH_GAP)
	dodgeButton.Position = UDim2.fromOffset(jumpPosition.X - TOUCH_GAP, centre.Y)
	-- far: past Dodge (or Attack). near: clear of Attack's side and Dodge's top. diagonal: clear of each other.
	local far = jumpSize.X / 2 + TOUCH_GAP + ATTACK_SIZE + TOUCH_GAP + SLOT_SIZE / 2
	local near = ATTACK_SIZE / 2 + TOUCH_GAP + SLOT_SIZE / 2
	local diagonal = math.max(far - 13, near + SLOT_SIZE + SLOT_GAP)
	local offsets = {
		Vector2.new(-far, 0),
		Vector2.new(-diagonal, -near),
		Vector2.new(-near, -diagonal),
		Vector2.new(0, -far),
	}
	-- slots 5-10: a second, wider arc around the first, from the left round to straight up
	local outer = far + SLOT_SIZE + SLOT_GAP
	for index = 0, 5 do
		local angle = math.rad(180 + 90 * index / 5)
		table.insert(offsets, Vector2.new(math.cos(angle), math.sin(angle)) * outer)
	end
	for slot, button in buttons do
		button.Position = UDim2.fromOffset(centre.X + offsets[slot].X, centre.Y + offsets[slot].Y)
	end
	local left = centre.X - far - SLOT_SIZE * 1.5 - SLOT_GAP - TOUCH_GAP
	for index, message in messages do
		message.Position = UDim2.fromOffset(left, size.Y - 4 - (index - 1) * 26)
	end
end

local function slotButton(parent: Instance, slot: number): TextButton
	local button = Theme.button(parent, "", {
		Name = `Slot{slot}`,
		AnchorPoint = if TOUCH then Vector2.new(0.5, 0.5) else Vector2.zero,
		Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE),
		LayoutOrder = slot,
		ClipsDescendants = true,
	})
	button.Visible = false -- drawn once a technique is equipped
	local name = Theme.label(button, "", {
		Position = UDim2.fromOffset(3, 17),
		Size = UDim2.new(1, -6, 1, -25),
		FontFace = Theme.font.bold,
	})
	Theme.fitText(name, Theme.size.small)
	local tab: TextLabel? = nil
	if not TOUCH then
		-- the key, large on a dark tab in the corner
		tab = Theme.label(button, KEY_NAMES[slot], {
			Name = "Key",
			Size = UDim2.fromOffset(18, 18),
			BackgroundTransparency = 0.2,
			BackgroundColor3 = Theme.color.ink,
			TextSize = Theme.type.hud,
			TextColor3 = Theme.color.gold,
			FontFace = Theme.font.bold,
			ZIndex = 3, -- above the cooldown sweep
		})
		Theme.corner(tab :: TextLabel)
	end
	local tag = Theme.label(button, "", {
		Name = "Tag",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -2, 0, 2),
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Theme.color.ink,
		TextSize = 11,
		TextWrapped = false,
		FontFace = Theme.font.bold,
		ZIndex = 3, -- above the cooldown sweep
		Visible = false,
	})
	Theme.corner(tag, 3)
	local tagPadding = Instance.new("UIPadding")
	tagPadding.PaddingLeft, tagPadding.PaddingRight = UDim.new(0, 3), UDim.new(0, 3)
	tagPadding.Parent = tag
	local stripe = Theme.box(button, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(0.6, 0, 0, 5),
		BackgroundTransparency = 0,
	})
	local sweep = Theme.box(button, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 0.3,
		BackgroundColor3 = Theme.color.ink,
		ZIndex = 2,
	})
	local seconds = Theme.label(button, "", {
		Size = UDim2.fromScale(1, 1),
		TextSize = Theme.type.heading,
		FontFace = Theme.font.bold,
		TextStrokeTransparency = 0.4,
		TextStrokeColor3 = Theme.color.ink,
		ZIndex = 3,
	})
	local meter = Theme.box(button, {
		Name = "Meter",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.color.ink,
		ZIndex = 4,
		Visible = false,
	})
	local meterFill = Theme.box(meter, { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundTransparency = 0 })
	slots[slot] = {
		button = button,
		key = tab,
		name = name,
		stroke = Theme.stroke(button, nil, 1),
		stripe = stripe,
		sweep = sweep,
		seconds = seconds,
		tag = tag,
		meter = meter,
		meterFill = meterFill,
		color = Theme.color.stroke,
		label = KEY_NAMES[slot],
		technique = "",
		mechanic = nil,
		domain = nil,
		primed = false,
		down = false,
		charging = nil,
		downAt = 0,
		latchedUntil = 0,
		thrown = false,
		recastFinish = 0,
		recastTotal = 1,
		recastCount = 0,
		finish = 0,
		total = 1,
	}
	-- Press casts and letting go releases (Hold techniques), wherever the finger or cursor is by then.
	button.InputBegan:Connect(function(input)
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if not touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		cast(slot, not touch)
		local ended: RBXScriptConnection
		ended = UserInputService.InputEnded:Connect(function(other)
			if (other :: any) == input or (not touch and other.UserInputType == Enum.UserInputType.MouseButton1) then
				ended:Disconnect()
				release(slot, not touch)
			end
		end)
	end)
	return button
end

-- One slot's look this frame. A press-again window beats a charge, which beats the cooldown.
local function drawSlot(view: SlotView, now: number)
	local mechanic = view.mechanic
	local left = view.finish - now
	local recastLeft = view.recastFinish - now
	local charged: number? = nil
	if view.charging and mechanic and mechanic.maxHold then
		local held = now - view.charging - mechanic.windup
		if held > mechanic.maxHold + CHARGE_FLASH then
			view.charging = nil -- the server fired it at full charge
		else
			charged = math.clamp(held / mechanic.maxHold, 0, 1)
		end
	end
	local pulse = 0.5 + 0.5 * math.sin(now * 12)
	local busy = recastLeft > 0 or charged ~= nil
	view.meter.Visible = busy
	view.sweep.Size = UDim2.fromScale(1, if busy then 0 else math.clamp(left / view.total, 0, 1))
	view.name.TextTransparency = if recastLeft > 0 then 1 elseif left > 0 and not busy then 0.8 else 0
	if recastLeft > 0 then
		view.seconds.TextSize = if mechanic and mechanic.id == "Combo" then Theme.size.heading else 13
		view.seconds.TextColor3 = Theme.color.gold
		local word = if mechanic then RECASTS[mechanic.id] else nil
		view.seconds.Text = if mechanic and mechanic.id == "Combo"
			then `x{view.recastCount + 1}`
			else if word then word[1] else "AGAIN"
		view.meterFill.Size = UDim2.fromScale(math.clamp(recastLeft / view.recastTotal, 0, 1), 1)
		view.meterFill.BackgroundColor3 = view.color
		view.stroke.Color = view.color:Lerp(Theme.color.text, pulse)
		view.stroke.Thickness = 3 + pulse
		return
	end
	view.seconds.TextSize = Theme.size.heading
	view.seconds.TextColor3 = Theme.color.text
	view.seconds.Text = if left > 0 and not charged then string.format("%.1f", left) else ""
	if charged then
		local full = charged >= 1
		view.meterFill.Size = UDim2.fromScale(charged, 1)
		view.meterFill.BackgroundColor3 = if full and pulse > 0.5 then Theme.color.text else Theme.color.gold
	end
	if view.primed then -- gold pulse
		view.stroke.Color = Theme.color.gold
		view.stroke.Thickness = 3 + pulse
	else
		view.stroke.Color = Theme.color.stroke -- the domain colour is only on the stripe, not the whole border
		view.stroke.Thickness = 1
	end
end

-- The default PlayerModule reads its Shift Lock keys from a BoundKeys StringValue and follows changes to it.
local function moveShiftLock()
	local playerModule = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 30)
	local camera = playerModule and playerModule:WaitForChild("CameraModule", 30)
	local controller = camera and camera:WaitForChild("MouseLockController", 30)
	local bound = controller and controller:WaitForChild("BoundKeys", 30)
	if bound and bound:IsA("StringValue") then
		bound.Value = SHIFT_LOCK_KEYS
	end
end

function Hud.start()
	-- the number keys cast techniques: Roblox's tool backpack (which also uses them) is turned off
	pcall(function()
		game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	task.spawn(moveShiftLock)
	local gui = Theme.screen("Hud", 1)
	gui.Enabled = false -- shown once there is a character
	local noticeGui = Theme.screen("Notice", 20) -- above the Test panel (10), so a refusal shows while it is open

	-- PC: slots and bars in one block at the bottom centre. Touch: the bars alone, a slim strip at the top left.
	local root = Theme.box(gui, {
		Name = "Root",
		AnchorPoint = if TOUCH then Vector2.zero else Vector2.new(0.5, 1),
		Position = if TOUCH then UDim2.fromOffset(8, 4) else UDim2.new(0.5, 0, 1, -8),
		Size = if TOUCH then UDim2.fromOffset(TOUCH_BARS, 30) else UDim2.fromOffset(ROOT_WIDTH, ROOT_HEIGHT),
	})

	-- One line above the HUD: the controls (or what to do with an empty loadout), or the primed combos.
	local above = UDim2.new(0.5, 0, 1, -8 - ROOT_HEIGHT - 6)
	local anchor = if TOUCH then Vector2.new(1, 1) else Vector2.new(0.5, 1) -- touch: placed by layoutTouch
	local hintLabel = pill(gui, { Name = "Hint", AnchorPoint = anchor, Position = above, TextSize = Theme.type.body })
	local chipLabel = pill(gui, {
		Name = "Primed",
		AnchorPoint = anchor,
		Position = above,
		FontFace = Theme.font.bold,
		TextColor3 = Theme.color.gold,
	})
	hint, chip = hintLabel, chipLabel
	local notice = pill(noticeGui, {
		Name = "Notice",
		AnchorPoint = anchor,
		Position = above - UDim2.fromOffset(0, 28),
		FontFace = Theme.font.bold,
		TextColor3 = Theme.color.gold,
	})
	local noticeId = 0
	showNotice = function(text: string, seconds: number?)
		noticeId += 1
		local id = noticeId
		notice.Text = text
		show(notice, true)
		noticeUp = true
		refreshPrimed()
		task.delay(seconds or NOTICE_SECONDS, function()
			if id == noticeId then
				show(notice, false)
				noticeUp = false
				refreshPrimed()
			end
		end)
	end

	local buttons: { GuiObject } = {}
	local row = Theme.box(root, { Name = "Abilities", Size = UDim2.new(1, 0, 0, SLOT_SIZE), Visible = not TOUCH })
	Theme.list(row, Enum.FillDirection.Horizontal, SLOT_GAP).HorizontalAlignment = Enum.HorizontalAlignment.Center
	for slot = 1, Frames.SLOTS do
		buttons[slot] = slotButton(if TOUCH then gui else row, slot)
	end

	local top = if TOUCH then 0 else SLOT_SIZE + 8
	local healthHeight = if TOUCH then 14 else 20
	local healthGroup, healthBar, healthFill = fadingBar(
		root,
		Theme.color.health,
		"Health",
		if TOUCH then UDim2.fromOffset(0, top) else UDim2.new(0.5, -BAR_WIDTH / 2, 0, top),
		if TOUCH then UDim2.new(1, 0, 0, healthHeight) else UDim2.fromOffset(BAR_WIDTH, healthHeight)
	)
	local shieldFill = Theme.box(healthBar, {
		Name = "Shield",
		Size = UDim2.fromScale(0, 0.3),
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.color.shield,
		ZIndex = 2,
	})
	local healthText = Theme.label(healthBar, "", {
		Size = UDim2.fromScale(1, 1),
		TextSize = if TOUCH then 12 else Theme.type.hud,
		FontFace = Theme.font.bold,
		TextStrokeTransparency = 0.4,
		TextStrokeColor3 = Theme.color.ink,
		ZIndex = 3,
	})
	-- Energy and stamina: thin, muted, no names (the colour says which). PC: side by side under health.
	local fills: { Frame } = {}
	local groups: { CanvasGroup } = {}
	for index, name in { "Energy", "Stamina" } do
		local half = BAR_WIDTH / 2
		local group, _bar, fill = fadingBar(
			root,
			if index == 1 then Theme.color.energy else Theme.color.stamina,
			name,
			if TOUCH
				then UDim2.fromOffset(0, healthHeight + 2 + (index - 1) * 8)
				else UDim2.new(0.5, -half + (index - 1) * (half + 3), 0, top + healthHeight + 6),
			if TOUCH then UDim2.new(1, 0, 0, 6) else UDim2.fromOffset(half - 3, 8)
		)
		groups[index], fills[index] = group, fill
	end
	local energyFill, staminaFill = fills[1], fills[2]
	local energyGroup, staminaGroup = groups[1], groups[2]

	-- Touch: Attack and Dodge around the Roblox jump button, the ability arc around those (placed by layoutTouch),
	-- and a reticle at the screen centre, where casts aim.
	local placeTouch: (() -> ())? = nil
	local reticleGui: ScreenGui? = nil
	if TOUCH then
		local attack = Theme.button(gui, "Attack", {
			AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromOffset(ATTACK_SIZE, ATTACK_SIZE),
		})
		Theme.stroke(attack, Theme.color.gold, 2)
		attack.Activated:Connect(function()
			basic(false)
		end)
		local dodgeButton = Theme.button(gui, "Dodge", {
			AnchorPoint = Vector2.new(1, 0.5),
			Size = UDim2.fromOffset(DODGE_SIZE.X, DODGE_SIZE.Y),
		})
		Theme.stroke(dodgeButton, Theme.color.gold, 2)
		dodgeButton.Activated:Connect(dodge)
		local playerGui = player:WaitForChild("PlayerGui")
		placeTouch = function()
			layoutTouch(gui, buttons, { hintLabel, notice }, attack, dodgeButton, jumpButton(playerGui))
			chipLabel.Position = hintLabel.Position
		end

		local centreGui = Theme.screen("Reticle", 0)
		centreGui.IgnoreGuiInset = true -- the aim ray goes through the middle of the whole viewport
		centreGui.Enabled = false
		reticleGui = centreGui
		local ring = Theme.box(centreGui, {
			Name = "Ring",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(16, 16),
			Active = false,
		})
		Theme.corner(ring, 8)
		reticle = Theme.stroke(ring, Theme.color.text, 2)
		local edge = Theme.box(ring, { -- an ink edge, so the ring reads on light ground
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(20, 20),
		})
		Theme.corner(edge, 10)
		Theme.stroke(edge, Theme.color.ink, 1)
		local dot = Theme.box(ring, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(2, 2),
			BackgroundTransparency = 0,
			BackgroundColor3 = Theme.color.text,
		})
		Theme.stroke(dot, Theme.color.ink, 1)
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return -- typing in chat or clicking UI
		end
		local slot = SLOT_KEYS[input.KeyCode]
		if slot then
			cast(slot, true)
		elseif input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			dodge()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			basic(true)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			local charging = chargingSlot()
			if charging then
				letGo(charging, true, true) -- a right click lobs the charge close
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		local slot = SLOT_KEYS[input.KeyCode]
		if slot then
			release(slot, true)
		end
	end)

	player:GetAttributeChangedSignal("Loadout"):Connect(function()
		refreshLoadout()
	end)
	refreshLoadout(true)
	-- keys named only while the player uses a keyboard; a phone with a Bluetooth keyboard counts as one
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		refreshLoadout(true) -- true: no teaching notices, only relabel
	end)

	-- One loop reads the current character every frame, so nothing needs rebinding on respawn.
	local shownHealth, shownShield = -1, -1
	local primedAt = 0
	local clickHint = if TOUCH then nil else buildClickHint()
	RunService.RenderStepped:Connect(function()
		if clickHint then
			-- by the cursor: while a Hold technique charges, what each mouse button does; for a moment after a
			-- Recast window opens, which key to press again and what it does
			local now = os.clock()
			local charging = chargingSlot()
			local prompt = recastPrompt
			local recastSlot = if prompt
					and now < prompt.until_
					and slots[prompt.slot].recastFinish > now
				then prompt.slot
				else nil
			local recastMechanic = if recastSlot then slots[recastSlot].mechanic else nil
			local recastWords = if recastMechanic then RECASTS[recastMechanic.id] else nil
			if charging == nil and recastWords == nil then
				clickHint.gui.Enabled = false
			else
				clickHint.gui.Enabled = true
				for _, part in clickHint.root:GetChildren() do
					if part:IsA("Frame") and part:GetAttribute("Charge") then
						part.Visible = charging ~= nil
					end
				end
				clickHint.recast.Visible = charging == nil
				if charging then
					local labels = CLICK_HINTS[slots[charging].technique] or { "RELEASE" }
					clickHint.leftText.Text = labels[1]
					clickHint.rightText.Text = labels[2] or ""
					clickHint.right.Visible = labels[2] ~= nil
				elseif recastSlot and recastWords then
					clickHint.recastKey.Text = KEY_NAMES[recastSlot]
					clickHint.recastText.Text = recastWords[2]
				end
				local mouse = UserInputService:GetMouseLocation()
				clickHint.root.Position = UDim2.fromOffset(mouse.X + 28, mouse.Y + 24)
			end
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		gui.Enabled = humanoid ~= nil
		if reticleGui then
			reticleGui.Enabled = gui.Enabled
		end
		if placeTouch then
			placeTouch() -- every frame: the jump button appears late and moves with the screen size
		end
		if not character or not humanoid then
			return
		end
		local maxHealth = math.max(humanoid.MaxHealth, 1)
		local health, shield = math.ceil(humanoid.Health), math.ceil(numberAttribute(character, "Shield"))
		healthFill.Size = UDim2.fromScale(math.clamp(humanoid.Health / maxHealth, 0, 1), 1)
		shieldFill.Size = UDim2.fromScale(math.clamp(shield / maxHealth, 0, 1), 0.3)
		if health ~= shownHealth or shield ~= shownShield then
			if health < shownHealth or shield < shownShield then
				wake() -- damage taken
			end
			shownHealth, shownShield = health, shield
			healthText.Text = `{health} / {math.ceil(maxHealth)}` .. (if shield > 0 then `  +{shield} shield` else "")
		end
		local energy, stamina = numberAttribute(character, "Energy"), numberAttribute(character, "Stamina")
		energyFill.Size = UDim2.fromScale(math.clamp(energy / 100, 0, 1), 1)
		staminaFill.Size = UDim2.fromScale(math.clamp(stamina / 100, 0, 1), 1)

		local now = os.clock()
		-- out of combat: health dims, energy and stamina hide while full; any damage or cast wakes them all
		local awake = now < awakeUntil
		fadeTo(healthGroup, if awake then 0 else HEALTH_IDLE)
		fadeTo(energyGroup, if awake or energy < 100 then 0 else 1)
		fadeTo(staminaGroup, if awake or stamina < 100 then 0 else 1)
		if now - primedAt >= PRIMED_INTERVAL then
			primedAt = now
			refreshPrimed()
		end
		for _, view in slots do
			drawSlot(view, now)
		end
	end)

	Net.onClient("Combat.Notice", function(text: any)
		if type(text) == "string" then
			showNotice(text)
		end
	end)
	Net.onClient("Combat.Cooldown", function(slot: any, seconds: any)
		local view = slots[slot]
		if view and type(seconds) == "number" and seconds > 0 then
			view.finish = os.clock() + seconds
			view.total = seconds
			-- the server took the cast: a Hold still held starts charging
			if (view.down or view.latchedUntil > os.clock()) and view.mechanic and view.mechanic.input == "Hold" then
				view.charging = os.clock()
			end
		end
	end)
	-- A press-again window opened on a slot for `seconds` (0 = closed).
	Net.onClient("Combat.Recast", function(slot: any, seconds: any)
		local view = slots[slot]
		if not view or type(seconds) ~= "number" then
			return
		end
		if seconds > 0 then
			if view.recastFinish <= os.clock() then
				recastPrompt = { slot = slot, until_ = os.clock() + RECAST_PROMPT } -- a window just opened
			end
			view.recastFinish = os.clock() + seconds
			view.recastTotal = seconds
			view.recastCount += 1
		else
			view.recastFinish, view.recastCount = 0, 0
		end
	end)
	Net.onClient("Combat.Move", move)
	-- the player's own body never trips: a dive landing or a dash into a bandit at speed made the humanoid fall
	-- over (a ragdoll with the joint upgrade). Knockdowns are for enemies; a player is never meant to be floored.
	local function noTrip(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
		end
	end
	player.CharacterAdded:Connect(noTrip)
	-- PvP: the server moves this player only through this client (Combat.Displace): a launch, a knockback, a
	-- hold by an opponent's grip and its release (with the throw). Held or launched, the body goes limp and
	-- stands up again once it is back on the ground.
	local holding: { Instance } = {}
	local function letGoOfGrip()
		for _, made in holding do
			made:Destroy()
		end
		table.clear(holding)
	end
	local function standUpOnLanding(humanoid: Humanoid, body: BasePart)
		local started = os.clock()
		task.spawn(function()
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { body.Parent :: Instance }
			while os.clock() - started < 4 and body.Parent and #holding == 0 do
				task.wait(0.1)
				local ground = workspace:Raycast(body.Position, Vector3.new(0, -4, 0), params)
				if os.clock() - started > 0.3 and ground and body.AssemblyLinearVelocity.Y > -2 then
					break
				end
			end
			if #holding == 0 and humanoid.Health > 0 then
				humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end)
	end
	Net.onClient("Combat.Displace", function(kind: any, data: any)
		local character = player.Character
		local body = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not (body and body:IsA("BasePart") and humanoid) or type(data) ~= "table" then
			return
		end
		if current then
			current:Destroy() -- whatever move this client was making stops
			current = nil
		end
		if kind == "launch" and typeof(data.velocity) == "Vector3" then
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
			body.AssemblyLinearVelocity = data.velocity
			body.AssemblyAngularVelocity = body.CFrame.RightVector * 5
			standUpOnLanding(humanoid, body)
		elseif kind == "shove" and typeof(data.displacement) == "Vector3" and data.displacement.Magnitude > 0.1 then
			move(data.displacement.Unit, data.displacement.Magnitude, 0.2, false)
		elseif kind == "hold" and typeof(data.grip) == "Instance" and data.grip:IsA("Attachment") then
			letGoOfGrip()
			local pin = Instance.new("Attachment")
			pin.Name = "HeldPin"
			pin.Parent = body
			local align = Instance.new("AlignPosition")
			align.Attachment0, align.Attachment1 = pin, data.grip
			align.Responsiveness, align.MaxForce = 200, 1e6
			align.Parent = body
			local turn = Instance.new("AlignOrientation")
			turn.Attachment0, turn.Attachment1 = pin, data.grip
			turn.Responsiveness, turn.MaxTorque = 60, 1e6
			turn.Parent = body
			holding = { pin, align, turn }
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
			local seconds = if type(data.seconds) == "number" then math.clamp(data.seconds, 0.1, 2) else 1.2
			local mine = holding
			task.delay(seconds + 0.3, function()
				if holding == mine then -- the release never came (lag): never stay stuck
					letGoOfGrip()
					standUpOnLanding(humanoid, body)
				end
			end)
		elseif kind == "pocket" then
			Fx.pocket(if type(data.seconds) == "number" then math.clamp(data.seconds, 0.5, 4) else 2)
		elseif kind == "pocketEnd" then
			Fx.pocketEnd()
		elseif kind == "freeze" then
			Fx.frozen(if type(data.seconds) == "number" then math.clamp(data.seconds, 0.5, 4) else 2)
		elseif kind == "release" then
			letGoOfGrip()
			if typeof(data.velocity) == "Vector3" then
				body.AssemblyLinearVelocity = data.velocity
			end
			standUpOnLanding(humanoid, body)
		end
	end)
	if player.Character then
		task.spawn(noTrip, player.Character)
	end
	Fx.SkyAim.fire = function(technique: string)
		local slot = slotOf(technique)
		if slot then
			cast(slot, true)
		end
	end
	Net.onClient("Combat.Halt", function()
		if os.clock() - skyPredictedAt < 1 then
			Fx.SkyAim.stop() -- the server refused the Sky Strike this client started
			skyPredictedAt = 0
		end
		-- the server refused a dodge: stop the dodge this client predicted, never a glide, dive or dash
		local dodging = predicted
		predicted = nil
		if dodging and dodging.Parent then
			dodging:Destroy()
			if current == dodging then
				current = nil
			end
		end
	end)
end

return Hud
