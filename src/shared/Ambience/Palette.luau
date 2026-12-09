--!strict
-- Ambience palette (Mortalis day cycle), used by the client Ambience system: maps a day phase (0 = golden afternoon, 1 = warm dusk) to lighting values.
-- Pure (no services), so it is tested headless in Palette.spec.luau.

local Palette = {}

-- Seconds for one full cycle: afternoon -> dusk -> afternoon.
Palette.PERIOD = 1200

export type Values = {
	clockTime: number,
	brightness: number,
	exposure: number,
	ambient: Color3,
	outdoorAmbient: Color3,
	atmoDensity: number,
	atmoOffset: number,
	atmoColor: Color3,
	atmoDecay: Color3,
	atmoGlare: number,
	atmoHaze: number,
	tint: Color3,
	saturation: number,
	contrast: number,
	ccBrightness: number,
	bloom: number,
	sunRays: number,
	cloudCover: number,
	cloudDensity: number,
	cloudColor: Color3,
	fireflies: number, -- 0..1, share of the full firefly rate
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Fallen-kingdom dusk, start of the cycle: faded gold, hazy, a little desaturated, thin haze (no heavy global fog,
-- the top player complaint in the 2026-12-10 look research). Atmosphere/grade/bloom from lead's tone sheet.
local AFTERNOON: Values = {
	clockTime = 16.0, -- sun about 27 deg up at latitude 0; 16.5 would be 20 deg
	brightness = 2.1,
	exposure = -0.15,
	ambient = rgb(96, 82, 66),
	outdoorAmbient = rgb(128, 112, 88),
	atmoDensity = 0.32,
	atmoOffset = 0.12,
	atmoColor = rgb(214, 196, 166),
	atmoDecay = rgb(150, 110, 90),
	atmoGlare = 0.5,
	atmoHaze = 2.2,
	tint = rgb(255, 245, 235), -- near-neutral grade: a strong orange tint flattened every material into one brown (owner, 2026-12-10)
	saturation = -0.12,
	contrast = 0.08,
	ccBrightness = -0.02,
	bloom = 0.3,
	sunRays = 0.12,
	cloudCover = 0.55,
	cloudDensity = 0.7,
	cloudColor = rgb(250, 226, 190),
	fireflies = 0,
}

-- End of the cycle: the sun sinks toward the horizon, the gold deepens, the haze stays thin.
local DUSK: Values = {
	clockTime = 17.0, -- about 14 deg up
	brightness = 1.5,
	exposure = -0.15, -- was 0.35: with bloom 0.8 it clipped the sunlit plaster and the player to white at dusk (#135)
	ambient = rgb(96, 70, 50),
	outdoorAmbient = rgb(170, 124, 80),
	atmoDensity = 0.34,
	atmoOffset = 0.12,
	atmoColor = rgb(196, 160, 118),
	atmoDecay = rgb(124, 84, 62),
	atmoGlare = 0.4,
	atmoHaze = 2.2,
	tint = rgb(255, 232, 216),
	saturation = -0.14,
	contrast = 0.08,
	ccBrightness = 0,
	bloom = 0.3,
	sunRays = 0.2,
	cloudCover = 0.7,
	cloudDensity = 0.6,
	cloudColor = rgb(140, 86, 56),
	fireflies = 1,
}
Palette.AFTERNOON = AFTERNOON
Palette.DUSK = DUSK

-- Phase from synced server time. Cosine, so the look lingers at both ends.
function Palette.phase(serverTime: number): number
	local t = (serverTime % Palette.PERIOD) / Palette.PERIOD
	return (1 - math.cos(2 * math.pi * t)) / 2
end

local function mix(a: number, b: number, p: number): number
	return a + (b - a) * p
end

function Palette.at(phase: number): Values
	local p = math.clamp(phase, 0, 1)
	local a, b = AFTERNOON, DUSK
	return {
		clockTime = mix(a.clockTime, b.clockTime, p),
		brightness = mix(a.brightness, b.brightness, p),
		exposure = mix(a.exposure, b.exposure, p),
		ambient = a.ambient:Lerp(b.ambient, p),
		outdoorAmbient = a.outdoorAmbient:Lerp(b.outdoorAmbient, p),
		atmoDensity = mix(a.atmoDensity, b.atmoDensity, p),
		atmoOffset = mix(a.atmoOffset, b.atmoOffset, p),
		atmoColor = a.atmoColor:Lerp(b.atmoColor, p),
		atmoDecay = a.atmoDecay:Lerp(b.atmoDecay, p),
		atmoGlare = mix(a.atmoGlare, b.atmoGlare, p),
		atmoHaze = mix(a.atmoHaze, b.atmoHaze, p),
		tint = a.tint:Lerp(b.tint, p),
		saturation = mix(a.saturation, b.saturation, p),
		contrast = mix(a.contrast, b.contrast, p),
		ccBrightness = mix(a.ccBrightness, b.ccBrightness, p),
		bloom = mix(a.bloom, b.bloom, p),
		sunRays = mix(a.sunRays, b.sunRays, p),
		cloudCover = mix(a.cloudCover, b.cloudCover, p),
		cloudDensity = mix(a.cloudDensity, b.cloudDensity, p),
		cloudColor = a.cloudColor:Lerp(b.cloudColor, p),
		-- fireflies come out only in the last part of the evening
		fireflies = math.clamp((p - 0.55) / 0.35, 0, 1),
	}
end

-- A biome is a modifier on top of the day-cycle Values, never a replacement: the cycle keeps running everywhere.
-- `tintMul` multiplies the grade tint, `atmoColor` is mixed into the atmosphere colour (and decay) by `atmoWeight`,
-- the rest are offsets. `fireflies` multiplies the firefly rate.
export type Biome = {
	tintMul: Color3,
	atmoColor: Color3,
	atmoWeight: number, -- 0..1
	densityAdd: number,
	hazeAdd: number,
	saturationAdd: number,
	cloudCoverAdd: number,
	fireflies: number, -- 0..1
	brightnessMul: number?, -- weather only: multiplies Lighting.Brightness (default 1)
	exposureAdd: number?, -- weather only
}

local NEUTRAL: Biome = {
	tintMul = rgb(255, 255, 255),
	atmoColor = rgb(255, 255, 255),
	atmoWeight = 0,
	densityAdd = 0,
	hazeAdd = 0,
	saturationAdd = 0,
	cloudCoverAdd = 0,
	fireflies = 1,
}

Palette.biomes = {
	Heartland = NEUTRAL,
	Desert = {
		tintMul = rgb(255, 240, 212),
		atmoColor = rgb(226, 190, 140),
		atmoWeight = 0.3,
		densityAdd = -0.03,
		hazeAdd = 0.5,
		saturationAdd = 0.03,
		cloudCoverAdd = -0.3,
		fireflies = 0,
	},
	Jungle = {
		tintMul = rgb(228, 246, 226),
		atmoColor = rgb(132, 160, 122),
		atmoWeight = 0.3,
		densityAdd = 0.06,
		hazeAdd = 0.5,
		saturationAdd = 0.03,
		cloudCoverAdd = 0.1,
		fireflies = 1,
	},
	Coast = {
		tintMul = rgb(226, 238, 248),
		atmoColor = rgb(164, 186, 200),
		atmoWeight = 0.35,
		densityAdd = 0.08,
		hazeAdd = 0.9,
		saturationAdd = -0.02,
		cloudCoverAdd = 0.15,
		fireflies = 0.3,
	},
	Peaks = {
		tintMul = rgb(230, 238, 250),
		atmoColor = rgb(196, 208, 224),
		atmoWeight = 0.35,
		densityAdd = 0.0,
		hazeAdd = 0.2,
		saturationAdd = -0.06,
		cloudCoverAdd = 0.2,
		fireflies = 0,
	},
	-- Weather (src/shared/Weather.luau ids) uses the same modifier, applied after the biome at the weather's strength.
	Storm = {
		tintMul = rgb(170, 185, 215),
		atmoColor = rgb(78, 90, 108),
		atmoWeight = 0.75,
		densityAdd = 0.18,
		hazeAdd = 1.5,
		saturationAdd = -0.2,
		cloudCoverAdd = 0.45,
		fireflies = 0,
		brightnessMul = 0.55,
		exposureAdd = -0.2,
	},
	Mist = {
		tintMul = rgb(215, 225, 235),
		atmoColor = rgb(170, 185, 198),
		atmoWeight = 0.85,
		densityAdd = 0.26,
		hazeAdd = 2.5,
		saturationAdd = -0.22,
		cloudCoverAdd = 0.2,
		fireflies = 0.3,
		brightnessMul = 0.8,
	},
	SpiritTide = {
		tintMul = rgb(190, 215, 255),
		atmoColor = rgb(96, 150, 170),
		atmoWeight = 0.6,
		densityAdd = 0.2,
		hazeAdd = 1.2,
		saturationAdd = 0.05,
		cloudCoverAdd = 0.1,
		fireflies = 1,
		brightnessMul = 0.7,
		exposureAdd = 0.1,
	},
} :: { [string]: Biome }

-- Safe areas (SafeZone tag) glow warm gold; the wilds outside go cooler and drabber with a teal accent.
local SAFE_TINT = rgb(255, 238, 205)
local DANGER_TINT = rgb(222, 238, 238)
local DANGER_ATMO = rgb(120, 160, 156)
local DANGER_WEIGHT = 0.3
local DANGER_SATURATION = -0.06

local function mul(a: Color3, b: Color3): Color3
	return Color3.new(a.R * b.R, a.G * b.G, a.B * b.B)
end

--[[
	The day-cycle `base` with `biome` applied at strength `alpha` (0 = base exactly, 1 = the full biome).
	An unknown biome name returns the base. Outputs stay inside the ranges Lighting accepts.
]]
function Palette.blend(base: Values, biomeName: string, alpha: number): Values
	local biome = Palette.biomes[biomeName]
	local a = math.clamp(alpha, 0, 1)
	if biome == nil or a == 0 then
		return base
	end
	local w = biome.atmoWeight * a
	local v = table.clone(base)
	v.tint = base.tint:Lerp(mul(base.tint, biome.tintMul), a)
	v.atmoColor = base.atmoColor:Lerp(biome.atmoColor, w)
	v.atmoDecay = base.atmoDecay:Lerp(biome.atmoColor, w * 0.5)
	v.atmoDensity = math.clamp(base.atmoDensity + biome.densityAdd * a, 0, 1)
	v.atmoHaze = math.max(0, base.atmoHaze + biome.hazeAdd * a)
	v.saturation = math.clamp(base.saturation + biome.saturationAdd * a, -1, 1)
	v.cloudCover = math.clamp(base.cloudCover + biome.cloudCoverAdd * a, 0, 1)
	v.fireflies = base.fireflies * mix(1, biome.fireflies, a)
	v.brightness = base.brightness * mix(1, biome.brightnessMul or 1, a)
	v.exposure = base.exposure + (biome.exposureAdd or 0) * a
	return v
end

--[[
	The look inside or outside a safe area: `safe` 1 = fully inside (warm gold grade, base atmosphere), 0 = fully
	outside (cool grade, teal-leaning atmosphere, a little less colour). Density and haze are never raised.
]]
function Palette.zone(base: Values, safe: number): Values
	local danger = 1 - math.clamp(safe, 0, 1)
	local v = table.clone(base)
	v.tint = mul(base.tint, SAFE_TINT:Lerp(DANGER_TINT, danger))
	v.atmoColor = base.atmoColor:Lerp(DANGER_ATMO, DANGER_WEIGHT * danger)
	v.atmoDecay = base.atmoDecay:Lerp(DANGER_ATMO, DANGER_WEIGHT * danger * 0.5)
	v.saturation = math.clamp(base.saturation + DANGER_SATURATION * danger, -1, 1)
	return v
end

return Palette
