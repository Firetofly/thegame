extends Node3D
## Показывает бой в объёме: ставит модели туда, где они находятся по правилам. На правила не влияет.
## Правила считают в точках плоскости, поле боя переводит их в метры: 40 точек = 1 метр.

const Battle = preload("res://scripts/battle.gd")
const Look = preload("res://scripts/look.gd")
const Shape = preload("res://scripts/models/shape.gd")
const Towers = preload("res://scripts/models/tower_models.gd")
const Enemies = preload("res://scripts/models/enemy_models.gd")
const Crew = preload("res://scripts/models/crew_models.gd")
const Rig = preload("res://scripts/models/rig.gd")
const World = preload("res://scripts/models/world_models.gd")
const Crowd = preload("res://scripts/crowd.gd")
const Sparks = preload("res://scripts/sparks.gd")
const SCALE := 1.0 / 40.0
const AREA := Rect2(-14, -16, 60, 42)
const SLOT_REACH := 0.95
const CELL := 0.4 ## шаг сетки земли, метров
const FLASHES := 2 ## вспышек взрывов одновременно, каждая со своей картой теней
const CASTERS := 2 ## слой тех, кто даёт тень от вспышки: башни и враги
const NEAREST := 9.0 ## ниже этой высоты камера не опускается
const WAVES := 6 ## столько же в shaders/common.gdshaderinc

var battle: Battle
var hovered_slot := -1
var selected_slot := -1
var preview_kind := ""
var _time := 0.0
var _shake := 0.0
var _camera: Camera3D
var _camera_home: Vector3
var _camera_goal: Vector3 ## куда едет камера при приближении колесом
var _camera_at: Vector3
var _core: Node3D
var _flag: MeshInstance3D
var _range: MeshInstance3D
var _slot_nodes: Array[MeshInstance3D] = []
var _slot_meshes: Array[Mesh] = []
var _tower_nodes := {} ## площадка -> { node, model, crowd, level, yaw, age, since, next, rest, flash }
var _crew_crowds := {} ## вид и уровень -> толпа живых частей башен
var _enemy_looks := {} ## Enemy -> { crowd, phase, spot, turn, ice, hit, health, aside }
var _fallen: Array[Dictionary] = [] ## павшие: падают, лежат и уходят в землю
var _marks: Crowd ## красные метки под врагами: так их видит Страж
var _enemy_crowds := {} ## вид -> толпа на каждый вариант модели
var _shot_starts := {} ## Shot -> откуда вылетел: { pos, y }
var _shot_crowds := {}
var _sparks: Sparks
var _mist: MeshInstance3D
var _grass: Array[Crowd] = []
var _heights: PackedFloat32Array ## высота земли вместе со скалами, деревьями и сервером
var _columns := 0
var _lights: Array[Dictionary] = [] ## огни города, из них собирается карта neon_map
var _neon: ImageTexture
var _air: Environment
var _blasts: Array[Dictionary] = []
var _waves: Array[Vector4] = [] ## волны по земле: x, z, возраст, сила
var _next_wave := 0
var _flashes: Array[OmniLight3D] = []
var _popups: Array[Dictionary] = [] ## надписи «+7»
var _materials: Array[ShaderMaterial] = [] ## им нужны время и волны
var _spawned := 0
var _overlay: Node2D


func setup(p_battle: Battle) -> void:
	battle = p_battle
	if _camera == null:
		_make_world()
	for item: Dictionary in _tower_nodes.values():
		item.node.queue_free()
	for blast in _blasts:
		blast.node.queue_free()
	_tower_nodes.clear()
	_blasts.clear()
	_enemy_looks.clear()
	_fallen.clear()
	_shot_starts.clear()
	_sparks.clear()
	_waves.clear()
	for flash in _flashes:
		flash.light_energy = 0.0
		flash.visible = false
	for i in WAVES:
		_waves.append(Vector4.ZERO)
	_popups.clear()
	_shake = 0.0
	hovered_slot = -1
	selected_slot = -1
	preview_kind = ""
	battle.enemy_died.connect(_on_enemy_died)
	battle.enemy_leaked.connect(func() -> void: _shake = 0.35)
	battle.shot_landed.connect(_on_shot_landed)
	battle.tower_fired.connect(_on_tower_fired)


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


