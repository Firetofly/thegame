extends SceneTree
## Проверка правил и баланса без окна: разные игроки-роботы проходят уровень.
## Запуск: godot --headless --path game -s tests/run.gd

const Battle = preload("res://scripts/battle.gd")
const DT := 1.0 / 60.0

var failed := false


func _initialize() -> void:
	var level: Node = load("res://levels/level_1.tscn").instantiate()
	var road: Curve2D = level.get_node("Road").curve
	var slots := PackedVector2Array()
	for marker: Node2D in level.get_node("Slots").get_children():
		slots.append(marker.position)
	for i in slots.size():
		var gap := slots[i].distance_to(road.get_closest_point(slots[i]))
		check(gap >= 58.0, "площадка %d не на дороге (%.0f)" % [i + 1, gap])
	level.free()

	check_actions(Battle.new(Battle.load_rules(), road, slots))
	var none := play(road, slots, [], "без башен")
	check(none.state == Battle.State.LOST, "без башен игрок проигрывает")
	var mixed := play(road, slots, ["archer", "catapult", "rune", "archer", "catapult", "archer", "rune", "catapult"], "все три башни")
	check(mixed.state == Battle.State.WON, "со всеми башнями можно победить")
	var archers := play(road, slots, ["archer"], "одни Лучники")
	check(archers.state == Battle.State.LOST or archers.lives < mixed.lives, "одними Лучниками труднее")
	play(road, slots, ["catapult"], "одни Катапульты")
	play(road, slots, ["archer", "catapult"], "без Рунного камня")
	print("ОШИБКИ ЕСТЬ" if failed else "ВСЁ ПРОЙДЕНО")
	quit(1 if failed else 0)


func check(ok: bool, text: String) -> void:
	print(("  ok  " if ok else "  НЕТ ") + text)
	failed = failed or not ok


func check_actions(b: Battle) -> void:
	b.coins = 100
	check(b.build(0, "archer") and b.coins == 50, "постройка списывает монеты")
	check(not b.build(0, "archer"), "нельзя строить на занятой площадке")
	check(not b.build(1, "catapult"), "нельзя строить без денег")
	check(b.upgrade(0) and b.coins == 10 and b.towers[0].level == 2, "улучшение списывает монеты")
	b.sell(0)
	check(b.coins == 73 and b.towers.is_empty(), "продажа возвращает 70%")
	b.call_wave()
	check(b.wave == 1 and not b.can_call_wave(), "волну нельзя вызвать дважды")


## Робот ставит башни из списка по кругу на хорошие места, потом улучшает их.
func play(road: Curve2D, slots: PackedVector2Array, plan: Array, title: String) -> Battle:
	var b := Battle.new(Battle.load_rules(), road, slots)
	var order := [0, 5, 6, 3, 1, 7, 4, 9]
	var built := 0
	var time := 0.0
	var log := ""
	while not b.is_over() and time < 1200.0:
		if not plan.is_empty():
			if built < order.size():
				if b.build(order[built], plan[built % plan.size()]):
					built += 1
			else:
				for slot: int in b.towers:
					b.upgrade(slot)
		if b.state == Battle.State.READY:
			b.call_wave()
		var before := b.wave
		b.step(DT)
		if b.wave != before:
			log += " %d" % b.lives
		time += DT
	print("%s: %s, волна %d, жизней %d, башен %d, монет %d, %.1f мин. Жизни по волнам:%s" % [title,
		"ПОБЕДА" if b.state == Battle.State.WON else "поражение", b.wave, b.lives, b.towers.size(), b.coins, time / 60.0, log])
	return b
