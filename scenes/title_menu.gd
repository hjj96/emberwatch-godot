extends Control
## A single run, plus the tower catalogue and shared settings.
signal launch_requested(map_id: String, mode: String)
const SETTINGS = preload("res://scenes/settings_menu.gd")
const MAIN = preload("res://scenes/main_mode.gd")
const AUDIO = preload("res://scenes/siege_audio.gd")
const UI = preload("res://scenes/ember_ui.gd")
const MSAA_MODES := SETTINGS.MSAA_MODES
const MENU_DB := -9.0
var click := AudioStreamPlayer.new()
var menu_music := AudioStreamPlayer.new()
var _book_open := false
var _quitting := false
var mode_buttons := {}
var _home := Control.new()
var _settings := SETTINGS.new()
var _settings_button: Button

func setup(graphics_path: String = SETTINGS.GRAPHICS_PATH) -> void:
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
	_home.add_child(brand)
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

	content.add_child(_home)
	_home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",6)
	_home.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	stack.offset_left=-192
	stack.offset_right=192
	stack.offset_top=-16
	stack.offset_bottom=-16
	stack.grow_vertical=Control.GROW_DIRECTION_BEGIN
	var start:=_button(MAIN.TITLE,true,30)
	start.name="MainMode"
	start.tooltip_text="Продержись 30 минут · 24 волны"
	start.custom_minimum_size.y=64
	start.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,Color("#ffecb6"),9,0,0,2))
	start.draw.connect(_inlay.bind(start))
	start.pressed.connect(func(): launch_requested.emit(MAIN.MAP_ID,MAIN.ID))
	var sheen := ShaderMaterial.new()
	sheen.shader = preload("res://scenes/start_sheen.gdshader")
	start.material = sheen
	start.resized.connect(func(): sheen.set_shader_parameter("face_size",start.size))
	stack.add_child(start)
	mode_buttons[MAIN.ID]=start

	var forge:=_button("Башни и уровни",false,19)
	forge.name="TowerForge"
	forge.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	forge.custom_minimum_size.x=318
	forge.tooltip_text="Все башни и их развитие от I до V уровня"
	forge.pressed.connect(_open_forge.bind(forge))
	stack.add_child(forge)

	_settings_button = _button("Настройки",false,19)
	_settings_button.name = "Settings"
	_settings_button.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	_settings_button.custom_minimum_size.x=318
	stack.add_child(_settings_button)
	_settings_button.pressed.connect(_open_settings)
	var exit := Button.new()
	exit.name = "ExitGame"
	exit.text = "Выйти из игры"
	UI.button(exit,false,16,true)
	exit.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	exit.custom_minimum_size=Vector2(190,36)
	exit.add_theme_stylebox_override("normal",UI.box(Color(UI.INK,.66),Color.TRANSPARENT,7))
	exit.add_theme_stylebox_override("hover",UI.box(Color(UI.INK,.92),UI.LINE,7))
	exit.add_theme_stylebox_override("pressed",UI.box(UI.INK,UI.LINE,7))
	exit.add_theme_color_override("font_color",Color("#ccd2d6"))
	exit.add_theme_color_override("font_hover_color",UI.TEXT)
	exit.pressed.connect(_quit_game)
	stack.add_child(exit)

	content.add_child(_settings)
	_settings.graphics_path = graphics_path
	_settings.load_preferences()
	_settings.setup()
	_settings.closed.connect(_close_settings)
	_settings.clicked.connect(_click)
	_settings.audio_changed.connect(_refresh_music)

func _inlay(button: Button) -> void:
	# Keep the ornament outside both translated labels and inside the brass studs.
	var middle := button.size*.5 + Vector2.DOWN * float(button.is_pressed())
	var ink := Color("#64370e")
	for side in [-1,1]:
		var ray: Vector2 = Vector2.RIGHT * side
		var jewel := middle+ray*147
		button.draw_line(jewel+ray*7,jewel+ray*22,Color(ink,.6),1.5,true)
		button.draw_colored_polygon(PackedVector2Array([jewel-Vector2(0,8),jewel+ray*5,jewel+Vector2(0,8),jewel-ray*5]),ink)
		button.draw_circle(jewel,2.,UI.TEXT,true,-1,true)

func _fit_menu(content: Control) -> void:
	# Scale the logo, four-button stack and settings together on small viewports.
	if size.x <= 0 or size.y <= 0: return
	var ratio := minf(1.0, minf(size.x / 1160.0, size.y / 700.0))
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
		_quit_game()

func _quit_game() -> void:
	if _quitting: return
	_quitting = true
	var tree := get_tree()
	tree.auto_accept_quit = false
	_home.hide()
	await stop_music_for_exit()
	tree.quit()

func stop_music_for_exit() -> void:
	if not menu_music.has_stream_playback(): return
	menu_music.stop()
	var tree := get_tree()
	# The mixer and the main thread release the playback on separate ticks.
	# Wait past the closing frame even when its delta exceeds the timeout.
	await tree.process_frame
	await tree.process_frame
	await tree.create_timer(.15, true, false, true).timeout
	await tree.process_frame

func reopen() -> void:
	show()
	mode_buttons[MAIN.ID].grab_focus()
	_refresh_music()

func _refresh_music() -> void:
	if AUDIO.muted_for_run or AUDIO.levels.music == 0:
		menu_music.stop()
		return
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--mix-audio"):
		return
	menu_music.volume_db = MENU_DB + AUDIO.group_gain("music")
	if not menu_music.has_stream_playback():
		menu_music.play()

func _open_settings() -> void:
	_home.hide()
	_settings.open()

func _close_settings() -> void:
	_home.show()
	_settings_button.grab_focus()

func _open_forge(button: Button) -> void:
	var forge := preload("res://scenes/tower_gallery.gd").new()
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
