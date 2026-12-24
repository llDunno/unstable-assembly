class_name UndeadLook
extends RefCounted
## Materials of the undead: the human skin shader with the undead skin map (tired eyes, livid mottling, pale lips) and dull eyes.
## The tone is a colour passed in by the outfit (`skin_tone`), so each kind and variant can have its own greyish skin.
const DIR := "res://assets/humans/tex/"
static var _cache := {}
static var _eyes: ShaderMaterial

static func skin(sex: String, tone: Color, plain: float) -> ShaderMaterial:
	var key := "uskin|%s|%s|%d" % [sex, tone.to_html(false), int(roundf(plain * 8.0))]
	if _cache.has(key): return _cache[key]
	var m := HumanLook.skin(sex, tone, plain).duplicate() as ShaderMaterial
	m.set_shader_parameter("detail", load(DIR + "skin_undead_%s_detail.png" % sex))
	m.set_shader_parameter("normal_strength", lerpf(0.8, 0.4, plain))
	m.resource_name = "undead_skin"
	_cache[key] = m
	return m

static func eyes() -> ShaderMaterial:
	if _eyes == null:
		_eyes = HumanLook.eyes(Color(0.62, 0.58, 0.3)).duplicate() as ShaderMaterial
		_eyes.set_shader_parameter("albedo_tex", load(DIR + "eye_undead.png"))
		_eyes.resource_name = "undead_eyes"
	return _eyes