## Приближает камеру к точке под мышкой. factor меньше 1 приближает, больше 1 отдаляет.
func zoom(point: Vector2, factor: float) -> void:
	var ray := _camera.project_ray_normal(point)
	var under := _camera_at + ray * (-_camera_at.y / ray.y)
	var y := clampf(_camera_goal.y * factor, NEAREST, _camera_home.y)
	var goal := under + (_camera_goal - under) * (y / _camera_goal.y)
	# Чем дальше камера, тем ближе она к обычному месту, поэтому поле не теряется
	var share := y / _camera_home.y
	if share > 0.995:
		_camera_goal = _camera_home
		return
	var focus := (goal - _camera_home * share) / (1.0 - share)
	_camera_goal = _camera_home * share + Vector3(clampf(focus.x, 1.0, 31.5), 0, clampf(focus.z, 1.0, 18.0)) * (1.0 - share)


# --- Каждый кадр ---

## Время боя: на паузе не вызывается.
func advance(dt: float) -> void:
	_time += dt
	_shake = maxf(0.0, _shake - dt)
	_camera.position = _camera_at + Vector3(sin(_time * 71.0), cos(_time * 57.0), 0) * _shake * 0.4
	for item: Dictionary in _tower_nodes.values():
		for i in item.since.size():
			item.since[i] += dt
		var cooldown: float = battle.rules.towers[item.kind].cooldown
		var busy: bool = item.since.min() < cooldown + 0.5
		item.rest = move_toward(item.rest, 0.0 if busy else 1.0, dt * (14.0 if busy else 3.0))
		item.flash = maxf(0.0, item.flash - dt * 2.5)
	for item: Dictionary in _enemy_looks.values():
		item.hit = maxf(0.0, item.hit - dt * 4.5)
	_age_fallen(dt)
	for i in WAVES:
		_waves[i].z += dt
	for flash in _flashes:
		flash.light_energy = maxf(0.0, flash.light_energy - dt * 4.5)
		flash.visible = flash.light_energy > 0.0
	for blast: Dictionary in _blasts.duplicate():
		blast.age += dt
		var t: float = blast.age / 0.55
		if t >= 1.0:
			blast.node.queue_free()
			_blasts.erase(blast)
		else:
			blast.node.scale = Vector3(1, 0.7, 1) * blast.radius * (0.45 + 0.65 * sqrt(t))
			blast.material.set_shader_parameter("age", t)
	for popup: Dictionary in _popups.duplicate():
		popup.age += dt
		if popup.age > 0.8:
			_popups.erase(popup)


func _process(dt: float) -> void:
	if battle == null:
		return
	_camera_at = _camera_at.lerp(_camera_goal, 1.0 - exp(-dt * 12.0))
	if _shake <= 0.0:
		_camera.position = _camera_at
	_show_slots()
	_show_towers(dt)
	_show_enemies()
	_show_shots()
	_show_range()
	for material in _materials:
		material.set_shader_parameter("time", _time)
		material.set_shader_parameter("waves", _waves)
	_overlay.queue_redraw()


func _show_slots() -> void:
	for i in _slot_nodes.size():
		_slot_nodes[i].visible = not battle.towers.has(i)
		_slot_nodes[i].mesh = _slot_meshes[1 if i == hovered_slot or i == selected_slot else 0]


