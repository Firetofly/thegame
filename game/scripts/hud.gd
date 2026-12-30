extends CanvasLayer
## Кнопки и надписи. Сам ничего не решает: сообщает о нажатиях сигналами.

signal build_pressed(kind: String)
signal upgrade_pressed
signal sell_pressed
signal wave_pressed
signal pause_pressed
signal speed_pressed
signal restart_pressed
signal quality_pressed
signal preview_changed(kind: String)

const Battle = preload("res://scripts/battle.gd")
const Look = preload("res://scripts/look.gd")
const Icon = preload("res://scripts/icon.gd")
const KINDS: Array[String] = ["gunner", "emp", "mortar"]

var _battle: Battle
var _story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story.json"))
var _intro := true ## показано вступление, а не итог партии
var _radio: PanelContainer ## голос в эфире в начале волны
var _radio_from: Label
var _radio_label: Label
var _radio_wave := 0
var _radio_left := 0.0
var _root: Control
var _lives: Label
var _coins: Label
var _wave: Label
var _pause: Button
var _speed: Button
var _quality: Button
var _call: Button
var _next: HBoxContainer
var _next_wave := -1
var _hint: PanelContainer
var _hint_label: Label
var _popup: PanelContainer
var _popup_slot := -1
var _build_buttons := {}
var _upgrade: Button
var _overlay: ColorRect
var _overlay_title: Label
var _overlay_text: Label
var _overlay_button: Button


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _make_theme()
	add_child(_root)
	_make_top_bar()
	_make_wave_corner()
	_make_hint()
	_make_radio()
	_make_overlay()


func setup(battle: Battle) -> void:
	_battle = battle
	_next_wave = -1
	close_popup()
	_overlay.hide()
	_radio.hide()
	_radio_wave = 0
	if _intro:
		_overlay_title.text = _story.title
		_overlay_text.text = _story.intro
		_overlay_button.text = "Защищать"
		_overlay.show()


# --- Обновление каждый кадр ---

func refresh(paused: bool, fast: bool, rich: bool) -> void:
	_lives.text = str(_battle.lives)
	_coins.text = str(_battle.coins)
	_wave.text = "Волна %d из %d" % [_battle.wave, _battle.rules.waves.size()]
	_pause.text = "Продолжить" if paused else "Пауза"
	_speed.text = "Скорость ×2" if fast else "Скорость ×1"
	_quality.text = "Графика: красивая" if rich else "Графика: простая"
	_hint_label.text = "Пауза. Нажми пробел, чтобы продолжить" if paused else "Щёлкни по площадке с плюсом"
	_hint.visible = paused or (_battle.towers.is_empty() and _popup_slot < 0 and _battle.wave == 0)
	_refresh_wave_corner()
	_refresh_radio(paused)
	for kind: String in _build_buttons:
		_build_buttons[kind].disabled = _battle.coins < int(_battle.rules.towers[kind].cost)
	if _upgrade != null and _battle.towers.has(_popup_slot):
		var cost := _battle.upgrade_cost(_popup_slot)
		_upgrade.disabled = cost == 0 or _battle.coins < cost


func _refresh_radio(paused: bool) -> void:
	if _battle.wave != _radio_wave and _battle.wave > 0:
		_radio_wave = _battle.wave
		var line: Dictionary = _story.waves[_radio_wave - 1]
		_radio_from.text = line.from
		_radio_from.add_theme_color_override("font_color", Look.LINE if line.from == "Куратор" else Look.HEART)
		_radio_label.text = line.text
		_radio_left = 8.0
		_radio.show()
		_radio.reset_size()
	if not paused:
		_radio_left -= get_process_delta_time()
	if _radio_left <= 0.0:
		_radio.hide()


func _refresh_wave_corner() -> void:
	var has_next: bool = _battle.wave < _battle.rules.waves.size() and not _battle.is_over()
	_call.get_parent().get_parent().visible = has_next
	if not has_next:
		return
	_call.disabled = not _battle.can_call_wave()
	if _battle.wave == 0:
		_call.text = "Начать"
	elif _battle.can_call_wave():
		_call.text = "Через %d с · сейчас +%d" % [ceili(_battle.break_left), _battle.early_bonus()]
	else:
		_call.text = "Враги выходят"
	if _next_wave != _battle.wave:
		_next_wave = _battle.wave
		_clear(_next)
		var counts := {}
		for group: Dictionary in _battle.rules.waves[_battle.wave]:
			counts[group.type] = counts.get(group.type, 0) + int(group.count)
		_next.add_child(_label("Дальше:", 18, Look.MUTED))
		for kind: String in counts:
			var icon := Icon.new(kind, 34)
			_next.add_child(icon)
			_next.add_child(_label("×%d" % counts[kind], 18, Look.PAPER))


