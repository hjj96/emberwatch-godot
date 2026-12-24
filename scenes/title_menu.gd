extends Control
## A single run, plus the tower reference and graphics settings.
signal launch_requested(map_id: String, mode: String)
const MAIN = preload("res://scenes/main_mode.gd")
const INK := Color("#fff2db")
const MUTED := Color("#b7b2ac")
const GOLD := Color("#e6bc7e")
const GRAPHICS_PATH := "user://graphics.cfg"
const MSAA_MODES := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
var mode_buttons := {}

func setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var poster:=TextureRect.new()
	poster.texture=preload("res://assets/title.webp")
	poster.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	poster.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	poster.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(poster)
	poster.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var grad:=Gradient.new()
	grad.offsets=PackedFloat32Array([0.0,.38,.56,1.0])
	grad.colors=PackedColorArray([Color("#111820ef"),Color("#14111c00"),Color("#14111c14"),Color("#100e15f7")])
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

	var brand:=VBoxContainer.new()
	brand.add_theme_constant_override("separation",1)
	add_child(brand)
	brand.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	brand.offset_left=-290
	brand.offset_right=290
	brand.offset_top=28
	brand.add_child(_label("ЗАЩИТИ ОГОНЬ",14,GOLD))
	var logo:=_label("EMBERWATCH",66,INK)
	logo.add_theme_color_override("font_shadow_color",Color("#160d13"))
	logo.add_theme_constant_override("shadow_offset_y",3)
	brand.add_child(logo)

	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",_box(Color("#150f19ee"),Color("#826348"),12,16,12))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left=-249
	panel.offset_right=249
	panel.offset_top=-202
	panel.offset_bottom=-28
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",10)
	panel.add_child(stack)
	stack.add_child(_label("FRONTIER    ·    Защити костёр и повергни вождя",16,GOLD))

	var start:=_button(MAIN.TITLE,true,25)
	start.name="MainMode"
	start.custom_minimum_size=Vector2(0,58)
	start.pressed.connect(func(): launch_requested.emit(MAIN.MAP_ID,MAIN.ID))
	stack.add_child(start)
	mode_buttons[MAIN.ID]=start

	var forge:=_button("Кузница  ·  65 башен",false,17)
	forge.name="TowerForge"
	forge.custom_minimum_size=Vector2(0,40)
	forge.tooltip_text="Книга башен и испытание рецептов"
	forge.pressed.connect(_open_forge.bind(forge))
	stack.add_child(forge)
	_setup_graphics()

func _label(words: String, font_size: int, color: Color) -> Label:
	var label:=Label.new()
	label.text=words
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	return label

func _box(fill: Color,border: Color,radius: int,inset_x: int,inset_y: int,width := 1) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=fill
	style.border_color=border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.content_margin_top=inset_y
	style.content_margin_bottom=inset_y
	style.content_margin_left=inset_x
	style.content_margin_right=inset_x
	return style

func _button(words: String, highlighted: bool, font_size: int) -> Button:
	var button:=Button.new()
	button.text=words
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",font_size)
	button.add_theme_color_override("font_color",INK)
	button.add_theme_color_override("font_focus_color",INK)
	button.add_theme_color_override("font_hover_color",Color.WHITE)
	button.add_theme_color_override("font_pressed_color",INK)
	button.add_theme_stylebox_override("normal",_box(Color("#713e2c") if highlighted else Color("#211d27"),GOLD if highlighted else Color("#695660"),7,11,4))
	button.add_theme_stylebox_override("hover",_box(Color("#8d5134") if highlighted else Color("#41323e"),GOLD,7,11,4))
	button.add_theme_stylebox_override("pressed",_box(Color("#653e30"),GOLD,7,11,4))
	var outline:=_box(Color.TRANSPARENT,Color("#fff0b0"),7,0,0,2)
	outline.draw_center=false
	button.add_theme_stylebox_override("focus",outline)
	return button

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
	panel.add_theme_stylebox_override("panel", _box(Color("#150f19ee"), Color("#826348"), 12, 16, 12))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -28
	panel.offset_top = 28
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	stack.add_child(_label("ГРАФИКА", 14, GOLD))
	stack.add_child(_label("Сглаживание 3D", 17, INK))
	var row := HBoxContainer.new()
	stack.add_child(row)
	var group := ButtonGroup.new()
	var labels := ["Выкл.", "MSAA 2×", "MSAA 4×"]
	for i in MSAA_MODES.size():
		var button := _button(labels[i], false, 15)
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
	var forge := preload("res://scenes/tower_forge.gd").new()
	forge.name = "Workshop"
	get_parent().add_child(forge)
	hide()
	forge.closed.connect(func():
		forge.hide()
		forge.queue_free()
		show()
		button.grab_focus()
	, CONNECT_ONE_SHOT)
