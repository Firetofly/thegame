extends Control
## Маленький значок. Сердце и монета рисуются, башни и враги снимаются с тех же моделей, что на поле.

const Look = preload("res://scripts/look.gd")
const Towers = preload("res://scripts/models/tower_models.gd")
const Enemies = preload("res://scripts/models/enemy_models.gd")
const Crew = preload("res://scripts/models/crew_models.gd")
const Rig = preload("res://scripts/models/rig.gd")
const Crowd = preload("res://scripts/crowd.gd")
const World = preload("res://scripts/models/world_models.gd")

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
		var node := MeshInstance3D.new()
		node.mesh = model.base
		studio.add_child(node)
		var crew := Crew.get_model(kind, 1)
		_pose(studio, crew.mesh, crew.rig, crew.rig.at("fire", 1.0), Transform3D(Basis(Vector3.UP, -0.6), Vector3(0, model.top_y, 0)))
	else:
		var rig := Enemies.rig(kind)
		_pose(studio, Enemies.build(kind, 1), rig, rig.at("walk", 0.55), Transform3D(Basis(Vector3.UP, -0.9), Vector3.ZERO))
		middle = 0.75 if kind == "walker" else 0.55
		span = 2.2 if kind == "walker" else 1.5
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = span
	camera.position = Vector3(0, middle + 3.0, 5.0)
	camera.rotation.x = -atan2(3.0, 5.0)
	studio.add_child(camera)
	studio.add_child(World.sun(false))
	camera.environment = World.air()
	camera.environment.ambient_light_energy = 0.9
	return studio


func _pose(studio: SubViewport, mesh: Mesh, rig: Rig, row: float, where: Transform3D) -> void:
	var crowd := Crowd.new(mesh, 1, false, true)
	crowd.material_override = rig.material
	crowd.begin()
	crowd.put(where, Rig.data(0.0, 0.0, row))
	crowd.end()
	studio.add_child(crowd)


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
