extends Control
## A single run, plus the tower reference and graphics settings.
signal launch_requested(map_id: String, mode: String)
const MAIN = preload("res://scenes/main_mode.gd")
const AUDIO = preload("res://scenes/siege_audio.gd")
const UI = preload("res://scenes/ember_ui.gd")
const GRAPHICS_PATH := "user://graphics.cfg"
const MSAA_MODES := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
const RENDER_SCALES := [1.0, 1.25]
const MENU_DB := -9.0
var click := AudioStreamPlayer.new()
var menu_music := AudioStreamPlayer.new()
var _book_open := false
var mode_buttons := {}
var _graphics := ConfigFile.new()
var _graphics_path: String

func setup(graphics_path: String = GRAPHICS_PATH) -> void:
	_graphics_path = graphics_path
	AUDIO.read_levels()
	click.stream=preload("res://assets/siege_audio/socketLatch.wav")
	add_child(click)
	menu_music.name = "MenuTheme"
	menu_music.stream = preload("res://assets/frontier_music/daylight.ogg")
	add_child(menu_music)
	visibility_changed.connect(_on_visibility_changed)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var poster:=TextureRect.new()
	poster.name="Daylight"
	poster.texture=preload("res://assets/daylight.webp")
	poster.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	poster.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	poster.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(poster)
	poster.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var grad:=Gradient.new()
	grad.offsets=PackedFloat32Array([0.0,.18,.36,.69,1.0])
	grad.colors=PackedColorArray([Color("#08355b21"),Color("#09294c19"),Color("#08192200"),Color("#08192200"),Color("#06141ea6")])
	var ramp:=GradientTexture2D.new()
	ramp.gradient=grad
	ramp.fill_from=Vector2(0,0)
	ramp.fill_to=Vector2(0,1)
	var wash:=TextureRect.new()
	wash.texture=ramp
	wash.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	wash.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(wash)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var content := Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	resized.connect(_fit_menu.bind(content))
	_fit_menu(content)

	# Keep the logo in the sky and the buttons below the central fire.
	var brand:=VBoxContainer.new()
	brand.add_theme_constant_override("separation",0)
	content.add_child(brand)
	brand.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	brand.grow_horizontal=Control.GROW_DIRECTION_BOTH
	brand.offset_left=-422
	brand.offset_right=378
	brand.offset_top=14
	var crest:=Control.new()
	crest.custom_minimum_size.y=50
	crest.mouse_filter=Control.MOUSE_FILTER_IGNORE
	crest.draw.connect(_crest.bind(crest))
	brand.add_child(crest)
	var logo:=_label("EMBERWATCH",76,UI.TEXT)
	logo.add_theme_font_override("font",UI.DISPLAY)
	logo.add_theme_color_override("font_outline_color", Color("#143958"))
	logo.add_theme_constant_override("outline_size",7)
	logo.add_theme_color_override("font_shadow_color",UI.INK)
	logo.add_theme_constant_override("shadow_offset_y",5)
	brand.add_child(logo)
	var motto:=_label("ЗАЩИТИ ОГОНЬ",18,UI.GOLD)
	motto.add_theme_constant_override("outline_size",5)
	motto.add_theme_color_override("font_outline_color",Color("#143958"))
	var spaced:=FontVariation.new()
	spaced.base_font=motto.get_theme_font("font")
	spaced.spacing_glyph=4
	motto.add_theme_font_override("font",spaced)
	brand.add_child(motto)

	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",4)
	content.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	stack.offset_left=-158
	stack.offset_right=158
	stack.offset_top=-174
	stack.offset_bottom=-28
	stack.grow_vertical=Control.GROW_DIRECTION_BEGIN
	var place:=_label("FRONTIER",17,UI.TEXT)
	place.add_theme_constant_override("outline_size",6)
	place.add_theme_color_override("font_outline_color",UI.INK)
	place.add_theme_font_override("font",spaced)
	stack.add_child(place)
	var start:=_button(MAIN.TITLE,true,25)
	start.name="MainMode"
	start.tooltip_text="Защити костёр и повергни вождя"
	start.custom_minimum_size.y=52
	start.pressed.connect(func(): launch_requested.emit(MAIN.MAP_ID,MAIN.ID))
	stack.add_child(start)
	mode_buttons[MAIN.ID]=start

	var forge:=_button("Журнал рецептов   ·   65 башен",false,19)
	forge.name="TowerForge"
	forge.custom_minimum_size.y=42
	forge.tooltip_text="Все башни и последовательности слияния"
	forge.pressed.connect(_open_forge.bind(forge))
	stack.add_child(forge)
	_setup_graphics(content)

func _fit_menu(content: Control) -> void:
	# Leave room between the central buttons and the bottom-right panel
	# even when the menu is embedded in a smaller logical viewport.
	if size.x <= 0 or size.y <= 0: return
	var ratio := minf(1.0, minf(size.x / 1160.0, size.y / 590.0))
	content.size = size / ratio
	content.scale = Vector2.ONE * ratio

func _crest(canvas: Control) -> void:
	# Two facets of fire above a pair of crossed logs.
	canvas.draw_set_transform(canvas.size*.5)
	for sign_x in [-1,1]:
		var dir:=Vector2(sign_x,0)
		canvas.draw_line(dir*33,dir*160,Color(UI.GOLD,.65),1.5,true)
		for p in [dir*34,dir*161]:
			canvas.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*4,p+Vector2.RIGHT*4,p+Vector2.DOWN*4,p+Vector2.LEFT*4]),UI.GOLD)
		canvas.draw_line(Vector2(sign_x*16,13),Vector2(-sign_x*15,23),UI.GOLD,3,true)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-12,3),Vector2(-11,-9),Vector2(-6,-5),Vector2(1,-25),Vector2(13,-3),Vector2(9,8),Vector2(0,12),Vector2(-7,9)]),Color("#f17c48"))
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-6,4),Vector2(2,-11),Vector2(6,5),Vector2(0,12)]),UI.GOLD)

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
	button.pressed.connect(_click.bind(highlighted))
	UI.button(button,highlighted,font_size)
	return button

