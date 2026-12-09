--!strict
-- Gate Surge banner (client only, no remotes): shows the surge phase, wave and time left, and the damaged-plaza note.
-- Reads the read-only attributes the server sets on the WorldGate part; the client sends nothing.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")

local Theme = require(script.Parent.Parent.Theme)

local GateSurge = {}

local BANNER_GAP = 6 -- pixels below the Roblox top bar

local TEXT = {
	warning = "The World Gate is stirring!",
	active = "Gate Surge: defend the Gate",
	failed = "The Gate fell: plaza damaged, forge cold. Repair it.",
}

local function build(gate: BasePart)
	local gui = Theme.screen("GateSurge", 5)
	gui.ScreenInsets = Enum.ScreenInsets.None -- full screen, so the banner centres on the real screen
	gui.IgnoreGuiInset = true
	local panel = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, GuiService.TopbarInset.Max.Y + BANNER_GAP),
		Size = UDim2.fromOffset(300, 64),
		Visible = false,
	})
	Theme.pad(panel, 8)
	local label = Theme.label(panel, "", { Size = UDim2.fromScale(1, 1), TextSize = Theme.size.heading })
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(function()
		panel.Position = UDim2.new(0.5, 0, 0, GuiService.TopbarInset.Max.Y + BANNER_GAP)
	end)

	local function refresh()
		local state = gate:GetAttribute("SurgeState") :: string?
		local cold = gate:GetAttribute("ForgeCold") == true
		local text = if state and TEXT[state] then TEXT[state] else if cold then TEXT.failed else nil
		panel.Visible = text ~= nil
		if text == nil then
			return
		end
		local left =
			math.max(0, math.ceil(((gate:GetAttribute("SurgeEndsAt") :: number?) or 0) - workspace:GetServerTimeNow()))
		if state == "active" then
			text = `{text} (wave {gate:GetAttribute("SurgeWave")}/4, {left}s)`
		elseif state == "warning" then
			text = `{text} {left}s`
		end
		label.Text = text :: string
	end

	gate:GetAttributeChangedSignal("SurgeState"):Connect(refresh)
	gate:GetAttributeChangedSignal("SurgeWave"):Connect(refresh)
	gate:GetAttributeChangedSignal("ForgeCold"):Connect(refresh)
	task.spawn(function()
		while true do
			task.wait(1)
			refresh()
		end
	end)
	refresh()

	-- Damage decoration: visible only while the server marks it damaged (collision is the map builder's choice).
	local function watchDamage(part: Instance)
		if part:IsA("BasePart") then
			local function apply()
				part.Transparency = if part:GetAttribute("Damaged") == true then 0 else 1
			end
			part:GetAttributeChangedSignal("Damaged"):Connect(apply)
			apply()
		end
	end
	for _, part in CollectionService:GetTagged("PlazaDamage") do
		watchDamage(part)
	end
	CollectionService:GetInstanceAddedSignal("PlazaDamage"):Connect(watchDamage)
end

function GateSurge.start()
	local gate = CollectionService:GetTagged("WorldGate")[1] :: BasePart?
	if gate then
		build(gate)
		return
	end
	CollectionService:GetInstanceAddedSignal("WorldGate"):Once(function(part)
		build(part :: BasePart)
	end)
end

return GateSurge
