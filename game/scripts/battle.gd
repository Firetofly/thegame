extends RefCounted
## Правила боя без картинки и звука. Числа берёт из data/balance.json.

signal enemy_died(pos: Vector2, reward: int)
signal enemy_leaked
signal shot_landed(pos: Vector2, kind: String, splash: float)
signal tower_fired(slot: int)
signal finished(won: bool)

enum State { READY, RUNNING, WON, LOST }

class Enemy:
	var kind: String
	var health: float
	var max_health: float
	var armor: float
	var speed: float
	var radius: float
	var distance := 0.0
	var pos := Vector2.ZERO
	var slow := 0.0
	var slow_left := 0.0

class Tower:
	var kind: String
	var level := 1
	var pos: Vector2
	var cooldown_left := 0.0
	var aim := Vector2.UP
	var spent := 0

class Shot:
	var kind: String
	var pos: Vector2
	var target: Enemy ## null у камня катапульты: он летит в точку, поэтому по быстрым мажет
	var point: Vector2
	var damage: float

var rules: Dictionary
var road: Curve2D
var slots: PackedVector2Array
var towers := {} ## номер площадки -> Tower
var enemies: Array[Enemy] = []
var shots: Array[Shot] = []
var state := State.READY
var coins: int
var lives: int
var wave := 0
var break_left := 0.0
var _queue: Array[Dictionary] = []
var _wave_clock := 0.0


func _init(p_rules: Dictionary, p_road: Curve2D, p_slots: PackedVector2Array) -> void:
	rules = p_rules
	road = p_road
	slots = p_slots
	coins = int(rules.start_coins)
	lives = int(rules.base_lives)


static func load_rules() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))


# --- Действия игрока ---

func build(slot: int, kind: String) -> bool:
	var cost := int(rules.towers[kind].cost)
	if is_over() or towers.has(slot) or coins < cost:
		return false
	coins -= cost
	var tower := Tower.new()
	tower.kind = kind
	tower.pos = slots[slot]
	tower.spent = cost
	towers[slot] = tower
	return true


## Цена следующего улучшения, 0 если башня уже на последнем уровне.
func upgrade_cost(slot: int) -> int:
	var tower: Tower = towers[slot]
	if tower.level >= int(rules.upgrades.max_level):
		return 0
	return roundi(rules.towers[tower.kind].cost * rules.upgrades.cost_factor[tower.level - 1])


func upgrade(slot: int) -> bool:
	var cost := upgrade_cost(slot)
	if is_over() or cost == 0 or coins < cost:
		return false
	coins -= cost
	towers[slot].spent += cost
	towers[slot].level += 1
	return true


func sell_price(slot: int) -> int:
	return roundi(towers[slot].spent * rules.sell_refund)


func sell(slot: int) -> void:
	if is_over():
		return
	coins += sell_price(slot)
	towers.erase(slot)


func can_call_wave() -> bool:
	return not is_over() and _queue.is_empty() and wave < rules.waves.size()


func early_bonus() -> int:
	return ceili(break_left * rules.early_call_coins_per_second) if state == State.RUNNING else 0


func call_wave() -> void:
	if can_call_wave():
		coins += early_bonus()
		_start_wave()


# --- Справка для экрана ---

func is_over() -> bool:
	return state == State.WON or state == State.LOST


func damage_of(kind: String, level: int) -> float:
	return rules.towers[kind].damage * pow(rules.upgrades.damage_factor, level - 1)


func range_of(kind: String, level: int) -> float:
	return rules.towers[kind].range * pow(rules.upgrades.range_factor, level - 1)


# --- Ход времени ---

func step(dt: float) -> void:
	if state != State.RUNNING:
		return
	_spawn(dt)
	_move_enemies(dt)
	if state != State.RUNNING:
		return
	for slot: int in towers:
		_update_tower(slot, dt)
	_move_shots(dt)
	if _queue.is_empty() and enemies.is_empty() and wave >= rules.waves.size():
		_finish(true)


func _start_wave() -> void:
	state = State.RUNNING
	wave += 1
	_wave_clock = 0.0
	break_left = rules.wave_break_seconds
	var time := 0.0
	for group: Dictionary in rules.waves[wave - 1]:
		for i in int(group.count):
			_queue.append({ "time": time, "kind": group.type })
			time += group.gap


