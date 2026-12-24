class_name LightLook
extends RefCounted
## THE lighting rule, in one place (docs/DESIGN.md "One light"). Five named looks hold every value of sun, sky, ambient, fog, shadow and
## exposure. A map's `sky()` names one look and may only say where the sun stands (azimuth, and elevation inside the look's range), how cloudy
## and misty it is, how far the haze reaches, and what the land looks like (style, far colours, sea, hills ...). It cannot change the light:
## `of()` drops every locked key a map passes (the test pl1l_looks.gd lists them). Day clock and the Deadlands cycle work on top of the result.
##   clear_day      the default, nearly every map        sun about 50 degrees up, white light, blue sky, soft ambient
##   overcast       bright overcast, no hard shadows     the Switchyard in the mist
##   dusk           the ONE dusk: Farmstead              Last Stand's horde arrives at dusk; the sun is low and warm, the sky stays bright
##   night          the nights: Arcade Plaza, Heist by night   pixel screens and neon only read in the dark (Arcade, sandbox only); Vault Row by night is lit by its lamps and cores (wave 8)
##   evening        Whisper Hall, the one evening: a listening room lit by its own warm lamps; the sun is low and dim, the ambient stays high enough to read a build
##   indoor         roofed rooms (Bunker, halls)         the same daylight outside the windows, more ambient inside so walls read without the sun
const NAMES: Array[String] = ["clear_day", "overcast", "dusk", "night", "indoor", "evening"]
## Maps may set these light keys themselves; everything else a look owns (see LOCKED).
const FREE := ["sun_deg", "cloud", "mist", "fog_begin", "fog_end", "fog_curve", "volumetric"]
## Elevation of the sun in degrees above the horizon that a map may pick for each look (the first number is the lowest).
const ELEVATION := {"clear_day": [38.0, 62.0], "overcast": [45.0, 70.0], "dusk": [8.0, 16.0], "night": [25.0, 55.0], "indoor": [38.0, 62.0], "evening": [10.0, 24.0]}

