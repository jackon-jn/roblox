--!nocheck
-- Phone layout audit: ONE chunk for execute_luau on the Client data model, run under the Device Simulator.
-- Returns one string: an ABORT line (setup did not take), or findings (OVERLAP, OVERLAP-LABEL, ONJUMP,
-- INSTICK, TEXTCLIP, SMALL) then one rect line per visible element. Selftest on a fixture: `lune run phone-layout-audit.luau`.
-- Set the device FIRST (SetDeviceAsync, wait 0.5 s, then SetOrientationAsync): orientation errors on a desktop viewport.

-- Project specifics: edit these, nothing else.
local CONFIG = {
	skipGuis = { TouchGui = true, ProximityPrompts = true }, -- billboard UI is not screen space (L-012)
	minTarget = 44, -- px; buttons smaller than this get SMALL
	expectTouch = true, -- ABORT unless UserInputService.PreferredInput is Touch (the simulation took)
	expectCharacter = true, -- ABORT unless the character exists (the run reached play, not the start page)
}

-- Pure core (no Roblox API). Item: { path, kind = "button"|"label", text, x, y, w, h, clipped }.
-- Zones: { jump = rect?, stick = rect? } where rect = { x, y, w, h }.
local function hit(a, b)
	return a.x < b.x + b.w - 1 and b.x < a.x + a.w - 1 and a.y < b.y + b.h - 1 and b.y < a.y + a.h - 1
end

local function related(a, b) -- one is inside the other: not an overlap
	return a.path == b.path
		or string.sub(a.path, 1, #b.path + 1) == b.path .. "."
		or string.sub(b.path, 1, #a.path + 1) == a.path .. "."
end

local function findings(items, zones, minTarget)
	local out = {}
	for i, a in items do
		if a.clipped then
			table.insert(out, string.format("TEXTCLIP %s %q", a.path, string.sub(a.text or "", 1, 30)))
		end
		if a.kind == "button" then
			if a.w < minTarget or a.h < minTarget then
				table.insert(out, string.format("SMALL %s %dx%d", a.path, a.w, a.h))
			end
			if zones.jump and hit(a, zones.jump) then
				table.insert(out, "ONJUMP " .. a.path)
			end
			if zones.stick and hit(a, zones.stick) then
				table.insert(out, "INSTICK " .. a.path)
			end
			for j, b in items do
				if not related(a, b) and hit(a, b) then
					if b.kind == "button" and j > i then
						table.insert(out, string.format("OVERLAP %s / %s", a.path, b.path))
					elseif b.kind == "label" and b.text and b.text ~= "" then
						table.insert(
							out,
							string.format("OVERLAP-LABEL %s / %s %q", a.path, b.path, string.sub(b.text, 1, 24))
						)
					end
				end
			end
		end
	end
	return out
end

local function run()
	local UIS = game:GetService("UserInputService")
	local lp = game:GetService("Players").LocalPlayer
	local vp = workspace.CurrentCamera.ViewportSize
	local head = string.format("vp=%.0fx%.0f input=%s", vp.X, vp.Y, tostring(UIS.PreferredInput))
	-- Barrier: read back that the setup took before measuring anything (observation 0046).
	if CONFIG.expectTouch and UIS.PreferredInput ~= Enum.PreferredInput.Touch then
		return "ABORT simulation not active (expected PreferredInput Touch): " .. head
	end
	if CONFIG.expectCharacter and not (lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")) then
		return "ABORT no character yet: " .. head
	end

	local pg = lp:WaitForChild("PlayerGui")
	local function rect(g)
		return { x = g.AbsolutePosition.X, y = g.AbsolutePosition.Y, w = g.AbsoluteSize.X, h = g.AbsoluteSize.Y }
	end
	local tcf = pg:FindFirstChild("TouchGui") and pg.TouchGui:FindFirstChild("TouchControlFrame")
	local jump = tcf and tcf:FindFirstChild("JumpButton")
	local stick = tcf and (tcf:FindFirstChild("DynamicThumbstickFrame") or tcf:FindFirstChild("ThumbstickFrame"))
	local zones = { jump = jump and rect(jump), stick = stick and rect(stick) }

	local function shown(g)
		local o = g
		while o and o:IsA("GuiObject") do
			if not o.Visible then
				return false
			end
			o = o.Parent
		end
		return o ~= nil and o:IsA("LayerCollector") and o.Enabled
	end

	local items = {}
	for _, sg in pg:GetChildren() do
		if sg:IsA("ScreenGui") and sg.Enabled and not CONFIG.skipGuis[sg.Name] then
			for _, g in sg:GetDescendants() do
				if
					g:IsA("GuiObject")
					and shown(g)
					and g.AbsoluteSize.X > 0
					and not g:FindFirstAncestorWhichIsA("BillboardGui")
				then
					local isText = g:IsA("TextLabel") or g:IsA("TextButton")
					local r = rect(g)
					r.path = g:GetFullName()
					r.kind = if g:IsA("GuiButton") then "button" elseif g:IsA("TextLabel") then "label" else "other"
					r.text = if isText then g.Text else nil
					r.clipped = isText and g.Text ~= "" and not g.TextFits
					if r.kind ~= "other" then
						table.insert(items, r)
					end
				end
			end
		end
	end

	local out =
		{ head, string.format("jump=%s stick=%s", zones.jump and "yes" or "none", zones.stick and "yes" or "none") }
	for _, f in findings(items, zones, CONFIG.minTarget) do
		table.insert(out, f)
	end
	for _, r in items do
		table.insert(
			out,
			string.format(
				"%s %s @%.0f,%.0f %.0fx%.0f %q",
				r.kind,
				r.path,
				r.x,
				r.y,
				r.w,
				r.h,
				string.sub(r.text or "", 1, 30)
			)
		)
	end
	return table.concat(out, "\n")
end

local function selftest()
	local function b(path, x, y, w, h)
		return { path = path, kind = "button", text = "", x = x, y = y, w = w, h = h }
	end
	local items = {
		b("G.A", 0, 0, 100, 100),
		b("G.B", 50, 50, 100, 100), -- overlaps A
		b("G.C", 300, 300, 50, 50), -- clear
		b("G.A.Child", 10, 10, 50, 50), -- inside A: not an overlap
		b("G.D", 600, 300, 60, 60), -- on the jump button
		b("G.E", 700, 100, 30, 60), -- SMALL
		{ path = "G.L", kind = "label", text = "Haunt 10", x = 290, y = 290, w = 80, h = 20 }, -- under C
		{ path = "G.T", kind = "label", text = "Too long", x = 900, y = 0, w = 10, h = 10, clipped = true },
	}
	local zones = { jump = { x = 590, y = 290, w = 90, h = 90 }, stick = { x = 0, y = 250, w = 200, h = 200 } }
	local got = table.concat(findings(items, zones, 44), "\n")
	for _, want in { "OVERLAP G.A / G.B", "OVERLAP-LABEL G.C / G.L", "ONJUMP G.D", "SMALL G.E", "TEXTCLIP G.T" } do
		assert(string.find(got, want, 1, true), "missing " .. want .. "\n" .. got)
	end
	for _, bad in { "G.A / G.A.Child", "INSTICK", "OVERLAP G.C" } do
		assert(not string.find(got, bad, 1, true), "false positive " .. bad .. "\n" .. got)
	end
	return "selftest ok\n" .. got
end

if typeof(game) == "Instance" then
	return run()
end
print(selftest())
