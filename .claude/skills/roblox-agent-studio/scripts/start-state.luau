--!nocheck
-- Start-state barrier for playtests: ONE chunk for execute_luau on the Client data model, run first in
-- every playtest script after start_stop_play. Returns "START k=v ..." when the state matches EXPECT,
-- or "ABORT <reasons> | k=v ..." when it does not. Do not measure after an ABORT.
-- Selftest on fixtures: `lune run start-state.luau`.

-- Edit per test; leave a field nil to skip it.
local EXPECT = {
	character = true, -- a character with HumanoidRootPart exists (the run is in play, not on a start page)
	touch = nil, -- true under the Device Simulator on a phone (PreferredInput Touch); false on desktop
	minViewportWidth = nil, -- e.g. 600 when a desktop viewport is wrong
	maxViewportWidth = nil, -- e.g. 900 when a phone viewport is expected
	phase = nil, -- expected value of PHASE_ATTR, e.g. "Hub"
	minY = nil, -- character must be above this (e.g. 0 catches "started on the floor/under the map")
}
local PHASE_ATTR = { path = "ReplicatedStorage", attr = "Phase" } -- instance holding the phase attribute, if any

-- Pure core: state = { character, pos = {x,y,z}, input, vpx, vpy, phase }.
local function check(state, expect)
	local bad = {}
	if expect.character and not state.character then
		table.insert(bad, "no character")
	end
	if expect.touch ~= nil and (state.input == "Touch") ~= expect.touch then
		table.insert(bad, "input=" .. tostring(state.input))
	end
	if expect.minViewportWidth and state.vpx < expect.minViewportWidth then
		table.insert(bad, "viewport too narrow " .. state.vpx)
	end
	if expect.maxViewportWidth and state.vpx > expect.maxViewportWidth then
		table.insert(bad, "viewport too wide " .. state.vpx)
	end
	if expect.phase and state.phase ~= expect.phase then
		table.insert(bad, "phase=" .. tostring(state.phase))
	end
	if expect.minY and (not state.pos or state.pos[2] < expect.minY) then
		table.insert(bad, "position too low")
	end
	local pos = state.pos and string.format("%.0f,%.0f,%.0f", state.pos[1], state.pos[2], state.pos[3]) or "none"
	local line = string.format(
		"phase=%s pos=%s vp=%dx%d input=%s",
		tostring(state.phase),
		pos,
		state.vpx,
		state.vpy,
		tostring(state.input)
	)
	if #bad > 0 then
		return "ABORT " .. table.concat(bad, "; ") .. " | " .. line
	end
	return "START " .. line
end

local function run()
	local lp = game:GetService("Players").LocalPlayer
	local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local vp = workspace.CurrentCamera.ViewportSize
	local holder = game
	for part in string.gmatch(PHASE_ATTR.path, "[^%.]+") do
		holder = holder and holder:FindFirstChild(part)
	end
	return check({
		character = root ~= nil,
		pos = root and { root.Position.X, root.Position.Y, root.Position.Z },
		input = tostring(game:GetService("UserInputService").PreferredInput):gsub("Enum.PreferredInput.", ""),
		vpx = vp.X,
		vpy = vp.Y,
		phase = holder and holder:GetAttribute(PHASE_ATTR.attr),
	}, EXPECT)
end

local function selftest()
	local desktop =
		{ character = true, pos = { 0, 5, 0 }, input = "KeyboardAndMouse", vpx = 850, vpy = 685, phase = "Hub" }
	local ok = check(desktop, { character = true, touch = false, phase = "Hub", minY = 0 })
	assert(string.sub(ok, 1, 5) == "START", ok)
	local wrongScreen = check(desktop, { character = true, touch = true, maxViewportWidth = 900 })
	assert(string.find(wrongScreen, "ABORT input=KeyboardAndMouse", 1, true), wrongScreen) -- 0046 instance 1
	local floor = check(
		{ character = true, pos = { 0, -20, 0 }, input = "Touch", vpx = 685, vpy = 338, phase = "Floor" },
		{ phase = "Hub", minY = 0 }
	)
	assert(string.find(floor, "phase=Floor", 1, true) and string.find(floor, "position too low", 1, true), floor) -- 0046 instance 2
	assert(
		string.find(
			check({ character = false, input = "Touch", vpx = 1, vpy = 1 }, { character = true }),
			"no character",
			1,
			true
		)
	)
	return "selftest ok"
end

if typeof(game) == "Instance" then
	return run()
end
print(selftest())
