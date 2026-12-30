extends Control
## Маленький значок. Сердце и монета рисуются, башни и враги снимаются с тех же моделей, что на поле.

const Look = preload("res://scripts/look.gd")
const Towers = preload("res://scripts/models/tower_models.gd")
const Enemies = preload("res://scripts/models/enemy_models.gd")

static var _studios := {} ## вид -> SubViewport с моделью, снимается один раз

var kind: String


func _init(p_kind: String, side: float) -> void:
	kind = p_kind
	custom_minimum_size = Vector2(side, side)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if kind == "coin" or kind == "heart":
		return
	if not is_instance_valid(_studios.get(kind)):
		_studios[kind] = _make_studio()
		get_tree().root.add_child.call_deferred(_studios[kind])
	var picture := TextureRect.new()
	picture.texture = _studios[kind].get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)


func _make_studio() -> SubViewport:
	var studio := SubViewport.new()
	studio.size = Vector2i(160, 160)
	studio.transparent_bg = true
	studio.own_world_3d = true
	studio.msaa_3d = Viewport.MSAA_4X
	studio.render_target_update_mode = SubViewport.UPDATE_ONCE
	var middle := 0.75
	var span := 2.1
	if Look.TOWER.has(kind):
		var model := Towers.build(kind, 1)
		for part: String in ["base", "top"]:
			var node := MeshInstance3D.new()
			node.mesh = model[part]
			if part == "top":
				node.position.y = model.top_y
				node.rotation.y = -0.6
			studio.add_child(node)
	else:
		var node := MeshInstance3D.new()
		node.mesh = Enemies.build(kind, 1)
		node.rotation.y = -0.9
		studio.add_child(node)
		middle = 0.45
		span = 1.7 if kind == "tank" else 1.4
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = span
	camera.position = Vector3(0, middle + 3.0, 5.0)
	camera.rotation.x = -atan2(3.0, 5.0)
	studio.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	studio.add_child(sun)
	var air := Environment.new()
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("c5d8ea")
	air.ambient_light_energy = 0.7
	camera.environment = air
	return studio


func _draw() -> void:
	var c := size / 2.0
	var u := minf(size.x, size.y) / 2.0
	if kind == "coin":
		draw_circle(c, u * 0.9, Look.COIN.darkened(0.25), true, -1.0, true)
		draw_circle(c, u * 0.65, Look.COIN, true, -1.0, true)
	elif kind == "heart":
		for x in [-0.42, 0.42]:
			draw_circle(c + Vector2(x, -0.25) * u, u * 0.48, Look.HEART, true, -1.0, true)
		draw_colored_polygon([c + Vector2(-0.86, -0.02) * u, c + Vector2(0, -0.3) * u, c + Vector2(0.86, -0.02) * u, c + Vector2(0, 0.9) * u], Look.HEART)
