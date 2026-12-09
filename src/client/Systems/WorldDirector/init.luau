--!strict
-- World director banner (client only, no remotes): shows the running event and the time left. Reads the read-only
-- workspace attributes DirectorEvent and DirectorEndsAt that the server sets; the client sends nothing.

local Theme = require(script.Parent.Parent.Theme)
local WorldEvents = require(game:GetService("ReplicatedStorage").Shared.WorldEvents)

local WorldDirector = {}

function WorldDirector.start()
	local gui = Theme.screen("WorldDirector", 4)
	local panel = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 84),
		Size = UDim2.fromOffset(340, 52),
		Visible = false,
	})
	Theme.pad(panel, 8)
	local label = Theme.label(panel, "", { Size = UDim2.fromScale(1, 1), TextSize = Theme.size.body })

	local function refresh()
		local def = WorldEvents.defs[workspace:GetAttribute("DirectorEvent") :: string]
		panel.Visible = def ~= nil
		if def then
			local left = math.max(
				0,
				math.ceil((workspace:GetAttribute("DirectorEndsAt") :: number) - workspace:GetServerTimeNow())
			)
			label.Text = `{def.banner} ({left}s)`
		end
	end
	workspace:GetAttributeChangedSignal("DirectorEvent"):Connect(refresh)
	task.spawn(function()
		while true do
			task.wait(1)
			refresh()
		end
	end)
	refresh()
end

return WorldDirector
