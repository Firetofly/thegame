extends Node3D
## Показывает бой в объёме: ставит модели туда, где они находятся по правилам. На правила не влияет.
## Правила считают в точках плоскости, поле боя переводит их в метры: 40 точек = 1 метр.

const Battle = preload("res://scripts/battle.gd")
const Look = preload("res://scripts/look.gd")
const Shape = preload("res://scripts/models/shape.gd")
const Towers = preload("res://scripts/models/tower_models.gd")
const Enemies = preload("res://scripts/models/enemy_models.gd")
const World = preload("res://scripts/models/world_models.gd")
const SCALE := 1.0 / 40.0
const AREA := Rect2(-14, -16, 60, 42)
const SLOT_REACH := 0.95

var battle: Battle
var hovered_slot := -1
var selected_slot := -1
var preview_kind := ""
var _time := 0.0
var _shake := 0.0
var _camera: Camera3D
var _camera_home: Vector3
var _castle: Node3D
var _flag: MeshInstance3D
var _range: MeshInstance3D
var _slot_nodes: Array[MeshInstance3D] = []
var _slot_meshes: Array[Mesh] = []
var _tower_nodes := {} ## площадка -> { node, top, kind, level, age, recoil, spin }
var _enemy_nodes := {} ## Enemy -> MeshInstance3D
var _enemy_meshes := {} ## вид -> варианты моделей
var _shot_nodes := {} ## Shot -> { node, start }
var _shot_meshes := {}
var _pieces: Array[Dictionary] = [] ## осколки и вспышки
var _popups: Array[Dictionary] = [] ## надписи «+7»
var _bits := {} ## цвет -> сетка осколка
var _ice: StandardMaterial3D
var _spawned := 0
var _overlay: Node2D


func setup(p_battle: Battle) -> void:
	battle = p_battle
	if _camera == null:
		_make_world()
	for group: Dictionary in [_enemy_nodes, _shot_nodes, _tower_nodes]:
		for item: Variant in group.values():
			(item.node if item is Dictionary else item).queue_free()
		group.clear()
	for piece in _pieces:
		piece.node.queue_free()
	_pieces.clear()
	_popups.clear()
	_shake = 0.0
	hovered_slot = -1
	selected_slot = -1
	preview_kind = ""
	battle.enemy_died.connect(_on_enemy_died)
	battle.enemy_leaked.connect(func() -> void: _shake = 0.35)
	battle.shot_landed.connect(_on_shot_landed)
	battle.tower_fired.connect(func(slot: int) -> void:
		if _tower_nodes.has(slot):
			_tower_nodes[slot].recoil = 1.0)


# --- Перевод координат ---

func to_world(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x * SCALE, y, p.y * SCALE)


## Точка экрана над площадкой, у которой открывается окошко.
func screen_of(slot: int) -> Vector2:
	return _camera.unproject_position(to_world(battle.slots[slot], 0.2))


func slot_at(point: Vector2) -> int:
	var origin := _camera.project_ray_origin(point)
	var ray := _camera.project_ray_normal(point)
	for y: float in [0.9, 0.15]:
		var hit := origin + ray * ((y - origin.y) / ray.y)
		for i in battle.slots.size():
			if y > 0.5 and not battle.towers.has(i):
				continue
			if Vector2(hit.x, hit.z).distance_to(battle.slots[i] * SCALE) <= SLOT_REACH:
				return i
	return -1


# --- Каждый кадр ---

## Время боя: на паузе не вызывается.
func advance(dt: float) -> void:
	_time += dt
	_shake = maxf(0.0, _shake - dt)
	_camera.position = _camera_home + Vector3(sin(_time * 71.0), cos(_time * 57.0), 0) * _shake * 0.4
	_flag.rotation.y = 0.35 + sin(_time * 3.0) * 0.3
	for slot: int in _tower_nodes:
		_tower_nodes[slot].recoil = maxf(0.0, _tower_nodes[slot].recoil - dt * 6.0)
	for piece: Dictionary in _pieces.duplicate():
		piece.age += dt
		var t: float = piece.age / piece.life
		if t >= 1.0:
			piece.node.queue_free()
			_pieces.erase(piece)
		elif piece.has("radius"):
			piece.node.scale = Vector3(1, 0.55, 1) * piece.radius * (0.35 + 0.65 * sqrt(t))
			piece.material.albedo_color.a = 0.55 * (1.0 - t)
		else:
			piece.speed.y -= 14.0 * dt
			piece.node.position += piece.speed * dt
			if piece.node.position.y < 0.1:
				piece.node.position.y = 0.1
				piece.speed *= 0.4
			piece.node.rotation += Vector3(5, 3, 4) * dt
			piece.node.scale = Vector3.ONE * piece.size * (1.0 - t * t)
	for popup: Dictionary in _popups.duplicate():
		popup.age += dt
		if popup.age > 0.8:
			_popups.erase(popup)