## Everything every look shares. `style` .. `sun_size` are the land's and the sun disc's, not light. `block_cap`: the block shader's daylight cap (no blown white, no pure black); the night look has none.
const COMMON := {
	"style": "grass", "sun_size": 0.011, "white": 6.0, "contrast": 1.05, "mist": 0.0, "fog_begin": 260.0, "fog_end": 3600.0, "fog_curve": 1.25,
	"volumetric": 0.0009, "cloud": 0.32, "glow": 0.8, "shadow_blur": 1.2, "shadow_far": 160.0, "block_cap": true,
}
const CLEAR_DAY := {
	"top": Color(0.2, 0.42, 0.82), "horizon": Color(0.78, 0.86, 0.94), "sun_color": Color(1.0, 0.97, 0.9), "sun_deg": Vector3(-52, 32, 0), "energy": 3.0,
	"ambient": Color(0.68, 0.64, 0.6), "ambient_energy": 0.62, "exposure": 1.0, "saturation": 0.96,
	"cloud_light": Color(1.0, 0.98, 0.95), "cloud_shade": Color(0.62, 0.68, 0.78), "fog": Color(0.78, 0.85, 0.92), "shadow_opacity": 1.0,
}
const OVERCAST := {
	"top": Color(0.5, 0.6, 0.76), "horizon": Color(0.84, 0.87, 0.91), "sun_color": Color(1.0, 0.98, 0.95), "sun_deg": Vector3(-56, 32, 0), "energy": 2.0,
	"ambient": Color(0.74, 0.74, 0.74), "ambient_energy": 0.9, "exposure": 1.05, "saturation": 0.9, "cloud": 0.85,
	"cloud_light": Color(0.94, 0.95, 0.97), "cloud_shade": Color(0.64, 0.68, 0.75), "fog": Color(0.8, 0.83, 0.87), "shadow_opacity": 0.8,
}
const DUSK := {
	"top": Color(0.2, 0.34, 0.66), "horizon": Color(0.98, 0.72, 0.52), "sun_color": Color(1.0, 0.72, 0.46), "sun_deg": Vector3(-12, 32, 0), "energy": 2.8,
	"ambient": Color(0.66, 0.6, 0.66), "ambient_energy": 0.9, "exposure": 1.1, "saturation": 1.0, "cloud": 0.5,
	"cloud_light": Color(1.0, 0.76, 0.6), "cloud_shade": Color(0.46, 0.44, 0.6), "fog": Color(0.86, 0.66, 0.54), "shadow_opacity": 0.9,
}
const NIGHT := {
	"top": Color(0.05, 0.09, 0.24), "horizon": Color(0.24, 0.28, 0.48), "sun_color": Color(0.66, 0.76, 1.0), "sun_deg": Vector3(-40, 32, 0), "energy": 1.4,
	"ambient": Color(0.52, 0.6, 0.86), "ambient_energy": 1.2, "exposure": 1.3, "saturation": 1.04, "cloud": 0.35, "glow": 1.1, "block_cap": false,
	"cloud_light": Color(0.38, 0.44, 0.66), "cloud_shade": Color(0.1, 0.12, 0.24), "fog": Color(0.16, 0.2, 0.34), "shadow_opacity": 0.75,
}
const INDOOR := {
	"top": Color(0.2, 0.42, 0.82), "horizon": Color(0.78, 0.86, 0.94), "sun_color": Color(1.0, 0.97, 0.9), "sun_deg": Vector3(-52, 32, 0), "energy": 2.6,
	"ambient": Color(0.74, 0.7, 0.66), "ambient_energy": 1.0, "exposure": 1.05, "saturation": 0.96,
	"cloud_light": Color(1.0, 0.98, 0.95), "cloud_shade": Color(0.62, 0.68, 0.78), "fog": Color(0.78, 0.85, 0.92), "shadow_opacity": 0.85,
}
const EVENING := {
	"top": Color(0.13, 0.17, 0.34), "horizon": Color(0.6, 0.42, 0.42), "sun_color": Color(1.0, 0.66, 0.42), "sun_deg": Vector3(-16, 32, 0), "energy": 1.5,
	"ambient": Color(0.62, 0.56, 0.62), "ambient_energy": 0.78, "exposure": 1.0, "saturation": 1.0, "cloud": 0.4,
	"cloud_light": Color(0.88, 0.62, 0.52), "cloud_shade": Color(0.3, 0.28, 0.44), "fog": Color(0.42, 0.34, 0.4), "shadow_opacity": 0.85,
}
## A roofed map whose lamps are off (Last Stand "Keep The Lights On") keeps this share of the look's ambient: walls and people stay readable, but dark is dark.
const DEAD_AMBIENT := 0.3
const _LOOKS := {"clear_day": CLEAR_DAY, "overcast": OVERCAST, "dusk": DUSK, "night": NIGHT, "indoor": INDOOR, "evening": EVENING}

## Keys a look fixes and a map cannot change: everything of the light that is not in FREE.
static func locked() -> Array:
	var out := []
	for k: String in CLEAR_DAY: if k not in FREE: out.append(k)
	for k: String in ["white", "contrast", "glow", "shadow_blur", "shadow_far", "block_cap"]: out.append(k)
	return out

## The full mood of a map: the look `name` with the map's own sun azimuth, clouds, haze and land. Keys of `tweak` that the look locks are dropped
## (push_warning, so a map that tries is found by the test and in the log); `sun_deg` keeps the azimuth and has its elevation brought into range.
static func of(name: String, tweak := {}) -> Dictionary:
	var look: Dictionary = _LOOKS.get(name, CLEAR_DAY)
	var m: Dictionary = COMMON.merged(look, true)
	var lk := locked()
	for k: String in tweak:
		if k in lk and not (k == "sun_deg"):
			push_warning("LightLook: map tries to change '%s' of the %s look; the look keeps it" % [k, name]); continue
		m[k] = tweak[k]
	var sd: Vector3 = m.sun_deg
	var rng: Array = ELEVATION.get(name, ELEVATION.clear_day)
	m["sun_deg"] = Vector3(-clampf(-sd.x, rng[0], rng[1]), sd.y, 0.0)
	m["look"] = name
	return m

## Elevation (degrees above the horizon) of a mood's sun.
static func elevation(m: Dictionary) -> float: return -(m.sun_deg as Vector3).x
