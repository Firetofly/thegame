extends Node3D
## GPU particles: каждую частицу двигает видеокарта, процессор только говорит, где и когда их выпустить.

const Look = preload("res://scripts/look.gd")
const Shape = preload("res://scripts/models/shape.gd")
const POOL := 20 ## вспышек осколков одновременно

var speed := 1.0: ## 0 на паузе, 2 при ускорении
	set(value):
		speed = value
		for item in _all:
			item.speed_scale = value
var rich := true: ## дождь и искры в воздухе, отключаются на простой графике
	set(value):
		rich = value
		for item in _ambient:
			item.visible = value
var _all: Array[GPUParticles3D] = []
var _ambient: Array[GPUParticles3D] = []
var _pool: Array[GPUParticles3D] = []
var _next := 0


func _init(area: AABB, vents: Array[Vector3]) -> void:
	for i in POOL:
		_pool.append(_make_burst())
	_ambient.append(_make_rain(area))
	_ambient.append(_make_motes(area))
	for at in vents:
		_make_stream(at)


## Осколки разлетаются из точки.
func burst(at: Vector3, color: Color, many: bool) -> void:
	var item := _pool[_next]
	_next = (_next + 1) % POOL
	item.position = at
	item.process_material.color = color
	item.amount_ratio = 1.0 if many else 0.45
	item.restart()


func clear() -> void:
	for item in _pool:
		item.emitting = false


func _add(amount: int, life: float, mesh: Mesh, rule: ParticleProcessMaterial, bounds: AABB) -> GPUParticles3D:
	var item := GPUParticles3D.new()
	item.amount = amount
	item.lifetime = life
	item.draw_pass_1 = mesh
	item.process_material = rule
	item.visibility_aabb = bounds
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	_all.append(item)
	return item


func _make_burst() -> GPUParticles3D:
	var bit := Shape.new(2)
	bit.surface = Shape.SKIN
	bit.ball(Vector3.ONE * 0.5, Color.WHITE, 0, 0.2)
	var rule := ParticleProcessMaterial.new()
	rule.direction = Vector3.UP
	rule.spread = 55.0
	rule.initial_velocity_min = 2.0
	rule.initial_velocity_max = 5.0
	rule.gravity = Vector3(0, -13, 0)
	rule.angular_velocity_min = -400.0
	rule.angular_velocity_max = 400.0
	rule.scale_min = 0.12
	rule.scale_max = 0.32
	rule.scale_curve = _curve([1.0, 0.9, 0.0])
	var item := _add(28, 0.65, bit.mesh(), rule, AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8)))
	item.one_shot = true
	item.explosiveness = 0.95
	item.emitting = false
	return item


func _make_rain(area: AABB) -> GPUParticles3D:
	var drop := BoxMesh.new()
	drop.size = Vector3(0.012, 0.55, 0.012)
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skin.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	skin.albedo_color = Color(0.5, 0.62, 0.95, 0.2)
	skin.render_priority = 2
	drop.material = skin
	var rule := ParticleProcessMaterial.new()
	rule.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rule.emission_box_extents = Vector3(area.size.x / 2.0 + 3.0, 1.0, area.size.z / 2.0 + 3.0)
	rule.emission_shape_offset = Vector3(area.get_center().x, 13.0, area.get_center().z)
	rule.direction = Vector3(-0.05, -1, 0)
	rule.spread = 0.5
	rule.initial_velocity_min = 13.0
	rule.initial_velocity_max = 16.0
	rule.gravity = Vector3.ZERO
	return _begin(_add(1100, 1.0, drop, rule, area.grow(14.0)))


func _make_motes(area: AABB) -> GPUParticles3D:
	var rule := _drift(area)
	rule.direction = Vector3(1, 0.3, 0)
	rule.initial_velocity_min = 0.1
	rule.initial_velocity_max = 0.35
	rule.gravity = Vector3.ZERO
	rule.color = Color(0.35, 0.95, 1.0, 0.55)
	return _begin(_add(140, 7.0, _glow_quad(0.08), rule, area.grow(4.0)))


## Поток данных, который поднимается над сервером.
func _make_stream(at: Vector3) -> void:
	var rule := ParticleProcessMaterial.new()
	rule.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	rule.emission_sphere_radius = 0.3
	rule.direction = Vector3.UP
	rule.spread = 14.0
	rule.initial_velocity_min = 0.5
	rule.initial_velocity_max = 1.1
	rule.gravity = Vector3(0.25, 0.7, 0)
	rule.scale_curve = _curve([0.6, 1.0, 0.0])
	var tones := Gradient.new()
	tones.colors = PackedColorArray([Color(0.5, 1.0, 0.95, 0.8), Color(0.1, 0.7, 0.9, 0.6), Color(0.4, 0.1, 0.8, 0.0)])
	tones.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	var ramp := GradientTexture1D.new()
	ramp.gradient = tones
	rule.color_ramp = ramp
	_begin(_add(40, 1.4, _glow_quad(0.16), rule, AABB(Vector3(-1, -1, -1), Vector3(2, 4, 2)))).position = at


func _begin(item: GPUParticles3D) -> GPUParticles3D:
	item.preprocess = item.lifetime
	return item


## Частицы по всему полю, плавно появляются и гаснут.
func _drift(area: AABB) -> ParticleProcessMaterial:
	var rule := ParticleProcessMaterial.new()
	rule.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rule.emission_box_extents = area.size / 2.0
	rule.emission_shape_offset = area.get_center()
	rule.spread = 40.0
	rule.scale_min = 0.7
	rule.scale_max = 1.3
	rule.scale_curve = _curve([0.0, 1.0, 1.0, 0.0])
	return rule


func _curve(values: Array) -> CurveTexture:
	var curve := Curve.new()
	for i in values.size():
		curve.add_point(Vector2(float(i) / (values.size() - 1), values[i]))
	var result := CurveTexture.new()
	result.curve = curve
	return result


## Мягкое светящееся пятнышко, всегда повёрнутое к камере.
func _glow_quad(side: float) -> QuadMesh:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var spot := GradientTexture2D.new()
	spot.gradient = fade
	spot.width = 32
	spot.height = 32
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skin.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	skin.vertex_color_use_as_albedo = true
	skin.albedo_texture = spot
	skin.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	skin.billboard_keep_scale = true
	skin.render_priority = 2
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * side
	quad.material = skin
	return quad