func _process(dt: float) -> void:
	if battle == null:
		return
	_show_slots()
	_show_towers(dt)
	_show_enemies()
	_show_shots()
	_show_range()
	_overlay.queue_redraw()


func _show_slots() -> void:
	for i in _slot_nodes.size():
		_slot_nodes[i].visible = not battle.towers.has(i)
		_slot_nodes[i].mesh = _slot_meshes[1 if i == hovered_slot or i == selected_slot else 0]


func _show_towers(dt: float) -> void:
	for slot: int in _tower_nodes.keys():
		if not battle.towers.has(slot):
			_burst(_tower_nodes[slot].node.position + Vector3.UP * 0.5, Look.STONE, 8)
			_tower_nodes[slot].node.queue_free()
			_tower_nodes.erase(slot)
	for slot: int in battle.towers:
		var tower: Battle.Tower = battle.towers[slot]
		if not _tower_nodes.has(slot) or _tower_nodes[slot].level != tower.level:
			_make_tower(slot, tower)
		var item: Dictionary = _tower_nodes[slot]
		# Новая постройка вырастает с небольшим отскоком
		item.age = minf(item.age + dt * 3.0, 1.0)
		var k: float = item.age - 1.0
		var grow := 1.0 + 2.7 * k * k * k + 1.7 * k * k
		item.node.scale = Vector3(1, maxf(grow, 0.05), 1)
		if item.spin:
			item.top.rotation.y = _time * 1.2
			item.top.position.y = item.top_y + sin(_time * 2.0 + slot) * 0.06
			item.top.scale = Vector3.ONE * (1.0 + item.recoil * 0.25)
		else:
			item.top.rotation.y = lerp_angle(item.top.rotation.y, -tower.aim.angle(), minf(1.0, dt * 14.0))
			item.top.position = Vector3(0, item.top_y, 0) - item.top.basis.x * item.recoil * (0.18 if tower.kind == "cannon" else 0.07)


func _make_tower(slot: int, tower: Battle.Tower) -> void:
	var aim := -tower.aim.angle()
	if _tower_nodes.has(slot):
		aim = _tower_nodes[slot].top.rotation.y
		_tower_nodes[slot].node.queue_free()
	var model := Towers.build(tower.kind, tower.level)
	var node := Node3D.new()
	node.position = to_world(tower.pos)
	add_child(node)
	_instance(model.base, node)
	var top := _instance(model.top, node)
	top.position.y = model.top_y
	top.rotation.y = aim
	_tower_nodes[slot] = { "node": node, "top": top, "top_y": model.top_y, "spin": model.spin,
		"level": tower.level, "age": 0.0 if tower.level == 1 else 0.45, "recoil": 0.0 }
	_burst(node.position + Vector3.UP * 0.3, Look.PAPER, 8)


func _show_enemies() -> void:
	for enemy: Battle.Enemy in _enemy_nodes.keys():
		if enemy not in battle.enemies:
			if enemy.health <= 0.0:
				_burst(_enemy_nodes[enemy].position + Vector3.UP * 0.4, Look.ENEMY[enemy.kind], 10 if enemy.kind != "tank" else 18)
			_enemy_nodes[enemy].queue_free()
			_enemy_nodes.erase(enemy)
	for enemy in battle.enemies:
		if not _enemy_nodes.has(enemy):
			var models: Array = _enemy_meshes[enemy.kind]
			_enemy_nodes[enemy] = _instance(models[_spawned % models.size()], self)
			_spawned += 1
		var node: MeshInstance3D = _enemy_nodes[enemy]
		var ahead := battle.road.sample_baked(enemy.distance + 6.0) - battle.road.sample_baked(enemy.distance - 6.0)
		var stride := enemy.distance * (0.1 if enemy.kind != "tank" else 0.07)
		var hop := absf(sin(stride))
		node.position = to_world(enemy.pos, 0.07 + hop * (0.16 if enemy.kind != "tank" else 0.04))
		node.rotation = Vector3(sin(stride) * 0.08, -ahead.angle(), 0)
		node.scale = Vector3(1.0 - hop * 0.04, 1.0 + hop * 0.08, 1.0 - hop * 0.04)
		node.material_overlay = _ice if enemy.slow_left > 0.0 else null


