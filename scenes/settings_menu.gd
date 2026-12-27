extends CenterContainer
## Same panel for the title and pause screens. Each host keeps its own
## navigation, and only the active game owns a spatial audio mixer.
signal closed
signal exit_requested
signal audio_changed
signal language_changed
signal clicked(primary: bool)

const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const AUDIO = preload("res://scenes/siege_audio.gd")
const LENS = preload("res://scenes/frontier_lens.gd")
const EFFECTS := ["Выкл.", "Чётко", "Кино"]
const EFFECT_HINTS := [
	"Отключить экранные эффекты для снижения нагрузки на видеокарту.",
	"Цветокоррекция и отклик на удары без размытия.",
	"Мягкое свечение, эффект ударной волны и размытие фона за картами."
]
const GRAPHICS_PATH := "user://graphics.cfg"
const MSAA_MODES := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
const RENDER_SCALES := [1.0, 1.25]

var graphics_path := GRAPHICS_PATH
var audio_path := AUDIO.VOLUME_FILE
var sliders := {}
var sound_button: Button
var _amounts := {}
var _mixer: Node3D
var _volume_changed := false
var _mute_changed := false

# Read disk preferences once at startup. Opening settings during a run must
# leave the active mixer, renderer and current language intact.
func load_preferences() -> void:
	AUDIO.read_levels(audio_path)
	var config := ConfigFile.new()
	var mode := Viewport.MSAA_2X
	var render_scale := 1.0
	LENS.quality = LENS.Quality.CINEMA
	if config.load(graphics_path) == OK:
		var saved: Variant = config.get_value("graphics", "msaa_3d", mode)
		if saved is int and saved in MSAA_MODES:
			mode = saved
		var lens: Variant = config.get_value("graphics","effects",LENS.quality)
		if lens is int and lens >= 0 and lens < EFFECTS.size():
			LENS.quality = lens
		var saved_scale: Variant = config.get_value("graphics", "scaling_3d_scale", render_scale)
		if (saved_scale is float or saved_scale is int) and saved_scale in RENDER_SCALES:
			render_scale = float(saved_scale)
	var language: Variant = config.get_value("interface","language",LANG.DEFAULT)
	LANG.select(language if language is String else LANG.DEFAULT)
	get_viewport().msaa_3d = mode
	get_viewport().scaling_3d_scale = render_scale


func setup(mixer: Node3D = null) -> void:
	name = "SettingsOverlay"
	_mixer = mixer
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	set_process_input(false)
	var panel := PanelContainer.new()
	panel.name = "Graphics"
	panel.add_theme_stylebox_override("panel",UI.oak_box(32,26))
	panel.custom_minimum_size.x = 746
	add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",14)
	panel.add_child(stack)
	var title := _label("НАСТРОЙКИ",32,UI.TEXT)
	title.add_theme_font_override("font",UI.heading())
	stack.add_child(title)
	stack.add_child(_rule(Vector2(0,2)))

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",24)
	stack.add_child(columns)
	_build_general(_column(columns))
	columns.add_child(_rule(Vector2(1,0)))
	_build_audio(_column(columns))

	stack.add_child(_rule(Vector2(0,1)))
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",24)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(footer)
	var back := _button("Назад   ·   Esc",true,20)
	back.name = "Back"
	back.custom_minimum_size.x = 286
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(close)
	footer.add_child(back)
	if _mixer:
		var exit := Button.new()
		exit.name = "ExitGame"
		exit.text = "Выйти из игры"
		UI.button(exit,false,20,false,true)
		exit.custom_minimum_size.x = 286
		exit.pressed.connect(func(): exit_requested.emit())
		footer.add_child(exit)
	_sync()

func _rule(minimum: Vector2) -> ColorRect:
	var rule := ColorRect.new()
	rule.color = UI.LINE
	rule.custom_minimum_size = minimum
	return rule

