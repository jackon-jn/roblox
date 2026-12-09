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

	-- zones: inside a safe area is warmer than outside, and the fog never thickens
	for i = 0, 4 do
		local base = Palette.at(i / 4)
		local inside, outside = Palette.zone(base, 1), Palette.zone(base, 0)
		assert(
			inside.atmoColor == base.atmoColor and inside.saturation == base.saturation,
			"inside keeps the base look"
		)
		assert(inside.tint.B < outside.tint.B and inside.tint.R > outside.tint.R, "inside is warmer than outside")
		assert(outside.saturation < base.saturation, "outside is a little drabber")
		assert(outside.atmoDensity == base.atmoDensity and outside.atmoHaze == base.atmoHaze, "zone never adds fog")
		assert(outside.clockTime == base.clockTime and Palette.zone(base, -3).tint == outside.tint, "clamped")
	end

	-- the baseline stays thin: no weather state or biome pushes the atmosphere past a heavy fog
	for i = 0, 4 do
		for name in Palette.biomes do
			assert(Palette.blend(Palette.at(i / 4), name, 1).atmoDensity <= 0.65, `{name} density stays readable`)
		end
	end

	-- biomes: alpha 0 is the base exactly; every blended field stays in range
	for i = 0, 4 do
		local base = Palette.at(i / 4)
		assert(Palette.blend(base, "Heartland", 1).tint == base.tint, "Heartland changes nothing")
		assert(Palette.blend(base, "Nowhere", 1) == base, "unknown biome returns the base")
		for name in Palette.biomes do
			local same = Palette.blend(base, name, 0)
			assert(same.tint == base.tint and same.atmoDensity == base.atmoDensity, `{name} alpha 0 is the base`)
			assert(same.saturation == base.saturation and same.fireflies == base.fireflies, `{name} alpha 0`)
			for _, alpha in { 0.5, 1, 2 } do
				local v = Palette.blend(base, name, alpha)
				assert(v.atmoDensity >= 0 and v.atmoDensity <= 1, `{name} density in range`)
				assert(v.atmoHaze >= 0, `{name} haze in range`)
				assert(v.saturation >= -1 and v.saturation <= 1, `{name} saturation in range`)
				assert(v.cloudCover >= 0 and v.cloudCover <= 1, `{name} clouds in range`)
				assert(v.fireflies >= 0 and v.fireflies <= 1, `{name} fireflies in range`)
				assert(v.clockTime == base.clockTime, `{name} keeps the day cycle clock`)
			end
		end
	end
end