func _show_shots() -> void:
	for shot: Battle.Shot in _shot_nodes.keys():
		if shot not in battle.shots:
			_shot_nodes[shot].node.queue_free()
			_shot_nodes.erase(shot)
	for shot in battle.shots:
		if not _shot_nodes.has(shot):
			_shot_nodes[shot] = { "node": _instance(_shot_meshes[shot.kind], self), "start": shot.pos }
		var item: Dictionary = _shot_nodes[shot]
		var total: float = item.start.distance_to(shot.point)
		var t := clampf(item.start.distance_to(shot.pos) / maxf(total, 1.0), 0.0, 1.0)
		# Снаряд спускается с башни, ядро летит дугой
		var y := lerpf(1.3, 0.4, t) + (sin(t * PI) * 1.1 if shot.kind == "cannon" else 0.0)
		item.node.position = to_world(shot.pos, y)
		item.node.rotation = Vector3(0, -shot.pos.angle_to_point(shot.point), -0.25)


func _show_range() -> void:
	var slot := selected_slot if selected_slot >= 0 else hovered_slot
	var reach := 0.0
	if slot >= 0 and battle.towers.has(slot):
		reach = battle.range_of(battle.towers[slot].kind, battle.towers[slot].level)
	elif slot >= 0 and preview_kind != "":
		reach = battle.range_of(preview_kind, 1)
	_range.visible = reach > 0.0
	if _range.visible:
		_range.position = to_world(battle.slots[slot], 0.2)
		_range.scale = Vector3(reach * SCALE, 1, reach * SCALE)


## Полоски здоровья и надписи рисуются плоско, чтобы оставались чёткими.
func _draw_overlay() -> void:
	for enemy in battle.enemies:
		if enemy.health < enemy.max_health:
			var p := _camera.unproject_position(to_world(enemy.pos, 1.35 if enemy.kind != "fast" else 1.05))
			var w := enemy.radius * 2.0 + 8.0
			var bar := Rect2(p + Vector2(-w / 2.0, -3), Vector2(w, 6))
			_overlay.draw_rect(bar.grow(1.5), Look.INK)
			_overlay.draw_rect(Rect2(bar.position, Vector2(w * enemy.health / enemy.max_health, 6)), Look.HEART)
	var font := ThemeDB.fallback_font
	for popup in _popups:
		var t: float = popup.age / 0.8
		var p := _camera.unproject_position(to_world(popup.pos, 1.2 + t)) - Vector2(14, 0)
		_overlay.draw_string_outline(font, p, popup.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(Look.INK, 1.0 - t))
		_overlay.draw_string(font, p, popup.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(Look.COIN, 1.0 - t))


# --- Вспышки и осколки ---

func _on_enemy_died(pos: Vector2, reward: int) -> void:
	_popups.append({ "pos": pos, "age": 0.0, "text": "+%d" % reward })


func _on_shot_landed(pos: Vector2, kind: String, splash: float) -> void:
	if splash <= 0.0:
		return
	var color: Color = Look.TOWER.frost.lightened(0.4) if kind == "frost" else Look.COIN
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 14
	sphere.rings = 6
	sphere.material = _clear_material(color)
	var node := _instance(sphere, self)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = to_world(pos, 0.1)
	node.scale = Vector3.ONE * 0.01
	_pieces.append({ "node": node, "age": 0.0, "life": 0.3, "radius": splash * SCALE, "material": sphere.material })
	_burst(to_world(pos, 0.3), color if kind == "frost" else Look.ROAD_EDGE, 6)


func _burst(pos: Vector3, color: Color, count: int) -> void:
	if not _bits.has(color):
		var s := Shape.new(2)
		s.ball(Vector3.ONE * 0.5, color, 0, 0.2)
		_bits[color] = s.mesh()
	for i in count:
		var node := _instance(_bits[color], self)
		node.position = pos
		node.scale = Vector3.ONE * 0.01
		var way := Vector2.from_angle(randf() * TAU) * randf_range(0.8, 2.6)
		_pieces.append({ "node": node, "age": 0.0, "life": randf_range(0.4, 0.7), "size": randf_range(0.16, 0.34),
			"speed": Vector3(way.x, randf_range(2.0, 4.5), way.y) })


