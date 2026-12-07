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

-- Golden afternoon: low sun behind warm haze, far hills fade to gold (tuned against the user's screenshots).
local AFTERNOON: Values = {
	clockTime = 16.9,
	brightness = 2.1,
	exposure = -0.15,
	ambient = rgb(96, 82, 66),
	outdoorAmbient = rgb(128, 112, 88),
	atmoDensity = 0.4,
	atmoOffset = 0.22,
	atmoColor = rgb(236, 196, 140),
	atmoDecay = rgb(190, 132, 74),
	atmoGlare = 1.6,
	atmoHaze = 2.1,
	tint = rgb(255, 232, 196),
	saturation = -0.02,
	contrast = 0.2,
	ccBrightness = -0.02,
	bloom = 0.5,
	sunRays = 0.12,
	cloudCover = 0.55,
	cloudDensity = 0.7,
	cloudColor = rgb(250, 226, 190),
	fireflies = 0,
}

-- Warm dusk: sun just under the horizon, deep amber-brown sky.
local DUSK: Values = {
	clockTime = 18.25,
	brightness = 1.3,
	exposure = 0.35,
	ambient = rgb(96, 70, 50),
	outdoorAmbient = rgb(170, 124, 80),
	atmoDensity = 0.4,
	atmoOffset = 0.15,
	atmoColor = rgb(176, 112, 66),
	atmoDecay = rgb(88, 50, 30),
	atmoGlare = 0.6,
	atmoHaze = 1.5,
	tint = rgb(255, 220, 180),
	saturation = -0.08,
	contrast = 0.2,
	ccBrightness = 0,
	bloom = 0.8,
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

return Palette