# --- Окошко у площадки ---

## at_slot: где площадка видна на экране.
func open_popup(slot: int, at_slot: Vector2) -> void:
	close_popup()
	_popup_slot = slot
	_popup = PanelContainer.new()
	_root.add_child(_popup)
	_root.move_child(_popup, _overlay.get_index())
	if _battle.towers.has(slot):
		_fill_tower_popup(slot)
	else:
		_fill_build_popup()
	_popup.reset_size()
	var box := _popup.size
	var above := 96.0 if _battle.towers.has(slot) else 44.0
	var at := at_slot + Vector2(-box.x / 2.0, -box.y - above)
	if at.y < 66.0:
		at.y = at_slot.y + 44.0
	_popup.position = Vector2(clampf(at.x, 10.0, 1270.0 - box.x), at.y)


func close_popup() -> void:
	if _popup != null:
		_popup.queue_free()
	_popup = null
	_popup_slot = -1
	_build_buttons.clear()
	_upgrade = null
	preview_changed.emit("")


func _fill_build_popup() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_popup.add_child(row)
	for i in KINDS.size():
		var kind := KINDS[i]
		var data: Dictionary = _battle.rules.towers[kind]
		var button := Button.new()
		button.custom_minimum_size = Vector2(166, 172)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void: build_pressed.emit(kind))
		button.mouse_entered.connect(func() -> void: preview_changed.emit(kind))
		button.mouse_exited.connect(func() -> void: preview_changed.emit(""))
		var column := VBoxContainer.new()
		column.set_anchors_preset(Control.PRESET_FULL_RECT)
		column.offset_top = 8
		column.offset_bottom = -6
		column.offset_left = 6
		column.offset_right = -6
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 2)
		button.add_child(column)
		var icon := Icon.new(kind, 60)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(icon)
		column.add_child(_centered(data.name, 19, Look.PAPER))
		var about := _centered(data.about, 15, Look.MUTED)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(about)
		var price := HBoxContainer.new()
		price.alignment = BoxContainer.ALIGNMENT_CENTER
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price.add_child(Icon.new("coin", 18))
		price.add_child(_label("%d" % int(data.cost), 18, Look.COIN))
		price.add_child(_label("[%d]" % (i + 1), 15, Look.MUTED))
		column.add_child(price)
		row.add_child(button)
		_build_buttons[kind] = button


