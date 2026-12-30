extends RefCounted
## Скелет: кости с суставами и движения, посчитанные один раз при запуске.
## Каждое движение (clip) записано в текстуру: строка это кадр, на кость три точки.
## Шейдер rig читает её сам, поэтому толпа живых врагов рисуется теми же вызовами, что и неподвижная.

const Shape = preload("res://scripts/models/shape.gd")

var material: ShaderMaterial
var _index := {} ## имя кости -> номер
var _parents: Array[int] = []
var _rest: Array[Vector3] = [] ## сустав в осях родителя
var _now: Array[Transform3D] = []
var _ready: Array[bool] = []
var _clips := {} ## имя -> [первая строка, кадров]
var _rows: Array[PackedFloat32Array] = []


## Родитель добавляется раньше ребёнка.
func bone(title: String, parent: String, joint: Vector3) -> void:
	_index[title] = _parents.size()
	_parents.append(_index.get(parent, -1))
	_rest.append(joint)


func id(title: String) -> int:
	return _index[title]


# --- Поза: вызывать от родителей к детям ---

## Где сейчас кость в осях модели. Не тронутая в этом кадре едет за родителем.
func find(title: String) -> Transform3D:
	return _find(_index[title])


## Поворот и сдвиг относительно родителя.
func turn(title: String, euler: Vector3, shift := Vector3.ZERO) -> void:
	var i: int = _index[title]
	_put(i, _joint(i) * Transform3D(Basis.from_euler(euler), shift))


## Поворот в осях модели: родитель на него не влияет.
func face(title: String, euler: Vector3) -> void:
	var i: int = _index[title]
	_put(i, Transform3D(Basis.from_euler(euler), _joint(i).origin))


## Сгибает две кости так, чтобы конец второй попал в target. pole: куда смотрит колено или локоть.
func reach(upper: String, lower: String, length: float, target: Vector3, pole: Vector3) -> void:
	var start := _joint(_index[upper]).origin
	var first := _rest[_index[lower]].length()
	var way := target - start
	var far := clampf(way.length(), absf(first - length) + 0.002, first + length - 0.002)
	way = way.normalized()
	var side := (pole - way * pole.dot(way)).normalized()
	var bend := acos(clampf((first * first + far * far - length * length) / (2.0 * first * far), -1.0, 1.0))
	var hinge := way.cross(side)
	var knee := start + (way * cos(bend) + side * sin(bend)) * first
	_put(_index[upper], Transform3D(_along((start - knee).normalized(), hinge), start))
	_put(_index[lower], Transform3D(_along((knee - start - way * far).normalized(), hinge), knee))


## Натягивает верёвку или тетиву: деталь длиной 1 вдоль оси Y ложится от from до to.
func stretch(title: String, from: Vector3, to: Vector3) -> void:
	var way := to - from
	var y := way.normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.UP).normalized()
	_put(_index[title], Transform3D(Basis(x, way, x.cross(y)), from))


## Прячет деталь (size 0) или меняет её размер.
func resize(title: String, size: float) -> void:
	var i: int = _index[title]
	var where := _find(i)
	_put(i, Transform3D(where.basis.scaled(Vector3.ONE * maxf(size, 0.001)), where.origin))


# --- Запись движений ---

## pose(t) ставит кости для момента t от 0 до 1.
func clip(title: String, frames: int, pose: Callable) -> void:
	_clips[title] = [_rows.size(), frames]
	for frame in frames + 1:
		_now.resize(_parents.size())
		_ready.resize(_parents.size())
		_ready.fill(false)
		pose.call(float(frame) / maxi(frames, 1))
		var row := PackedFloat32Array()
		for i in _parents.size():
			var w := _find(i)
			row.append_array([w.basis.x.x, w.basis.y.x, w.basis.z.x, w.origin.x,
				w.basis.x.y, w.basis.y.y, w.basis.z.y, w.origin.y,
				w.basis.x.z, w.basis.y.z, w.basis.z.z, w.origin.z])
		_rows.append(row)


## flash: цвет вспышки от удара, rim: цвет кромки. По кромке видно, свой это или враг.
func finish(flash := Color.WHITE, rim := Color("66ffe6")) -> void:
	var data := PackedFloat32Array()
	for row in _rows:
		data.append_array(row)
	var image := Image.create_from_data(_parents.size() * 3, _rows.size(), false, Image.FORMAT_RGBAF, data.to_byte_array())
	material = ShaderMaterial.new()
	material.shader = preload("res://shaders/rig.gdshader")
	material.set_shader_parameter("bones", ImageTexture.create_from_image(image))
	material.set_shader_parameter("flash_color", flash)
	material.set_shader_parameter("rim_color", rim)
	Shape.add_patterns(material)
	_rows.clear()


## Строка текстуры для момента t движения.
func at(title: String, t: float) -> float:
	return _clips[title][0] + clampf(t, 0.0, 1.0) * _clips[title][1]


## Числа копии для шейдера: лёд, вспышка, основная поза, вторая поза и её доля.
static func data(ice: float, flash: float, pose: float, other := 0.0, share := 0.0) -> Color:
	return Color(floorf(ice * 30.0) + clampf(flash, 0.0, 0.98), pose, other, share)


func _put(i: int, where: Transform3D) -> void:
	_now[i] = where
	_ready[i] = true


func _find(i: int) -> Transform3D:
	if not _ready[i]:
		_put(i, _joint(i))
	return _now[i]


func _joint(i: int) -> Transform3D:
	var parent := Transform3D.IDENTITY if _parents[i] < 0 else _find(_parents[i])
	return parent * Transform3D(Basis.IDENTITY, _rest[i])


static func _along(y: Vector3, z: Vector3) -> Basis:
	return Basis(y.cross(z), y, z)