func _show_towers(dt: float) -> void:
	for slot: int in _tower_nodes.keys():
		if not battle.towers.has(slot):
			_burst(_tower_nodes[slot].node.position + Vector3.UP * 0.5, Look.STEEL, 8)
			_tower_nodes[slot].node.queue_free()
			_tower_nodes.erase(slot)
	for crowd: Crowd in _crew_crowds.values():
		crowd.begin()
	for slot: int in battle.towers:
		var tower: Battle.Tower = battle.towers[slot]
		if not _tower_nodes.has(slot) or _tower_nodes[slot].model.level != tower.level:
			_make_tower(slot, tower)
		var item: Dictionary = _tower_nodes[slot]
		# Новая постройка вырастает с небольшим отскоком
		item.age = minf(item.age + dt * 3.0, 1.0)
		var k: float = item.age - 1.0
		var grow := maxf(1.0 + 2.7 * k * k * k + 1.7 * k * k, 0.05)
		item.node.scale = Vector3(1, grow, 1)
		if item.model.spin:
			item.yaw = _time * 0.8
		else:
			item.yaw = lerp_angle(item.yaw, -tower.aim.angle(), minf(1.0, dt * 14.0))
		var turn := Basis(Vector3.UP, item.yaw)
		var rig: Rig = item.rig
		# Стрелки бьют по очереди, поэтому у каждого есть время достать новую стрелу
		var reload: float = battle.rules.towers[tower.kind].cooldown * item.since.size()
		for i in item.since.size():
			var place: Vector3 = Vector3(0, item.model.top_y, 0) + turn * item.model.crew[i]
			if item.model.spin:
				place.y += sin(_time * 1.6 + slot) * 0.05
			var idle := fposmod(_time * 0.22 + slot * 0.37 + i * 0.41, 1.0)
			item.crowd.put(Transform3D(turn, item.node.position + place * Vector3(1, grow, 1)),
				Rig.data(0.0, item.flash, rig.at("fire", item.since[i] / reload), rig.at("idle", idle), item.rest))
	for crowd: Crowd in _crew_crowds.values():
		crowd.end()


func _make_tower(slot: int, tower: Battle.Tower) -> void:
	var yaw := -tower.aim.angle()
	if _tower_nodes.has(slot):
		yaw = _tower_nodes[slot].yaw
		_tower_nodes[slot].node.queue_free()
	var model := Towers.build(tower.kind, tower.level)
	model.level = tower.level
	var node := _instance(model.base, self)
	node.layers |= CASTERS
	node.position = to_world(tower.pos)
	var crew := Crew.get_model(tower.kind, tower.level)
	if not _crew_crowds.has(crew.mesh):
		_crew_crowds[crew.mesh] = _crowd(Crowd.new(crew.mesh, battle.slots.size() * 3, false, true), crew.rig.material, CASTERS)
		crew.rig.material.set_shader_parameter("neon_map", _neon)
		if crew.rig.material not in _materials:
			_materials.append(crew.rig.material)
	var since: Array[float] = []
	for place in model.crew:
		since.append(99.0)
	_tower_nodes[slot] = { "node": node, "kind": tower.kind, "model": model, "rig": crew.rig, "crowd": _crew_crowds[crew.mesh], "yaw": yaw,
		"age": 0.0 if tower.level == 1 else 0.45, "since": since, "next": 0, "rest": 1.0, "flash": 0.0 }
	_burst(node.position + Vector3.UP * 0.3, Look.PAPER, 8)


func _on_tower_fired(slot: int) -> void:
	if not _tower_nodes.has(slot):
		return
	var item: Dictionary = _tower_nodes[slot]
	var who: int = item.next % item.since.size()
	item.since[who] = 0.0
	item.next = who + 1
	item.flash = 0.95 if item.kind == "emp" else 0.0
	var place: Vector3 = Basis(Vector3.UP, item.yaw) * item.model.crew[who]
	_shot_starts[battle.shots.back()] = { "pos": battle.shots.back().pos + Vector2(place.x, place.z) / SCALE, "y": item.model.muzzle }


