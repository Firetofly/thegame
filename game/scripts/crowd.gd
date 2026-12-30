extends MultiMeshInstance3D
## GPU instancing: все копии одной модели рисуются одним вызовом.
## Каждый кадр: begin(), put() на каждую копию, end().

var _used := 0


func _init(mesh: Mesh, room := 32, colored := false, custom := false) -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	# Без цвета копий рендер Compatibility закрашивает модели со своими данными чёрным
	multimesh.use_colors = colored or custom
	multimesh.use_custom_data = custom
	multimesh.mesh = mesh
	multimesh.instance_count = room
	multimesh.visible_instance_count = 0
	# Копии ходят по всему полю, поэтому границы задаём сразу
	custom_aabb = AABB(Vector3(-20, -5, -20), Vector3(75, 20, 60))


func begin() -> void:
	_used = 0


## data: цвет копии, а если custom, то числа для шейдера.
## Лишние сверх room не рисуются.
func put(where: Transform3D, data := Color.WHITE) -> void:
	if _used >= multimesh.instance_count:
		return
	multimesh.set_instance_transform(_used, where)
	if multimesh.use_custom_data:
		multimesh.set_instance_color(_used, Color.WHITE)
		multimesh.set_instance_custom_data(_used, data)
	elif multimesh.use_colors:
		multimesh.set_instance_color(_used, data)
	_used += 1


func count() -> int:
	return _used


func end() -> void:
	multimesh.visible_instance_count = _used
