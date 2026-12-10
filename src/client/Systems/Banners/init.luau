--!strict
-- The one top-centre banner column (client only). A system asks for a slot with Banners.slot(name, priority) and gets
-- a panel it shows or hides with `.Visible`. Banners lines the visible panels up in one column with one width inside
-- the safe area, highest priority first, and shows at most MAX_VISIBLE; the rest wait until a slot frees up.

local Theme = require(script.Parent.Parent.Theme)

local MAX_VISIBLE = 2
local MAX_WIDTH = 340
local DEFAULT_HEIGHT = 52

local Banners = {}

-- Priorities: higher is shown first and wins when more than MAX_VISIBLE want to show.
Banners.PRIORITY = { Objective = 4, Surge = 3, WorldEvent = 2, Weather = 1 }

type Slot = { priority: number, wrapper: Frame, panel: Frame }

local column: Frame?
local slots: { Slot } = {}
local holds: { [string]: boolean? } = {}
local holding = false

local function getColumn(): Frame
	if column then
		return column
	end
	local gui = Theme.screen("Banners", 6)
	local frame = Theme.box(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(1, -24, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(MAX_WIDTH, math.huge)
	limit.Parent = frame
	local layout = Theme.list(frame, Enum.FillDirection.Vertical, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	column = frame
	return frame
end

-- Show the first MAX_VISIBLE wanted slots, in priority order. A panel's own Visible is only ever read, never forced.
local function arrange()
	local wanted = {}
	for _, slot in slots do
		if slot.panel.Visible and not (holding and slot.priority ~= Banners.PRIORITY.Objective) then
			table.insert(wanted, slot)
		else
			slot.wrapper.Visible = false
		end
	end
	table.sort(wanted, function(a, b)
		return a.priority > b.priority
	end)
	for index, slot in wanted do
		slot.wrapper.Visible = index <= MAX_VISIBLE
		slot.wrapper.LayoutOrder = index
	end
end

--[[
	A banner panel in the column. Show or hide it with `.Visible`; set its text and children as you like. Its width is
	fixed by the column; its height is `Size.Y.Offset` (default DEFAULT_HEIGHT).
	@param name string -- shown in the Explorer, one per owner
	@param priority number -- higher shows first (see Banners.PRIORITY)
	@return Frame -- the panel, hidden to start with
]]
function Banners.slot(name: string, priority: number): Frame
	local wrapper = Theme.box(getColumn(), {
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
	})
	local panel = Theme.panel(wrapper, { Name = "Panel", Size = UDim2.new(1, 0, 0, DEFAULT_HEIGHT), Visible = false })
	table.insert(slots, { priority = priority, wrapper = wrapper, panel = panel })
	panel:GetPropertyChangedSignal("Visible"):Connect(arrange)
	return panel
end

--[[
	While any key is held, only the Objective banner shows (a centred panel needs the room). The others queue and come
	back when every hold is released, if their owner still shows them.
	@param key string -- one per owner, e.g. "forge"
	@param on boolean -- true to hold, false to release
]]
function Banners.hold(key: string, on: boolean)
	holds[key] = if on then true else nil
	holding = next(holds) ~= nil
	arrange()
end

return Banners