func _click(start: bool) -> void:
	if AUDIO.muted_for_run or AUDIO.levels.effects==0 or DisplayServer.get_name()=="headless": return
	click.volume_db=-12.0+AUDIO.group_gain("effects")
	click.pitch_scale=.96 if start else 1.28
	click.play()

func _on_visibility_changed() -> void:
	# The catalogue temporarily covers the menu. Combat has its own soundtrack.
	if not is_visible_in_tree() and not _book_open:
		menu_music.stop()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		menu_music.stream_paused = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		menu_music.stream_paused = false
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and menu_music.has_stream_playback() and get_tree().auto_accept_quit:
		# Let the mixer release its Vorbis playback before the audio server exits.
		var tree := get_tree()
		tree.auto_accept_quit = false
		await stop_music_for_exit()
		tree.quit()

func stop_music_for_exit() -> void:
	if not menu_music.has_stream_playback(): return
	menu_music.stop()
	var tree := get_tree()
	await tree.process_frame
	await tree.create_timer(.15, true, false, true).timeout

func reopen() -> void:
	show()
	mode_buttons[MAIN.ID].grab_focus()
	if AUDIO.muted_for_run or AUDIO.levels.music == 0:
		menu_music.stop()
		return
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--mix-audio"):
		return
	menu_music.volume_db = MENU_DB + AUDIO.group_gain("music")
	if not menu_music.has_stream_playback():
		menu_music.play()

func _setup_graphics(content: Control) -> void:
	var mode := Viewport.MSAA_2X
	var render_scale := 1.0
	if _graphics.load(_graphics_path) == OK:
		var saved: Variant = _graphics.get_value("graphics", "msaa_3d", mode)
		if saved is int and saved in MSAA_MODES:
			mode = saved
		var saved_scale: Variant = _graphics.get_value("graphics", "scaling_3d_scale", render_scale)
		if (saved_scale is float or saved_scale is int) and saved_scale in RENDER_SCALES:
			render_scale = float(saved_scale)
	get_viewport().msaa_3d = mode
	get_viewport().scaling_3d_scale = render_scale

	var panel := PanelContainer.new()
	panel.name = "Graphics"
	panel.add_theme_stylebox_override("panel",UI.oak_box(16,12))
	content.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -18
	panel.offset_bottom = -20
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",7)
	panel.add_child(stack)
	var msaa_row := _graphics_row(stack, "Сглаживание 3D")
	var msaa_group := ButtonGroup.new()
	var labels := ["Выкл.", "MSAA 2×", "MSAA 4×"]
	for i in MSAA_MODES.size():
		var button := _choice("MSAA%d" % i, labels[i], msaa_group, mode == MSAA_MODES[i])
		button.pressed.connect(_set_msaa.bind(MSAA_MODES[i]))
		msaa_row.add_child(button)

	var scale_row := _graphics_row(stack, "Масштаб рендера 3D")
	var scale_group := ButtonGroup.new()
	for factor in RENDER_SCALES:
		var percent := roundi(factor * 100)
		var button := _choice("RenderScale%d" % percent, "%d%%" % percent, scale_group, render_scale == factor)
		button.tooltip_text = "Исходное разрешение 3D" if factor == 1.0 else "Более гладкие контуры. Повышает нагрузку на видеокарту. Размер интерфейса сохраняется."
		button.pressed.connect(_set_render_scale.bind(factor))
		scale_row.add_child(button)

func _graphics_row(stack: VBoxContainer, title: String) -> HBoxContainer:
	stack.add_child(_label(title,14,UI.TEXT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",6)
	stack.add_child(row)
	return row

func _choice(id: String, caption: String, group: ButtonGroup, selected: bool) -> Button:
	var button := _button(caption, false, 14)
	button.add_theme_constant_override("outline_size",0)
	button.name = id
	button.custom_minimum_size = Vector2(65,29)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state in ["normal","hover"]:
		button.add_theme_stylebox_override(state, UI.face(false,10,3))
	for state in ["pressed","hover_pressed"]:
		button.add_theme_stylebox_override(state,UI.face(true,10,3))
		button.add_theme_color_override("font_"+state+"_color",UI.INK)
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = selected
	return button

func _set_msaa(mode: Viewport.MSAA) -> void:
	get_viewport().msaa_3d = mode
	_save_graphics()

func _set_render_scale(factor: float) -> void:
	get_viewport().scaling_3d_scale = factor
	_save_graphics()

func _save_graphics() -> void:
	_graphics.set_value("graphics", "msaa_3d", get_viewport().msaa_3d)
	_graphics.set_value("graphics", "scaling_3d_scale", get_viewport().scaling_3d_scale)
	var error := _graphics.save(_graphics_path)
	if error != OK:
		push_warning("Не удалось сохранить настройки графики (%s)" % error_string(error))

func _open_forge(button: Button) -> void:
	var forge := preload("res://scenes/recipe_book.gd").new()
	forge.name = "Workshop"
	get_parent().add_child(forge)
	_book_open = true
	hide()
	forge.closed.connect(func():
		forge.hide()
		forge.queue_free()
		_book_open = false
		show()
		button.grab_focus()
	, CONNECT_ONE_SHOT)