func _show_enemies() -> void:
	for enemy: Battle.Enemy in _enemy_looks.keys():
		if enemy.health <= 0.0 or enemy not in battle.enemies:
			if enemy.health <= 0.0:
				_fall(enemy)
			_enemy_looks.erase(enemy)
	for crowds: Array in _enemy_crowds.values():
		for crowd: Crowd in crowds:
			crowd.begin()
	_marks.begin()
	for enemy in battle.enemies:
		if not _enemy_looks.has(enemy):
			var crowds: Array = _enemy_crowds[enemy.kind]
			_enemy_looks[enemy] = { "crowd": crowds[_spawned % crowds.size()], "phase": _spawned * 0.37, "shock": 0.0, "hit": 0.0, "health": enemy.health,
				"aside": 0.0 if enemy.kind == "walker" else sin(_spawned * 2.4) * 0.24 }
			_spawned += 1
		var item: Dictionary = _enemy_looks[enemy]
		if enemy.health < item.health:
			item.hit = 1.0
			item.health = enemy.health
		var ahead := battle.road.sample_baked(enemy.distance + 8.0) - battle.road.sample_baked(enemy.distance - 8.0)
		item.turn = Basis(Vector3.UP, -ahead.angle()).scaled(Vector3.ONE * Enemies.SIZE[enemy.kind])
		item.spot = to_world(enemy.pos, 0.07) + item.turn.z.normalized() * item.aside
		item.shock = move_toward(item.shock, 1.0 if enemy.slow_left > 0.0 else 0.0, 0.08)
		var rig := Enemies.rig(enemy.kind)
		# Шаг привязан к пройденному пути, поэтому ноги не скользят, а замедленный враг шагает реже
		item.pose = rig.at("walk", fposmod(enemy.distance * SCALE / Enemies.CYCLE[enemy.kind] + item.phase, 1.0))
		var wide := enemy.radius * SCALE * 1.5
		_marks.put(Transform3D(Basis(Vector3.UP, _time * 1.5).scaled(Vector3(wide, 1, wide)), item.spot + Vector3.UP * 0.03))
		var flinch: float = item.hit * (0.3 if enemy.kind == "walker" else 0.6)
		item.crowd.put(Transform3D(item.turn, item.spot), Rig.data(item.shock, item.hit * item.hit, item.pose, rig.at("hurt", 0.0), flinch))
	_marks.end()
	for body in _fallen:
		var rig := Enemies.rig(body.kind)
		var t: float = body.age / Enemies.FALL_SECONDS[body.kind]
		var sink := maxf(0.0, body.age - 1.9)
		body.crowd.put(Transform3D(body.turn, body.spot - Vector3.UP * sink * 0.8),
			Rig.data(body.shock, maxf(0.0, 0.7 - body.age * 5.0), rig.at(body.clip, t), body.pose, maxf(0.0, 1.0 - body.age * 9.0)))
	for crowds: Array in _enemy_crowds.values():
		for crowd: Crowd in crowds:
			crowd.end()


## Погибший враг остаётся на поле телом, правила боя его уже забыли.
func _fall(enemy: Battle.Enemy) -> void:
	var item: Dictionary = _enemy_looks[enemy]
	if not item.has("spot"):
		return
	var clips: Array = Enemies.FALLS[enemy.kind]
	_fallen.append({ "kind": enemy.kind, "crowd": item.crowd, "turn": item.turn, "spot": item.spot, "shock": item.shock, "pose": item.pose,
		"clip": clips[_fallen.size() % clips.size()], "age": 0.0, "landed": false })


func _age_fallen(dt: float) -> void:
	for body: Dictionary in _fallen.duplicate():
		body.age += dt
		if not body.landed and body.age > Enemies.FALL_SECONDS[body.kind] * (0.7 if body.kind == "walker" else 0.6):
			body.landed = true
			var heavy: bool = body.kind == "walker"
			_burst(body.spot + body.turn.x * (0.7 if heavy else 0.0) + Vector3.UP * 0.1, Look.ROAD_EDGE, 30 if heavy else 8)
			if heavy: # тяжёлое тело сотрясает землю
				_waves[_next_wave] = Vector4(body.spot.x, body.spot.z, 0.0, 0.16)
				_next_wave = (_next_wave + 1) % WAVES
				_shake = maxf(_shake, 0.12)
		if body.age > 3.2:
			_fallen.erase(body)


