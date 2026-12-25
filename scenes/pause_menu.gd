extends Control
## Entered from gameplay only. Other modals own their own Escape handling.
const UI = preload("res://scenes/ember_ui.gd")
const GUIDES := [
	["WASD   /   Shift", "Движение и бег"],
	["Пробел", "Прыжок"],
	["Левая кнопка", "Удар или установка"],
	["Правая кнопка", "Отменить строительство"],
	["3–9, 0", "Установка или улучшение"],
	["C   /   1–2", "Колесо строительства / ограды"],
	["Колесо мыши / R", "Поворот · с Shift точнее"],
	["У (E)", "Починить постройку"],
	["Й (Q)", "Разобрать за 0,5 секунды"],
	["Z   /   X", "Мощь или контроль"],
	["Tab", "Книга рецептов"],
	["F3", "Инженерное меню"],
]
var g: Node3D
var opened := false
var old_mouse: Input.MouseMode
var panel := Panel.new()
var actions := VBoxContainer.new()
var question := VBoxContainer.new()
var prompt := Label.new()
var stats: Label
var resume_button: Button
var sound_button: Button
var sliders := {}
var volume_changed := false
var restart_button: Button
var menu_button: Button
var confirm_button: Button
var cancel_button: Button
var restart := false

func _label(caption: String, at: Vector2, px: int, tint: Color, display := false) -> Label:
	var label := Label.new()
	label.text = caption
	label.position = at
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", tint)
	if display: label.add_theme_font_override("font", UI.DISPLAY)
	panel.add_child(label)
	return label

func _stack(stack: VBoxContainer) -> void:
	panel.add_child(stack)
	stack.position = Vector2(42,180)
	stack.size.x = 280
	stack.add_theme_constant_override("separation", 13)

func _action(stack: VBoxContainer, title: String, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = title
	UI.button(button,primary,18)
	button.custom_minimum_size.y = 42 if stack==actions else 52
	stack.add_child(button)
	button.pressed.connect(callback)
	return button

func _volume(group: String, caption: String) -> void:
	var row := HBoxContainer.new()
	actions.add_child(row)
	row.custom_minimum_size.y = 24
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 100
	label.add_theme_font_size_override("font_size",16)
	label.add_theme_color_override("font_color",UI.TEXT)
	row.add_child(label)
	var slider := HSlider.new()
	sliders[group] = slider
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slider.value = g.siege_audio.levels[group]
	slider.add_theme_stylebox_override("slider",UI.box(UI.LINE,UI.LINE,3,0,3,0))
	for key in ["grabber_area","grabber_area_highlight"]:
		slider.add_theme_stylebox_override(key,UI.box(UI.GOLD,UI.GOLD,3,0,3,0))
	row.add_child(slider)
	var amount := Label.new()
	amount.custom_minimum_size.x = 49
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.add_theme_color_override("font_color",UI.MINT)
	amount.add_theme_font_size_override("font_size",16)
	amount.text = "%d%%" % slider.value
	row.add_child(amount)
	slider.value_changed.connect(func(value: float):
		amount.text = "%d%%" % value
		g.siege_audio.set_level(group,roundi(value))
		volume_changed = true)

func setup(live: Node3D) -> void:
	name = "PauseMenu"
	g = live
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	set_process_input(false)
	panel.add_theme_stylebox_override("panel",UI.box(Color(UI.INK,.99),UI.GOLD.darkened(.32),16))
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -465
	panel.offset_right = 465
	panel.offset_top = -266
	panel.offset_bottom = 266
	_label("EMBERWATCH",Vector2(42,38),20,UI.GOLD,true)
	_label("ПАУЗА",Vector2(40,66),48,UI.TEXT,true)
	stats = _label("",Vector2(42,132),16,UI.MINT)
	_stack(actions)
	actions.add_theme_constant_override("separation",6)
	resume_button = _action(actions,"Продолжить",close_menu,true)
	sound_button = _action(actions,"",_toggle_sound)
	_volume("effects","Эффекты")
	_volume("nature","Окружение")
	_volume("music","Музыка")
	restart_button = _action(actions,"Начать заново",_ask.bind(true))
	menu_button = _action(actions,"Главное меню",_ask.bind(false))
	_stack(question)
	prompt.add_theme_font_size_override("font_size",18)
	prompt.add_theme_color_override("font_color",UI.TEXT)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.custom_minimum_size.y = 92
	question.add_child(prompt)
	cancel_button = _action(question,"Отмена",_cancel,true)
	confirm_button = _action(question,"",_confirm)
	_label("Esc   ·   Назад",Vector2(42,466),16,UI.MUTED)
	var divider := ColorRect.new()
	divider.color = UI.LINE
	divider.position = Vector2(362,39)
	divider.size = Vector2(1,454)
	panel.add_child(divider)
	_label("УПРАВЛЕНИЕ",Vector2(402,38),24,UI.GOLD,true)
	for i in GUIDES.size():
		var y := 90 + i*36
		_label(GUIDES[i][0],Vector2(402,y),17,UI.MINT)
		_label(GUIDES[i][1],Vector2(589,y),17,UI.TEXT)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#061017b5"))

func open_menu() -> void:
	if opened or get_tree().paused or not g.play_focused: return
	old_mouse = Input.mouse_mode
	if g.engineering and g.engineering.alt_cursor:
		old_mouse = Input.MOUSE_MODE_CAPTURED
		g.engineering.alt_cursor = false
	g.cancel_melee_input()
	g.build.cancel_dismantle()
	opened = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	stats.text = "Натиск %02d   ·   Побеждено %d" % [g.siege.wave,g.arcade_horde.total_kills]
	_update_sound()
	show()
	_cancel()
	set_process_input(true)

func close_menu() -> void:
	if not opened: return
	if volume_changed:
		g.siege_audio.save_levels()
		volume_changed = false
	opened = false
	set_process_input(false)
	get_viewport().gui_release_focus()
	hide()
	get_tree().paused = false
	Input.mouse_mode = old_mouse

func _ask(again: bool) -> void:
	restart = again
	prompt.text = ("Начать заново?" if restart else "Выйти в главное меню?") + "\nПрогресс текущего забега будет потерян."
	confirm_button.text = "Начать заново" if restart else "Выйти в меню"
	actions.hide()
	question.show()
	cancel_button.grab_focus()

func _cancel() -> void:
	question.hide()
	actions.show()
	resume_button.grab_focus()

func _confirm() -> void:
	if not opened or not question.visible: return
	close_menu()
	if restart: g.restart_fort.emit(false)
	else: g.return_to_menu.emit()

func _toggle_sound() -> void:
	g.siege_audio.toggle()
	_update_sound()

func _update_sound() -> void:
	sound_button.text = "Включить звук" if g.siege_audio.muted else "Выключить звук"

func _input(event: InputEvent) -> void:
	if not event is InputEventKey: return
	if event.physical_keycode != KEY_ESCAPE and event.keycode != KEY_ESCAPE: return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo: return
	if question.visible: _cancel()
	else: close_menu()

func _exit_tree() -> void:
	if opened: close_menu()