func _spawn(dt: float) -> void:
	_wave_clock += dt
	while not _queue.is_empty() and _queue[0].time <= _wave_clock:
		_add_enemy(_queue.pop_front().kind)
	if can_call_wave():
		break_left -= dt
		if break_left <= 0.0:
			_start_wave()


func _add_enemy(kind: String) -> void:
	var data: Dictionary = rules.enemies[kind]
	var enemy := Enemy.new()
	enemy.kind = kind
	enemy.max_health = data.health * pow(1.0 + rules.health_growth_per_wave, wave - 1)
	enemy.health = enemy.max_health
	enemy.armor = data.armor
	enemy.speed = data.speed
	enemy.radius = data.radius
	enemy.pos = road.sample_baked(0.0)
	enemies.append(enemy)


func _move_enemies(dt: float) -> void:
	var length := road.get_baked_length()
	for enemy: Enemy in enemies.duplicate():
		var factor := 1.0
		if enemy.slow_left > 0.0:
			enemy.slow_left -= dt
			factor = 1.0 - enemy.slow
		enemy.distance += enemy.speed * factor * dt
		enemy.pos = road.sample_baked(enemy.distance)
		if enemy.distance >= length:
			enemies.erase(enemy)
			lives = maxi(0, lives - int(rules.enemies[enemy.kind].lives))
			enemy_leaked.emit()
			if lives == 0:
				_finish(false)
				return


func _update_tower(slot: int, dt: float) -> void:
	var tower: Tower = towers[slot]
	tower.cooldown_left = maxf(0.0, tower.cooldown_left - dt)
	var target := _pick_target(tower)
	if target == null:
		return
	tower.aim = tower.pos.direction_to(target.pos)
	if tower.cooldown_left > 0.0:
		return
	tower.cooldown_left = rules.towers[tower.kind].cooldown
	var shot := Shot.new()
	shot.kind = tower.kind
	shot.pos = tower.pos + tower.aim * 20.0
	shot.point = target.pos
	shot.damage = damage_of(tower.kind, tower.level)
	if tower.kind != "catapult":
		shot.target = target
	shots.append(shot)
	tower_fired.emit(slot)


## Башня бьёт того, кто ближе всех к базе. Рунный камень сначала выбирает ещё не замедленных.
func _pick_target(tower: Tower) -> Enemy:
	var reach := range_of(tower.kind, tower.level)
	var best: Enemy = null
	var best_score := -INF
	for enemy in enemies:
		if tower.pos.distance_to(enemy.pos) > reach:
			continue
		var score := enemy.distance
		if tower.kind == "rune" and enemy.slow_left > 0.0:
			score -= 100000.0
		if score > best_score:
			best_score = score
			best = enemy
	return best


func _move_shots(dt: float) -> void:
	for shot: Shot in shots.duplicate():
		if shot.target != null and shot.target.health > 0.0:
			shot.point = shot.target.pos
		shot.pos = shot.pos.move_toward(shot.point, rules.towers[shot.kind].shot_speed * dt)
		if shot.pos.distance_to(shot.point) < 1.0:
			shots.erase(shot)
			_land(shot)


func _land(shot: Shot) -> void:
	var data: Dictionary = rules.towers[shot.kind]
	if data.splash > 0:
		for enemy: Enemy in enemies.duplicate():
			if enemy.pos.distance_to(shot.point) <= data.splash:
				_hurt(enemy, shot)
	elif shot.target in enemies:
		_hurt(shot.target, shot)
	shot_landed.emit(shot.point, shot.kind, data.splash)


func _hurt(enemy: Enemy, shot: Shot) -> void:
	var data: Dictionary = rules.towers[shot.kind]
	if data.has("slow"):
		enemy.slow = data.slow
		enemy.slow_left = data.slow_seconds
	enemy.health -= maxf(1.0, shot.damage - enemy.armor)
	if enemy.health <= 0.0:
		enemies.erase(enemy)
		var reward := int(rules.enemies[enemy.kind].reward)
		coins += reward
		enemy_died.emit(enemy.pos, reward)


func _finish(won: bool) -> void:
	state = State.WON if won else State.LOST
	finished.emit(won)