func _fill_tower_popup(slot: int) -> void:
	var tower: Battle.Tower = _battle.towers[slot]
	var data: Dictionary = _battle.rules.towers[tower.kind]
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_popup.add_child(column)
	column.add_child(_label("%s, уровень %d" % [data.name, tower.level], 20, Look.PAPER))
	var cost := _battle.upgrade_cost(slot)
	var now := roundi(_battle.damage_of(tower.kind, tower.level))
	var stats := "Урон %d" % now
	if cost > 0:
		stats += " → %d, дальность +%d%%" % [roundi(_battle.damage_of(tower.kind, tower.level + 1)),
			roundi((_battle.rules.upgrades.range_factor - 1.0) * 100.0)]
	column.add_child(_label(stats, 17, Look.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	_upgrade = _button("Улучшить за %d [E]" % cost if cost > 0 else "Лучший уровень", func() -> void: upgrade_pressed.emit())
	row.add_child(_upgrade)
	row.add_child(_button("Продать за %d" % _battle.sell_price(slot), func() -> void: sell_pressed.emit()))


# --- Вступление и конец партии ---

func intro_open() -> bool:
	return _intro and _overlay.visible


func close_intro() -> void:
	_intro = false
	_overlay.hide()


func show_result(won: bool) -> void:
	close_popup()
	_radio.hide()
	_overlay_title.text = _story.won_title if won else _story.lost_title
	if won:
		_overlay_text.text = _story.won + "\n\nОсталось жизней: %d из %d." % [_battle.lives, int(_battle.rules.base_lives)]
	else:
		_overlay_text.text = _story.lost + "\n\nВолна %d из %d." % [_battle.wave, _battle.rules.waves.size()]
	_overlay_button.text = "Сыграть ещё раз"
	_intro = false
	_overlay.show()


# --- Сборка экрана ---

func _make_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var style := _box(Look.INK, 0)
	style.content_margin_left = 20
	style.content_margin_right = 12
	bar.add_theme_stylebox_override("panel", style)
	_root.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	bar.add_child(row)
	row.add_child(Icon.new("heart", 28))
	_lives = _label("", 24, Look.PAPER)
	_lives.custom_minimum_size.x = 56
	row.add_child(_lives)
	row.add_child(Icon.new("coin", 28))
	_coins = _label("", 24, Look.PAPER)
	_coins.custom_minimum_size.x = 90
	row.add_child(_coins)
	_wave = _label("", 22, Look.PAPER)
	_wave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_wave)
	_quality = _button("", func() -> void: quality_pressed.emit())
	_quality.custom_minimum_size.x = 200
	row.add_child(_quality)
	_speed = _button("", func() -> void: speed_pressed.emit())
	_speed.custom_minimum_size.x = 150
	row.add_child(_speed)
	_pause = _button("", func() -> void: pause_pressed.emit())
	_pause.custom_minimum_size.x = 140
	row.add_child(_pause)
	row.add_child(_button("Заново", func() -> void: restart_pressed.emit()))


func _make_wave_corner() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -14
	panel.offset_bottom = -12
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	_next = HBoxContainer.new()
	_next.add_theme_constant_override("separation", 8)
	column.add_child(_next)
	_call = _button("", func() -> void: wave_pressed.emit())
	_call.custom_minimum_size = Vector2(236, 42)
	_call.add_theme_stylebox_override("normal", _box(Look.GOOD, 5))
	_call.add_theme_stylebox_override("hover", _box(Look.GOOD.lightened(0.15), 5))
	column.add_child(_call)


func _make_hint() -> void:
	_hint = PanelContainer.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.position = Vector2(14, 660)
	_hint_label = _label("", 19, Look.PAPER)
	_hint.add_child(_hint_label)
	_root.add_child(_hint)


func _make_radio() -> void:
	_radio = PanelContainer.new()
	_radio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radio.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_radio.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_radio.offset_left = 14
	_radio.offset_bottom = -66
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	_radio.add_child(column)
	_radio_from = _label("", 15, Look.LINE)
	column.add_child(_radio_from)
	_radio_label = _label("", 18, Look.PAPER)
	_radio_label.custom_minimum_size.x = 430
	_radio_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_radio_label)
	_root.add_child(_radio)
	_radio.hide()


func _make_overlay() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(Look.INK, 0.8)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)
	_overlay_title = _centered("", 56, Look.LINE)
	column.add_child(_overlay_title)
	_overlay_text = _centered("", 22, Look.PAPER)
	column.add_child(_overlay_text)
	_overlay_button = _button("", func() -> void:
		if _intro:
			close_intro()
		else:
			restart_pressed.emit())
	_overlay_button.custom_minimum_size = Vector2(240, 52)
	_overlay_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_overlay_button)
	_overlay.hide()


func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 18
	theme.set_stylebox("panel", "PanelContainer", _box(Look.INK, 6, Look.LINE))
	theme.set_stylebox("normal", "Button", _box(Look.PANEL, 5, Color(Look.LINE, 0.35)))
	theme.set_stylebox("hover", "Button", _box(Look.PANEL.lightened(0.14), 5, Look.LINE))
	theme.set_stylebox("pressed", "Button", _box(Look.PANEL.darkened(0.3), 5))
	theme.set_stylebox("disabled", "Button", _box(Color("151b33"), 5))
	theme.set_color("font_color", "Button", Look.PAPER)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color("6d7ba0"))
	return theme


func _box(color: Color, corner: int, line := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(corner)
	if line.a > 0.0:
		box.border_color = line
		box.set_border_width_all(1)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _centered(text: String, font_size: int, color: Color) -> Label:
	var label := _label(text, font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
