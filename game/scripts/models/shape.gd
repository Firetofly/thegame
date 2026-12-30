extends RefCounted
## Конструктор моделей: складывает гранёную фигуру из простых частей и отдаёт готовую сетку.
## Цвет и вещество записаны в вершины, поэтому на все модели хватает одного материала.

## Вещества для PBR: металличность, шероховатость, узор (см. shaders/pbr.gdshaderinc), сила узора.
const STONE := Vector4(0.0, 0.8, 0, 0.6)
const WOOD := Vector4(0.0, 0.65, 1, 0.7)
const IRON := Vector4(0.8, 0.42, 3, 0.12)
const GOLD := Vector4(0.75, 0.3, 3, 0.08)
const ICE := Vector4(0.0, 0.08, 2, 0.15)
const SKIN := Vector4(0.0, 0.5, 2, 0.35)
const HORN := Vector4(0.0, 0.3, 1, 0.3)
const GLOSS := Vector4(0.0, 0.08, 2, 0.0) ## глаза
const TILE := Vector4(0.0, 0.45, 0, 0.5) ## крашеная черепица и краска
const CLOTH := Vector4(0.0, 0.85, 1, 0.3)
const LEAF := Vector4(0.0, 0.75, 2, 0.6)
const DIRT := Vector4(0.0, 0.95, 2, 0.7)

var at := Transform3D.IDENTITY ## куда ставится следующая часть
var surface := STONE ## из чего следующая часть
var glow := 0.0 ## насколько она светится сама
var bone := 0 ## какая кость двигает часть, только для моделей со скелетом
var sway := 0.0 ## насколько часть полощется на ветру, как ткань
var rng := RandomNumberGenerator.new()
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _shine := PackedVector2Array()
var _pattern := PackedVector2Array()
var _motion := PackedFloat32Array()

static var _material: ShaderMaterial
static var _stone: ImageTexture
static var _grain: ImageTexture


func _init(p_seed := 1) -> void:
	rng.seed = p_seed


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/model.gdshader")
		add_patterns(_material)
	return _material


## Узоры веществ, тоже строятся кодом: каменная кладка и зерно, из которого шейдер тянет волокна и царапины.
static func add_patterns(target: ShaderMaterial) -> void:
	if _stone == null:
		var cells := FastNoiseLite.new()
		cells.noise_type = FastNoiseLite.TYPE_CELLULAR
		cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		cells.frequency = 0.03
		var grain := FastNoiseLite.new()
		grain.frequency = 0.05
		_stone = _pattern_texture(cells, 0.22)
		_grain = _pattern_texture(grain, 1.0)
	target.set_shader_parameter("detail_stone", _stone)
	target.set_shader_parameter("detail_grain", _grain)


## rg: наклон, b: высота. flat_from: выше этой высоты узор плоский, так камни отделяются швами.
static func _pattern_texture(noise: FastNoiseLite, flat_from: float) -> ImageTexture:
	const SIDE := 256
	var source := noise.get_seamless_image(SIDE, SIDE)
	var heights := PackedFloat32Array()
	for y in SIDE:
		for x in SIDE:
			heights.append(smoothstep(0.0, flat_from, source.get_pixel(x, y).r))
	var image := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGB8)
	for y in SIDE:
		for x in SIDE:
			var dx := heights[y * SIDE + (x + 1) % SIDE] - heights[y * SIDE + (x + SIDE - 1) % SIDE]
			var dy := heights[(y + 1) % SIDE * SIDE + x] - heights[(y + SIDE - 1) % SIDE * SIDE + x]
			image.set_pixel(x, y, Color(0.5 + dx * 2.0, 0.5 + dy * 2.0, heights[y * SIDE + x]))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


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
	color.a = 1.0 - glow
	_colors.append_array([color, color, color])
	var shine := Vector2(surface.x, surface.y)
	var pattern := Vector2(surface.z, surface.w)
	_shine.append_array([shine, shine, shine])
	_pattern.append_array([pattern, pattern, pattern])
	_motion.append_array([bone, sway, bone, sway, bone, sway])


## Треугольник выпуклой части: сам разворачивается наружу от её центра.
func tri_out(a: Vector3, b: Vector3, c: Vector3, center: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot((a + b + c) / 3.0 - center) < 0.0:
		tri(a, c, b, color)
	else:
		tri(a, b, c, color)


## Тело вращения. profile: точки (радиус, высота) снизу вверх. colors и surfaces: по одному на пояс.
func lathe(profile: Array, sides: int, colors: Array, surfaces := []) -> void:
	for ring in profile.size() - 1:
		if not surfaces.is_empty():
			surface = surfaces[mini(ring, surfaces.size() - 1)]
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


## Полотнище вдоль оси X, свободный край полощется. tail: какую долю высоты оставить на конце.
func banner(size: Vector2, color: Color, tail := 1.0, strips := 6) -> void:
	for i in strips:
		var u := float(i) / strips
		var v := float(i + 1) / strips
		var hu := size.y / 2.0 * lerpf(1.0, tail, u)
		var hv := size.y / 2.0 * lerpf(1.0, tail, v)
		var corners := [Vector3(u * size.x, hu, 0), Vector3(v * size.x, hv, 0), Vector3(v * size.x, -hv, 0), Vector3(u * size.x, -hu, 0)]
		var pull := [u, v, v, u]
		for order: Array in [[0, 1, 2], [0, 2, 3], [0, 2, 1], [0, 3, 2]]:
			tri(corners[order[0]], corners[order[1]], corners[order[2]], color)
			for k in 3:
				_motion[_motion.size() - 5 + k * 2] = pull[order[k]]


func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _shine
	arrays[Mesh.ARRAY_TEX_UV2] = _pattern
	var result := ArrayMesh.new()
	arrays[Mesh.ARRAY_CUSTOM0] = _motion
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	result.surface_set_material(0, material())
	return result


func _vary(color: Color, amount: float) -> Color:
	var k := 1.0 + rng.randf_range(-amount, amount)
	return Color(color.r * k, color.g * k, color.b * k)