func _show_shots() -> void:
	for shot: Battle.Shot in _shot_starts.keys():
		if shot not in battle.shots:
			_shot_starts.erase(shot)
	for crowd: Crowd in _shot_crowds.values():
		crowd.begin()
	for shot in battle.shots:
		if not _shot_starts.has(shot):
			_shot_starts[shot] = { "pos": shot.pos, "y": 1.3 }
		var start: Vector2 = _shot_starts[shot].pos
		var t := clampf(start.distance_to(shot.pos) / maxf(start.distance_to(shot.point), 1.0), 0.0, 1.0)
		# Снаряд спускается с башни, ядро летит дугой
		var arc := 1.1 if shot.kind == "mortar" else 0.0
		var y := lerpf(_shot_starts[shot].y, 0.5, t) + sin(t * PI) * arc
		var turn := Basis.from_euler(Vector3(0, -shot.pos.angle_to_point(shot.point), -0.25))
		_shot_crowds[shot.kind].put(Transform3D(turn, to_world(shot.pos, y)))
	for crowd: Crowd in _shot_crowds.values():
		crowd.end()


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
			if not _enemy_looks.has(enemy):
				continue
			var p := _camera.unproject_position(_enemy_looks[enemy].spot + Vector3.UP * { "cyborg": 1.6, "hound": 1.3, "walker": 2.0 }[enemy.kind])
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
	var shock := kind == "emp"
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var cloud := ShaderMaterial.new()
	cloud.shader = preload("res://shaders/blast.gdshader")
	cloud.render_priority = 1
	cloud.set_shader_parameter("hot", Color("d8f4ff") if shock else Color("ffb45a"))
	cloud.set_shader_parameter("cold", Look.TOWER.emp.lightened(0.55) if shock else Color("5a2b4a"))
	Shape.add_patterns(cloud)
	sphere.material = cloud
	var node := _instance(sphere, self)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = to_world(pos, 0.1)
	node.scale = Vector3.ONE * 0.01
	_blasts.append({ "node": node, "age": 0.0, "radius": splash * SCALE, "material": cloud })
	if kind == "mortar":
		_waves[_next_wave] = Vector4(pos.x * SCALE, pos.y * SCALE, 0.0, 0.3)
		_flashes[_next_wave % FLASHES].position = to_world(pos, 2.2)
		_flashes[_next_wave % FLASHES].light_energy = 1.3
		_next_wave = (_next_wave + 1) % WAVES
	_burst(to_world(pos, 0.3), Color("cdeeff") if shock else Look.ROAD_EDGE, 12)


func _burst(pos: Vector3, color: Color, count: int) -> void:
	_sparks.burst(pos, color, count > 20)


## Скорость частиц: 0 на паузе, 2 при ускорении.
func set_flow(speed: float) -> void:
	if _sparks.speed != speed:
		_sparks.speed = speed


## Простая графика для слабых видеокарт: без тумана, дождя, сияния вывесок и половины травы.
func set_rich(rich: bool) -> void:
	_mist.visible = rich
	_air.glow_enabled = rich
	_sparks.rich = rich
	for crowd in _grass:
		crowd.multimesh.visible_instance_count = crowd.count() if rich else crowd.count() / 2
	for flash in _flashes:
		flash.shadow_enabled = rich


# --- Сборка мира, один раз ---