# --- Сборка мира, один раз ---

func _make_world() -> void:
	_camera = Camera3D.new()
	_camera.fov = 30.0
	add_child(_camera)
	_camera.look_at_from_position(Vector3(16.35, 28.0, 32.6), Vector3(16.35, 0, 9.1))
	_camera_home = _camera.position

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color("fff1d6")
	sun.light_energy = 0.78
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.75
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Look.GRASS_DARK
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("b9d3ea")
	air.ambient_light_energy = 0.34
	var world := WorldEnvironment.new()
	world.environment = air
	add_child(world)

	_instance(World.ground(AREA, 0.75, _clearance, 4), self)
	_instance(World.road(battle.road, SCALE), self)
	_castle = _instance(World.castle(), self)
	_castle.position = to_world(battle.road.sample_baked(battle.road.get_baked_length()))
	_flag = _instance(World.flag(), _castle)
	_flag.position = Vector3(0.25, 3.66, 0)
	_plant()

	_slot_meshes = [Towers.empty_slot(false), Towers.empty_slot(true)]
	for slot in battle.slots:
		var node := _instance(_slot_meshes[0], self)
		node.position = to_world(slot)
		_slot_nodes.append(node)
	for kind: String in battle.rules.enemies:
		_enemy_meshes[kind] = range(Enemies.VARIANTS).map(func(v: int) -> Mesh: return Enemies.build(kind, v))
	for kind: String in battle.rules.towers:
		_shot_meshes[kind] = Towers.shot(kind)
	_ice = _clear_material(Color(Look.TOWER.frost.lightened(0.45), 0.5))

	_range = MeshInstance3D.new()
	_range.mesh = _range_mesh()
	_range.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_range)

	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_overlay = Node2D.new()
	layer.add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)


## Метров до ближайшей дороги, площадки или замка.
func _clearance(p: Vector2) -> float:
	var q := p / SCALE
	var best := q.distance_to(battle.road.get_closest_point(q)) * SCALE - 0.6
	for slot in battle.slots:
		best = minf(best, p.distance_to(slot * SCALE) - 0.6)
	return minf(best, p.distance_to(battle.road.sample_baked(battle.road.get_baked_length()) * SCALE) - 1.7)


## Деревья, камни и трава. Высокие деревья не ставим там, где они заслонят дорогу или площадку.
func _plant() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.09
	var kinds: Array[Dictionary] = [
		{ "model": World.pine, "variants": 4, "count": 260, "gap": 1.0, "behind": 1.7 },
		{ "model": World.leafy, "variants": 4, "count": 120, "gap": 0.9, "behind": 1.6 },
		{ "model": World.rock, "variants": 3, "count": 70, "gap": 0.45, "behind": 0.0 },
		{ "model": World.tuft, "variants": 6, "count": 420, "gap": 0.2, "behind": 0.0 },
	]
	for kind in kinds:
		var places := []
		for v: int in kind.variants:
			places.append([])
		for i: int in kind.count:
			var p := Vector2(rng.randf_range(AREA.position.x, AREA.end.x), rng.randf_range(AREA.position.y, AREA.end.y))
			var spot := minf(_clearance(p), _clearance(p - Vector2(0, kind.behind)))
			if spot < kind.gap:
				continue
			var size := rng.randf_range(0.8, 1.35)
			var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size)
			places[i % kind.variants].append(Transform3D(turn, Vector3(p.x, World.height(p, _clearance, noise), p.y)))
		for v: int in kind.variants:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = kind.model.call(v)
			many.instance_count = places[v].size()
			for i: int in places[v].size():
				many.set_instance_transform(i, places[v][i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = many
			add_child(node)


func _range_mesh() -> Mesh:
	var result := ArrayMesh.new()
	for ring: Array in [[0.0, 1.0, 0.16], [0.975, 1.0, 0.85]]:
		var points := PackedVector3Array()
		for i in 73:
			var way := Vector2.from_angle(TAU * i / 72.0)
			points.append(Vector3(way.x * ring[0], 0, way.y * ring[0]))
			points.append(Vector3(way.x * ring[1], 0, way.y * ring[1]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
		var material := _clear_material(Color(1, 1, 1, ring[2]))
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		result.surface_set_material(result.get_surface_count() - 1, material)
	return result


func _clear_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _instance(mesh: Mesh, parent: Node) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	parent.add_child(node)
	return node
