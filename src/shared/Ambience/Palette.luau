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

-- Golden afternoon: low sun behind warm haze, far hills fade to gold.
local AFTERNOON: Values = {
	clockTime = 16.2,
	brightness = 2.6,
	exposure = 0.1,
	ambient = rgb(118, 100, 78),
	outdoorAmbient = rgb(160, 138, 104),
	atmoDensity = 0.36,
	atmoOffset = 0.05,
	atmoColor = rgb(255, 216, 158),
	atmoDecay = rgb(214, 160, 96),
	atmoGlare = 2.2,
	atmoHaze = 2.4,
	tint = rgb(255, 238, 204),
	saturation = 0.05,
	contrast = 0.12,
	ccBrightness = 0.02,
	bloom = 0.5,
	sunRays = 0.12,
	cloudCover = 0.62,
	cloudDensity = 0.55,
	cloudColor = rgb(255, 232, 196),
	fireflies = 0,
}

-- Warm dusk: sun just under the horizon, deep amber-brown sky.
local DUSK: Values = {
	clockTime = 18.45,
	brightness = 1.1,
	exposure = 0.25,
	ambient = rgb(78, 54, 40),
	outdoorAmbient = rgb(104, 72, 50),
	atmoDensity = 0.42,
	atmoOffset = 0.12,
	atmoColor = rgb(176, 110, 64),
	atmoDecay = rgb(92, 52, 30),
	atmoGlare = 0.6,
	atmoHaze = 1.8,
	tint = rgb(255, 206, 158),
	saturation = 0.12,
	contrast = 0.18,
	ccBrightness = -0.02,
	bloom = 0.8,
	sunRays = 0.2,
	cloudCover = 0.7,
	cloudDensity = 0.6,
	cloudColor = rgb(178, 104, 66),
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

return Palette