func _make_world() -> void:
	_camera = Camera3D.new()
	_camera.fov = 30.0
	add_child(_camera)
	_camera.look_at_from_position(Vector3(16.35, 28.0, 32.6), Vector3(16.35, 0, 9.1))
	_camera_home = _camera.position
	_camera_goal = _camera_home
	_camera_at = _camera_home

	add_child(World.sun(true))
	var world := WorldEnvironment.new()
	_air = World.air()
	world.environment = _air
	add_child(world)
	for i in FLASHES:
		var flash := OmniLight3D.new()
		flash.omni_range = 5.0
		flash.shadow_caster_mask = CASTERS # лес и земля в этой карте теней не нужны
		flash.light_color = Color("ff9a4a")
		flash.shadow_enabled = true
		flash.visible = false
		add_child(flash)
		_flashes.append(flash)

	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.09
	_make_ground(noise)
	_instance(World.road(battle.road, SCALE), self).material_override = _shader("road")
	_core = _instance(World.core(), self)
	_core.position = to_world(battle.road.sample_baked(battle.road.get_baked_length()))
	_flag = _instance(World.flag(), _core)
	_flag.position = Vector3(0.22, 4.7, 0)
	_materials.append(Shape.material()) # флаги полощутся
	_plant(noise)
	_raise(_core.position, 1.4, 1.2, 1.2)
	_raise(_core.position + Vector3(0.2, 0, 0), 0.7, 4.0, 4.0)
	_make_mist()
	var top := _core.position + Vector3(0.2, 4.0, 0)
	_sparks = Sparks.new(AABB(Vector3(-2, 0.3, -5), Vector3(37, 5, 26)), [top] as Array[Vector3])
	add_child(_sparks)

	_slot_meshes = [Towers.empty_slot(false), Towers.empty_slot(true)]
	for slot in battle.slots:
		var node := _instance(_slot_meshes[0], self)
		node.position = to_world(slot)
		_slot_nodes.append(node)
	for kind: String in battle.rules.enemies:
		_enemy_crowds[kind] = range(Enemies.VARIANTS).map(func(v: int) -> Crowd:
			return _crowd(Crowd.new(Enemies.build(kind, v), 64, false, true), Enemies.rig(kind).material, CASTERS))
		_materials.append(Enemies.rig(kind).material)
	for kind: String in battle.rules.towers:
		_shot_crowds[kind] = _crowd(Crowd.new(Towers.shot(kind), 128))

	for slot in battle.slots:
		_lights.append({ "at": slot * SCALE, "color": Look.CYAN, "reach": 1.5, "power": 0.25 })
	_neon = World.neon_map(AREA, CELL, _lights)
	for material in _materials:
		material.set_shader_parameter("neon_map", _neon)

	_marks = _crowd(Crowd.new(_mark_mesh(), 160))
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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


## Метров до ближайшей дороги, площадки или сервера.
func _clearance(p: Vector2) -> float:
	var q := p / SCALE
	var best := q.distance_to(battle.road.get_closest_point(q)) * SCALE - 0.6
	for slot in battle.slots:
		best = minf(best, p.distance_to(slot * SCALE) - 0.6)
	return minf(best, p.distance_to(battle.road.sample_baked(battle.road.get_baked_length()) * SCALE) - 1.7)


## Плоская сетка, которую поднимает шейдер ground по карте высот.
func _make_ground(noise: FastNoiseLite) -> void:
	var plane := PlaneMesh.new()
	plane.size = AREA.size
	plane.subdivide_width = int(AREA.size.x / CELL) - 1
	plane.subdivide_depth = int(AREA.size.y / CELL) - 1
	plane.center_offset = Vector3(AREA.get_center().x, 0, AREA.get_center().y)
	var node := _instance(plane, self)
	node.custom_aabb = AABB(Vector3(AREA.position.x, -1, AREA.position.y), Vector3(AREA.size.x, 6, AREA.size.y))
	var material := _shader("ground")
	var relief := World.relief(AREA, CELL, _clearance, noise)
	var image := relief.get_image()
	_columns = image.get_width()
	for y in image.get_height():
		for x in _columns:
			_heights.append(image.get_pixel(x, y).r)
	material.set_shader_parameter("relief", relief)
	material.set_shader_parameter("dirt", Color("4a4650"))
	material.set_shader_parameter("rock", Color("5d6274"))
	material.set_shader_parameter("area", Vector4(AREA.position.x, AREA.position.y, AREA.size.x, AREA.size.y))
	material.set_shader_parameter("cell", CELL)
	material.set_shader_parameter("dark", Look.PAVE_DARK)
	material.set_shader_parameter("light", Look.PAVE_LIGHT)
	node.material_override = material


## Запоминает препятствие для лучей солнца. sharp: 1 это конус, больше 1 это купол.
func _raise(at: Vector3, radius: float, tall: float, sharp: float) -> void:
	var center := (Vector2(at.x, at.z) - AREA.position) / CELL
	var reach := ceili(radius / CELL)
	for y in range(maxi(0, int(center.y) - reach), mini(_heights.size() / _columns, int(center.y) + reach + 2)):
		for x in range(maxi(0, int(center.x) - reach), mini(_columns, int(center.x) + reach + 2)):
			var away := Vector2(x, y).distance_to(center) * CELL / radius
			if away < 1.0:
				_heights[y * _columns + x] = maxf(_heights[y * _columns + x], at.y + tall * (1.0 - pow(away, sharp)))


