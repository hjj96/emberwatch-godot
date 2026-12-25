extends Control
## A single run, plus the tower reference and graphics settings.
signal launch_requested(map_id: String, mode: String)
const MAIN = preload("res://scenes/main_mode.gd")
const AUDIO = preload("res://scenes/siege_audio.gd")
var click := AudioStreamPlayer.new()
const UI = preload("res://scenes/ember_ui.gd")
const GRAPHICS_PATH := "user://graphics.cfg"
const MSAA_MODES := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
var mode_buttons := {}

func setup() -> void:
	AUDIO.read_levels()
	click.stream=preload("res://assets/siege_audio/socketLatch.wav")
	add_child(click)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var poster:=TextureRect.new()
	poster.texture=preload("res://assets/title.webp")
	poster.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	poster.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	poster.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(poster)
	poster.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var grad:=Gradient.new()
	grad.offsets=PackedFloat32Array([0.0,.25,.5,.75,1.0])
	grad.colors=PackedColorArray([Color("#06151fce"),Color("#08192261"),Color("#08192200"),Color("#08192230"),Color("#06141ef2")])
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

	# The two crowds meet in the middle of the illustration. Leave that band clear.
	var brand:=VBoxContainer.new()
	brand.add_theme_constant_override("separation",0)
	add_child(brand)
	brand.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	brand.grow_horizontal=Control.GROW_DIRECTION_BOTH
	brand.offset_left=-400
	brand.offset_right=400
	brand.offset_top=28
	var crest:=Control.new()
	crest.custom_minimum_size.y=54
	crest.mouse_filter=Control.MOUSE_FILTER_IGNORE
	crest.draw.connect(_crest.bind(crest))
	brand.add_child(crest)
	var logo:=_label("EMBERWATCH",88,UI.TEXT)
	logo.add_theme_font_override("font",UI.DISPLAY)
	logo.add_theme_color_override("font_shadow_color",UI.INK)
	logo.add_theme_constant_override("shadow_offset_y",5)
	brand.add_child(logo)
	var motto:=_label("ЗАЩИТИ ОГОНЬ",18,UI.GOLD)
	var spaced:=FontVariation.new()
	spaced.base_font=motto.get_theme_font("font")
	spaced.spacing_glyph=4
	motto.add_theme_font_override("font",spaced)
	brand.add_child(motto)

	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",12)
	add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	stack.offset_left=-194
	stack.offset_right=194
	stack.offset_top=-214
	stack.offset_bottom=-40
	stack.grow_vertical=Control.GROW_DIRECTION_BEGIN
	var place:=_label("FRONTIER",17,UI.TEXT)
	place.add_theme_constant_override("outline_size",6)
	place.add_theme_color_override("font_outline_color",UI.INK)
	place.add_theme_font_override("font",spaced)
	stack.add_child(place)
	var start:=_button(MAIN.TITLE,true,25)
	start.name="MainMode"
	start.tooltip_text="Защити костёр и повергни вождя"
	start.custom_minimum_size.y=64
	start.pressed.connect(func(): launch_requested.emit(MAIN.MAP_ID,MAIN.ID))
	stack.add_child(start)
	mode_buttons[MAIN.ID]=start

	var forge:=_button("Книга рецептов   ·   65 башен",false,19)
	forge.name="TowerForge"
	forge.custom_minimum_size.y=52
	forge.tooltip_text="Все башни и последовательности слияния"
	forge.pressed.connect(_open_forge.bind(forge))
	stack.add_child(forge)
	_setup_graphics()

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

func reopen() -> void:
	show()
	mode_buttons[MAIN.ID].grab_focus()

func _setup_graphics() -> void:
	var config := ConfigFile.new()
	var mode := Viewport.MSAA_2X
	if config.load(GRAPHICS_PATH) == OK:
		var saved = config.get_value("graphics", "msaa_3d", mode)
		if saved is int and saved in MSAA_MODES:
			mode = saved
	get_viewport().msaa_3d = mode

	var panel := PanelContainer.new()
	panel.name = "Graphics"
	panel.add_theme_stylebox_override("panel",UI.box(Color(UI.INK,.93),UI.LINE,9,14,10))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -34
	panel.offset_bottom = -42
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",7)
	panel.add_child(stack)
	stack.add_child(_label("Сглаживание",16,UI.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",6)
	stack.add_child(row)
	var group := ButtonGroup.new()
	var labels := ["Нет", "2×", "4×"]
	for i in MSAA_MODES.size():
		var button := _button(labels[i], false, 16)
		button.custom_minimum_size=Vector2(62,34)
		for state in ["pressed","hover_pressed"]:
			button.add_theme_stylebox_override(state,UI.box(UI.GOLD,UI.GOLD,5,10,5))
			button.add_theme_color_override("font_"+state+"_color",UI.INK)
		button.name = "MSAA%d" % i
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = mode == MSAA_MODES[i]
		button.pressed.connect(_set_msaa.bind(MSAA_MODES[i]))
		row.add_child(button)

func _set_msaa(mode: Viewport.MSAA) -> void:
	get_viewport().msaa_3d = mode
	var config := ConfigFile.new()
	config.set_value("graphics", "msaa_3d", mode)
	var error := config.save(GRAPHICS_PATH)
	if error != OK:
		push_warning("Не удалось сохранить сглаживание 3D (%s)" % error_string(error))

func _open_forge(button: Button) -> void:
	var forge := preload("res://scenes/recipe_book.gd").new()
	forge.name = "Workshop"
	get_parent().add_child(forge)
	hide()
	forge.closed.connect(func():
		forge.hide()
		forge.queue_free()
		show()
		button.grab_focus()
	, CONNECT_ONE_SHOT)
