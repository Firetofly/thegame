extends Node2D
## Связывает правила боя, картинку и кнопки. Здесь же мышь и клавиши.

const Battle = preload("res://scripts/battle.gd")
const STEP := 1.0 / 60.0

var battle: Battle
var paused := false
var fast := false
var rich := true ## красивая графика; на слабой видеокарте игрок переключит на простую
var _clock := 0.0

@onready var _field: Node3D = $Field
@onready var _hud: CanvasLayer = $Hud


func _ready() -> void:
	$Level.hide()
	_hud.build_pressed.connect(_build)
	_hud.upgrade_pressed.connect(_upgrade)
	_hud.sell_pressed.connect(_sell)
	_hud.wave_pressed.connect(func() -> void: battle.call_wave())
	_hud.pause_pressed.connect(_toggle_pause)
	_hud.speed_pressed.connect(func() -> void: fast = not fast)
	_hud.restart_pressed.connect(start)
	_hud.quality_pressed.connect(_toggle_quality)
	_hud.preview_changed.connect(func(kind: String) -> void: _field.preview_kind = kind)
	start()


func start() -> void:
	var slots := PackedVector2Array()
	for marker: Node2D in $Level/Slots.get_children():
		slots.append(marker.position)
	battle = Battle.new(Battle.load_rules(), $Level/Road.curve, slots)
	battle.finished.connect(func(won: bool) -> void:
		_select(-1)
		_hud.show_result(won))
	paused = false
	_clock = 0.0
	_field.setup(battle)
	_hud.setup(battle)


func _process(dt: float) -> void:
	if not paused:
		var speed := 2.0 if fast else 1.0
		# После подвисания не проматываем бой рывком
		_clock += minf(dt, 0.1) * speed
		while _clock >= STEP:
			_clock -= STEP
			battle.step(STEP)
		_field.advance(minf(dt, 0.1) * speed)
	_field.set_flow(0.0 if paused else (2.0 if fast else 1.0))
	_hud.refresh(paused, fast, rich)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and battle != null and battle.state == Battle.State.RUNNING:
		paused = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_field.hovered_slot = _field.slot_at(event.position)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_select(_field.slot_at(event.position))
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_select(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(event.position, 0.88)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(event.position, 1.0 / 0.88)
	elif event is InputEventPanGesture: # два пальца на тачпаде Mac
		_zoom(event.position, clampf(1.0 + event.delta.y * 0.04, 0.8, 1.25))
	elif event is InputEventMagnifyGesture: # щипок
		_zoom(event.position, clampf(1.0 / event.factor, 0.8, 1.25))
	elif event is InputEventKey and event.pressed and not event.echo:
		_on_key(event.physical_keycode)


func _on_key(key: Key) -> void:
	if _hud.intro_open():
		if key == KEY_SPACE or key == KEY_ENTER:
			_hud.close_intro()
		return
	match key:
		KEY_1: _build("gunner")
		KEY_2: _build("emp")
		KEY_3: _build("mortar")
		KEY_E: _upgrade()
		KEY_ESCAPE: _select(-1)
		KEY_SPACE: _toggle_pause()
		KEY_F: fast = not fast
		KEY_N: battle.call_wave()
		KEY_G: _toggle_quality()


func _zoom(point: Vector2, factor: float) -> void:
	_select(-1)
	_field.zoom(point, factor)


func _toggle_quality() -> void:
	rich = not rich
	_field.set_rich(rich)


func _toggle_pause() -> void:
	if not battle.is_over():
		paused = not paused


func _select(slot: int) -> void:
	if battle.is_over():
		slot = -1
	_field.selected_slot = slot
	if slot >= 0:
		_hud.open_popup(slot, _field.screen_of(slot))
	else:
		_hud.close_popup()


func _build(kind: String) -> void:
	if _field.selected_slot >= 0 and battle.build(_field.selected_slot, kind):
		_select(-1)


func _upgrade() -> void:
	var slot: int = _field.selected_slot
	if battle.towers.has(slot) and battle.upgrade(slot):
		_select(slot)


func _sell() -> void:
	if battle.towers.has(_field.selected_slot):
		battle.sell(_field.selected_slot)
		_select(-1)
