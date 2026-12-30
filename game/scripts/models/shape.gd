extends RefCounted
## Конструктор моделей: складывает гранёную фигуру из простых частей и отдаёт готовую сетку.
## Все части красятся цветом вершин, поэтому на все модели хватает одного материала.

var at := Transform3D.IDENTITY ## куда ставится следующая часть
var rng := RandomNumberGenerator.new()
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()

static var _material: StandardMaterial3D


func _init(p_seed := 1) -> void:
	rng.seed = p_seed


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.9
	return _material


func move(x: float, y: float, z: float) -> void:
	at = Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func place(origin: Vector3, euler := Vector3.ZERO, scale := Vector3.ONE) -> void:
	at = Transform3D(Basis.from_euler(euler) * Basis.from_scale(scale), origin)


## Треугольник, видимый с той стороны, откуда его вершины идут по часовой стрелке.
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	a = at * a
	b = at * b
	c = at * c
	var normal := (c - a).cross(b - a).normalized()
	_points.append_array([a, b, c])
	_normals.append_array([normal, normal, normal])
	_colors.append_array([color, color, color])


## Треугольник выпуклой части: сам разворачивается наружу от её центра.
func tri_out(a: Vector3, b: Vector3, c: Vector3, center: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot((a + b + c) / 3.0 - center) < 0.0:
		tri(a, c, b, color)
	else:
		tri(a, b, c, color)


## Тело вращения. profile: точки (радиус, высота) снизу вверх. colors: по одному на пояс.
func lathe(profile: Array, sides: int, colors: Array) -> void:
	for ring in profile.size() - 1:
		var low: Vector2 = profile[ring]
		var high: Vector2 = profile[ring + 1]
		var color: Color = colors[mini(ring, colors.size() - 1)]
		for i in sides:
			var u := Vector2.from_angle(TAU * i / sides)
			var v := Vector2.from_angle(TAU * (i + 1) / sides)
			var shade := _vary(color, 0.03)
			var a := Vector3(v.x * low.x, low.y, v.y * low.x)
			var b := Vector3(v.x * high.x, high.y, v.y * high.x)
			var c := Vector3(u.x * high.x, high.y, u.y * high.x)
			var d := Vector3(u.x * low.x, low.y, u.y * low.x)
			if high.x > 0.0:
				tri(a, b, c, shade)
			if low.x > 0.0:
				tri(a, c, d, shade)


## Брусок. taper меньше 1 сужает его кверху.
func box(size: Vector3, color: Color, taper := 1.0) -> void:
	var h := size / 2.0
	var p: Array[Vector3] = []
	for y: float in [-1.0, 1.0]:
		var k := taper if y > 0.0 else 1.0
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(Vector3(corner.x * h.x * k, y * h.y, corner.y * h.z * k))
	for face: Array in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		var shade := _vary(color, 0.02)
		tri_out(p[face[0]], p[face[1]], p[face[2]], Vector3.ZERO, shade)
		tri_out(p[face[0]], p[face[2]], p[face[3]], Vector3.ZERO, shade)


## Гранёный шар. rough мнёт его, получаются камни и кроны.
func ball(radius: Vector3, color: Color, detail := 1, rough := 0.0) -> void:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var points: Array[Vector3] = []
	for p: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0),
			Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g),
			Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		points.append(p.normalized())
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
		[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for step in detail:
		var middle := {}
		var finer: Array = []
		for f: Array in faces:
			var m: Array[int] = []
			for i in 3:
				var key := Vector2i(mini(f[i], f[(i + 1) % 3]), maxi(f[i], f[(i + 1) % 3]))
				if not middle.has(key):
					middle[key] = points.size()
					points.append(((points[key.x] + points[key.y]) / 2.0).normalized())
				m.append(middle[key])
			finer.append_array([[f[0], m[0], m[2]], [f[1], m[1], m[0]], [f[2], m[2], m[1]], m])
		faces = finer
	for i in points.size():
		points[i] *= radius * (1.0 + rng.randf_range(-rough, rough))
	for f: Array in faces:
		tri_out(points[f[0]], points[f[1]], points[f[2]], Vector3.ZERO, _vary(color, 0.03))


func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, material())
	return result


func _vary(color: Color, amount: float) -> Color:
	var k := 1.0 + rng.randf_range(-amount, amount)
	return Color(color.r * k, color.g * k, color.b * k)