func _make_mist() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(AREA.size.x, 3.6, AREA.size.y)
	_mist = _instance(box, self)
	_mist.position = Vector3(AREA.get_center().x, 1.6, AREA.get_center().y)
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := _shader("mist")
	material.set_shader_parameter("sunlight", World.sunlight(AREA, CELL, _heights, _columns, _clearance))
	material.set_shader_parameter("area", Vector4(AREA.position.x, AREA.position.y, AREA.size.x, AREA.size.y))
	material.set_shader_parameter("cell", CELL)
	material.set_shader_parameter("to_sun", Basis.from_euler(World.SUN_TURN * PI / 180.0).z)
	_mist.material_override = material


## Город вокруг улицы. Дома стоят рядами лицом к камере и не заслоняют дорогу и площадки.
func _plant(noise: FastNoiseLite) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var taken: Array[Vector3] = [] # x, z, радиус уже поставленного
	_light_road()
	# room: радиус места, behind: на сколько метров назад предмет заслоняет поле, light: [высота огня не важна, reach, power]
	var kinds: Array[Dictionary] = [
		{ "model": World.tower_block, "variants": 6, "count": 500, "room": 1.25, "gap": 1.5, "behind": 5.0, "shade": Vector3(1.0, 4.6, 6.0), "light": Vector2(3.4, 0.8) },
		{ "model": World.low_block, "variants": 6, "count": 900, "room": 1.2, "gap": 1.4, "behind": 2.6, "shade": Vector3(1.0, 1.8, 6.0), "light": Vector2(2.6, 0.75) },
		{ "model": World.billboard, "variants": 4, "count": 160, "room": 0.75, "gap": 0.8, "behind": 1.8, "light": Vector2(2.6, 0.8) },
		{ "model": World.holo_tree, "variants": 2, "count": 90, "room": 0.5, "gap": 0.7, "behind": 1.5, "light": Vector2(1.8, 0.5) },
		{ "model": World.car, "variants": 4, "count": 110, "room": 0.7, "gap": 0.75, "behind": 0.6, "light": Vector2(1.4, 0.6) },
		{ "model": World.junk, "variants": 5, "count": 220, "room": 0.42, "gap": 0.4, "behind": 0.3 },
		{ "model": World.weed, "variants": 4, "count": 2600, "room": 0.0, "gap": 0.32, "behind": 0.0, "sway": 0.9 },
	]
	for kind in kinds:
		var crowds: Array[Crowd] = []
		var material := _shader("plant")
		material.set_shader_parameter("sway", kind.get("sway", 0.0))
		for v: int in kind.variants:
			crowds.append(_crowd(Crowd.new(kind.model.call(v), ceili(float(kind.count) / kind.variants)), material))
			if kind.has("sway"):
				crowds[v].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			crowds[v].begin()
		for i: int in kind.count:
			var p := Vector2(rng.randf_range(AREA.position.x, AREA.end.x), rng.randf_range(AREA.position.y, AREA.end.y))
			if kind.room > 1.0:
				p.y = snappedf(p.y, 2.6) # дома стоят рядами вдоль переулков
			var spot := _clearance(p)
			if spot > kind.gap and kind.behind > 0.0:
				for step: float in [0.34, 0.67, 1.0]:
					spot = minf(spot, _clearance(p - Vector2(0, kind.behind * step)) + 0.5)
			if spot < kind.gap or (kind.room > 0.0 and not _is_free(taken, p, kind.room)):
				continue
			if kind.room > 0.0:
				taken.append(Vector3(p.x, p.y, kind.room))
			var size := rng.randf_range(0.9, 1.1)
			var turn := Basis(Vector3.UP, 0.0 if kind.room > 0.6 else rng.randf() * TAU)
			if kind.model == World.car:
				turn = Basis(Vector3.UP, (PI / 2.0) * rng.randi_range(0, 3) + rng.randf_range(-0.1, 0.1))
			var at := Vector3(p.x, World.height(p, _clearance, noise), p.y)
			var v := i % crowds.size()
			crowds[v].put(Transform3D(turn.scaled(Vector3.ONE * size), at))
			if kind.has("shade"):
				_raise(at, kind.shade.x * size, kind.shade.y * size, kind.shade.z)
			if kind.has("light"):
				_lights.append({ "at": p + Vector2(0, 0.0 if kind.room < 0.8 else 1.1), "color": _light_of(kind.model, v), "reach": kind.light.x, "power": kind.light.y })
		for crowd in crowds:
			crowd.end()
		if kind.model == World.weed:
			_grass = crowds