func _column(parent: HBoxContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",10)
	parent.add_child(column)
	return column

func _build_general(stack: VBoxContainer) -> void:
	var languages := _row(stack, "Язык")
	var group := ButtonGroup.new()
	for code in LANG.CODES:
		var caption := "Русский" if code == "ru" else "English"
		var button := _choice("Language_" + code, caption, group)
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.pressed.connect(_set_language.bind(code))
		languages.add_child(button)

	var msaa_row := _row(stack, "Сглаживание 3D")
	var msaa_group := ButtonGroup.new()
	var labels := ["Выкл.", "MSAA 2×", "MSAA 4×"]
	for i in MSAA_MODES.size():
		var button := _choice("MSAA%d" % i, labels[i], msaa_group)
		button.pressed.connect(_set_msaa.bind(MSAA_MODES[i]))
		msaa_row.add_child(button)

	var scale_row := _row(stack, "Масштаб рендера 3D")
	var scale_group := ButtonGroup.new()
	for factor in RENDER_SCALES:
		var percent := roundi(factor * 100)
		var button := _choice("RenderScale%d" % percent, "%d%%" % percent, scale_group)
		button.tooltip_text = "Исходное разрешение 3D" if factor == 1.0 else "Более гладкие контуры. Повышает нагрузку на видеокарту. Размер интерфейса сохраняется."
		button.pressed.connect(_set_render_scale.bind(factor))
		scale_row.add_child(button)

	var effects := _row(stack, "Эффекты экрана")
	var effects_group := ButtonGroup.new()
	for i in EFFECTS.size():
		var button := _choice("Effects%d" % i,EFFECTS[i],effects_group)
		button.tooltip_text = EFFECT_HINTS[i]
		button.pressed.connect(_set_effects.bind(i))
		effects.add_child(button)

func _build_audio(stack: VBoxContainer) -> void:
	var sound := _row(stack, "Звук")
	sound_button = _button("",false,17)
	sound_button.name = "Mute"
	sound_button.custom_minimum_size.y = 39
	sound_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sound_button.pressed.connect(_toggle_sound)
	sound.add_child(sound_button)
	_volume(stack,"effects","Эффекты")
	_volume(stack,"nature","Окружение")
	_volume(stack,"music","Музыка")

func _volume(stack: VBoxContainer, group: String, caption: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",9)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(row)
	var label := _label(caption,17,UI.TEXT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.custom_minimum_size.x = 96
	row.add_child(label)
	var slider := HSlider.new()
	slider.name = group
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.slider(slider)
	row.add_child(slider)
	var amount := _label("",17,UI.MINT)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.custom_minimum_size.x = 48
	row.add_child(amount)
	sliders[group] = slider
	_amounts[group] = amount
	slider.value_changed.connect(_change_volume.bind(group))

func _change_volume(value: float, group: String) -> void:
	var level := roundi(value)
	if _mixer:
		_mixer.set_level(group,level)
	else:
		AUDIO.levels[group] = level
	_amounts[group].text = "%d%%" % level
	_volume_changed = true
	audio_changed.emit()

func _toggle_sound() -> void:
	if _mixer:
		_mixer.toggle()
	else:
		AUDIO.muted_for_run = not AUDIO.muted_for_run
	_mute_changed = true
	_update_sound()
	audio_changed.emit()

func _update_sound() -> void:
	sound_button.text = "Включить звук" if AUDIO.muted_for_run else "Выключить звук"

func _sync() -> void:
	# The other host or F5 may have changed these since the panel was last open.
	_update_sound()
	for group in sliders:
		sliders[group].set_value_no_signal(AUDIO.levels[group])
		_amounts[group].text = "%d%%" % AUDIO.levels[group]
	for i in EFFECTS.size():
		_select("Effects%d" % i, LENS.quality == i)
	for code in LANG.CODES:
		_select("Language_" + code, LANG.current == code)
	for i in MSAA_MODES.size():
		_select("MSAA%d" % i, get_viewport().msaa_3d == MSAA_MODES[i])
	for factor in RENDER_SCALES:
		_select("RenderScale%d" % roundi(factor*100), is_equal_approx(get_viewport().scaling_3d_scale,factor))

func _select(id: String, selected: bool) -> void:
	var button := find_child(id,true,false) as Button
	button.button_pressed = selected

func open() -> void:
	_sync()
	show()
	set_process_input(true)
	find_child("Language_" + LANG.current,true,false).grab_focus()

func close() -> void:
	if not visible: return
	_flush_audio()
	set_process_input(false)
	hide()
	closed.emit()

func _flush_audio() -> void:
	if not _volume_changed and not _mute_changed: return
	AUDIO.save_levels(audio_path,_mute_changed)
	_volume_changed = false
	_mute_changed = false

func _exit_tree() -> void:
	_flush_audio()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _set_language(code: String) -> void:
	if code == LANG.current: return
	LANG.select(code)
	_save_graphics()
	language_changed.emit()

func _label(words: String, font_size: int, color: Color) -> Label:
	var label:=Label.new()
	label.text=words
	label.add_theme_font_override("font",UI.body())
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	return label

func _button(words: String, highlighted: bool, font_size: int) -> Button:
	var button:=Button.new()
	button.text=words
	button.pressed.connect(func(): clicked.emit(highlighted))
	UI.button(button,highlighted,font_size)
	return button

func _row(stack: VBoxContainer, title: String) -> HBoxContainer:
	stack.add_child(_label(title,17,UI.GOLD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",6)
	stack.add_child(row)
	return row

func _choice(id: String, caption: String, group: ButtonGroup) -> Button:
	var button := _button(caption, false, 17)
	button.add_theme_constant_override("outline_size",0)
	button.name = id
	button.custom_minimum_size = Vector2(94,39)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state in ["normal","hover"]:
		button.add_theme_stylebox_override(state, UI.face(false,10,3))
	for state in ["pressed","hover_pressed"]:
		button.add_theme_stylebox_override(state,UI.face(true,10,3))
		button.add_theme_color_override("font_"+state+"_color",UI.INK)
	button.toggle_mode = true
	button.button_group = group
	return button

func _set_msaa(mode: Viewport.MSAA) -> void:
	get_viewport().msaa_3d = mode
	_save_graphics()

func _set_render_scale(factor: float) -> void:
	get_viewport().scaling_3d_scale = factor
	_save_graphics()

func _set_effects(mode: int) -> void:
	LENS.quality = mode
	_save_graphics()

func _save_graphics() -> void:
	var config := ConfigFile.new()
	config.load(graphics_path)
	config.set_value("interface","language",LANG.current)
	config.set_value("graphics","effects",LENS.quality)
	config.set_value("graphics","msaa_3d",get_viewport().msaa_3d)
	config.set_value("graphics","scaling_3d_scale",get_viewport().scaling_3d_scale)
	var error := config.save(graphics_path)
	if error != OK:
		push_warning(LANG.t("Не удалось сохранить настройки графики (%s)") % error_string(error))
