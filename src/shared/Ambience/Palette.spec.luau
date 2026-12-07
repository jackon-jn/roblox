--!strict
-- Checks the ambience palette: phase timing, both ends of the cycle, and when fireflies appear.
local Palette = require(script.Parent.Palette)

local function near(a: number, b: number, msg: string)
	assert(math.abs(a - b) < 1e-6, `{msg}: {a} vs {b}`)
end

return function()
	local P = Palette.PERIOD
	near(Palette.phase(0), 0, "cycle starts in the afternoon")
	near(Palette.phase(P / 2), 1, "half a period is full dusk")
	near(Palette.phase(P), 0, "a full period returns to the afternoon")
	near(Palette.phase(1234.5), Palette.phase(1234.5 + 3 * P), "phase repeats every period")
	assert(Palette.phase(P / 4) > 0.49 and Palette.phase(P / 4) < 0.51, "quarter period is halfway")

	local a, d = Palette.at(0), Palette.at(1)
	near(a.clockTime, Palette.AFTERNOON.clockTime, "phase 0 = afternoon clock")
	near(d.clockTime, Palette.DUSK.clockTime, "phase 1 = dusk clock")
	near(Palette.at(-5).clockTime, a.clockTime, "phase is clamped below")
	near(Palette.at(7).clockTime, d.clockTime, "phase is clamped above")
	assert(d.brightness < a.brightness, "dusk is darker")

	near(a.fireflies, 0, "no fireflies in the afternoon")
	near(Palette.at(0.5).fireflies, 0, "no fireflies halfway")
	near(d.fireflies, 1, "full fireflies at dusk")

	local last = -1
	for i = 0, 20 do
		local c = Palette.at(i / 20).clockTime
		assert(c >= last, "clock moves one way from afternoon to dusk")
		last = c
	end
end