func _light_of(model: Callable, variant: int) -> Color:
	if model == World.low_block:
		return World.neon(variant + 1)
	if model == World.holo_tree:
		return Look.CYAN
	return World.neon(variant)


func _is_free(taken: Array[Vector3], p: Vector2, room: float) -> bool:
	for other in taken:
		if absf(other.x - p.x) < other.z + room - 0.15 and absf(other.y - p.y) < other.z + room - 0.15:
			return false
	return true


## Светящиеся бордюры и фонари вдоль дороги.
func _light_road() -> void:
	var length := battle.road.get_baked_length()
	var lamps: Array[Crowd] = []
	var material := _shader("plant")
	for v in 2:
		lamps.append(_crowd(Crowd.new(World.lamp(v), 32), material))
		lamps[v].begin()
	var d := 0.0
	var count := 0
	while d < length:
		var p := battle.road.sample_baked(d)
		var side := (battle.road.sample_baked(minf(d + 4.0, length)) - battle.road.sample_baked(maxf(d - 4.0, 0.0))).normalized().orthogonal()
		_lights.append({ "at": (p - side * 34.0) * SCALE, "color": Look.CYAN, "reach": 1.3, "power": 0.16 })
		_lights.append({ "at": (p + side * 34.0) * SCALE, "color": Look.PINK, "reach": 1.3, "power": 0.16 })
		if count % 11 == 5:
			var v := (count / 11) % 2
			var way := side * (-1.0 if v == 0 else 1.0)
			var at := (p + way * 47.0) * SCALE
			if _clearance(at) > 0.3 and _clearance(at) < 0.8:
				lamps[v].put(Transform3D(Basis(Vector3.UP, -(-way).angle()), Vector3(at.x, 0.0, at.y)))
				_lights.append({ "at": (p + way * 30.0) * SCALE, "color": World.lamp_color(v), "reach": 2.8, "power": 0.7 })
		count += 1
		d += 16.0
	for crowd in lamps:
		crowd.end()


func _shader(title: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/%s.gdshader" % title)
	Shape.add_patterns(material)
	_materials.append(material)
	return material


func _crowd(crowd: Crowd, material: Material = null, extra_layers := 0) -> Crowd:
	crowd.layers |= extra_layers
	crowd.material_override = material
	add_child(crowd)
	return crowd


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
		material.render_priority = 2
		result.surface_set_material(result.get_surface_count() - 1, material)
	return result


## Метка врага: мягкое красное пятно и три дуги вокруг.
func _mark_mesh() -> Mesh:
	var result := ArrayMesh.new()
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for i in 48:
		var a := Vector2.from_angle(TAU * i / 48.0)
		var b := Vector2.from_angle(TAU * (i + 1) / 48.0)
		var arc := 0.9 if i % 16 < 11 else 0.0
		for quad: Array in [[0.0, 1.0, 0.5, 0.0], [0.92, 1.05, arc, arc]]:
			var corners := [[a, quad[0], quad[2]], [b, quad[0], quad[2]], [b, quad[1], quad[3]], [a, quad[1], quad[3]]]
			for k: int in [0, 1, 2, 0, 2, 3]:
				points.append(Vector3(corners[k][0].x * corners[k][1], 0, corners[k][0].y * corners[k][1]))
				colors.append(Color(Look.RED, corners[k][2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := _clear_material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = 1
	result.surface_set_material(0, material)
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
