extends Control
## Маленький значок: сердце, монета, башня или враг.

const Field = preload("res://scripts/field.gd")
const Look = preload("res://scripts/look.gd")

var kind: String


func _init(p_kind: String, side: float) -> void:
	kind = p_kind
	custom_minimum_size = Vector2(side, side)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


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
	elif Look.TOWER.has(kind):
		var aim := Vector2.from_angle(-0.7)
		draw_set_transform(c, 0.0, Vector2.ONE * u / 27.0)
		Field.draw_tower_top(self, kind, Vector2.ZERO, aim, 0.0)
	else:
		Field.draw_enemy_body(self, kind, c, u * (0.9 if kind == "tank" else 0.7), Vector2.RIGHT)
