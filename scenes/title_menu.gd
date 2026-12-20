extends Control
## The first page always launches the story. Other modes share its map selection.
signal launch_requested(map_id: String, mode: String)
const MAPS := ["compact","frontier"]
const MODES := ["journey","normal","creator","fort_test"]
const INK := Color("#fff2db")
const MUTED := Color("#d4c6ba")
const GOLD := Color("#f7bc71")
const CARVED := preload("res://assets/ember-hewn.ttf")
var selected_map := "compact"
var map_buttons := {}
var mode_buttons := {}
var routes := {}
var map_hint: Label
var journey_map: Label
var brand: VBoxContainer
var chapter: Label
var home: VBoxContainer
var options: PanelContainer
var more_button: Button
var back_button: Button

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
	grad.offsets=PackedFloat32Array([0.0,.38,.55,.77,1.0])
	grad.colors=PackedColorArray([Color("#111820ef"),Color("#14111c00"),Color("#14111c00"),Color("#100e15da"),Color("#100e15ff")])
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

	brand=VBoxContainer.new()
	add_child(brand)
	brand.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	brand.grow_horizontal=Control.GROW_DIRECTION_BOTH
	brand.pivot_offset_ratio=Vector2(.5,0)
	var logo:=_label("EMBERWATCH",74,INK)
	logo.add_theme_font_override("font",CARVED)
	logo.add_theme_color_override("font_shadow_color",Color("#160d13"))
	logo.add_theme_constant_override("shadow_offset_y",3)
	brand.add_child(logo)
	chapter=_label("✦   ТРИ НОЧИ   ✦",26,GOLD)
	chapter.add_theme_font_override("font",CARVED)
	brand.add_child(chapter)
	_make_home()
	_make_options()
	resized.connect(_fit)
	_fit()
	# Keep the named hidden routes used by the campaign and parity checks.
	for mode in MODES:
		for id in MAPS:
			var route:=Button.new()
			route.name="%s_%s"%[mode,id]
			route.focus_mode=Control.FOCUS_NONE
			route.hide()
			route.pressed.connect(func(): launch_requested.emit(id,mode))
			add_child(route)
			routes[route.name]=route
	_select_map(selected_map)

func _fit() -> void:
	# Leave room between the title and both pages on short viewports.
	var ratio:=minf(1.0,minf(size.x/840.0,size.y/550.0))
	brand.offset_top=46.0*ratio
	brand.scale=Vector2.ONE*ratio
	for panel:Control in [home,options]:
		panel.offset_bottom=-28.0*ratio
		panel.scale=Vector2.ONE*ratio

func _bottom(panel: Control) -> void:
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal=Control.GROW_DIRECTION_BOTH
	panel.grow_vertical=Control.GROW_DIRECTION_BEGIN
	panel.pivot_offset_ratio=Vector2(.5,1)

func _make_home() -> void:
	home=VBoxContainer.new()
	home.add_theme_constant_override("separation",7)
	_bottom(home)
	var goal:=_label("Сохрани огонь три ночи, чтобы клан нашёл дорогу домой.",25,INK)
	goal.add_theme_color_override("font_shadow_color",Color("#160d13"))
	goal.add_theme_constant_override("shadow_offset_y",2)
	home.add_child(goal)
	var advice:=_label("Пока костёр горит, ты возвращаешься в бой.",18,MUTED)
	advice.add_theme_color_override("font_shadow_color",Color("#160d13"))
	home.add_child(advice)
	var actions:=HBoxContainer.new()
	actions.alignment=BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation",14)
	var spacer:=Control.new()
	spacer.custom_minimum_size.y=4
	home.add_child(spacer)
	home.add_child(actions)
	var start:=_button("Начать поход",true,23)
	start.name="Mode_journey"
	start.custom_minimum_size=Vector2(274,59)
	start.pressed.connect(_launch.bind("journey"))
	mode_buttons["journey"]=start
	actions.add_child(start)
	more_button=_button("Другие режимы",false,19)
	more_button.custom_minimum_size=Vector2(225,59)
	more_button.pressed.connect(_show_options.bind(true))
	actions.add_child(more_button)
	journey_map=_label("",15,MUTED)
	home.add_child(journey_map)

func _make_options() -> void:
	options=PanelContainer.new()
	options.add_theme_stylebox_override("panel",_box(Color("#150f19ee"),Color("#826348"),12,20,16))
	_bottom(options)
	options.hide()
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",12)
	options.add_child(stack)
	var modes:=HBoxContainer.new()
	modes.add_theme_constant_override("separation",12)
	stack.add_child(modes)
	var entries:=[
		["normal","Оборона","∞ волн · по 400 врагов"],
		["orc_tide","Орда","100 орков · вид сверху"],
		["fort_test","Тест форта","Осада · 96 врагов"],
		["creator","Песочница","Свободная стройка"],
	]
	for item in entries:
		var mode: String=item[0]
		var button:=_button(item[1],false,20)
		button.custom_minimum_size=Vector2(174,46)
		if mode=="orc_tide":
			button.name="OrcTide"
			button.pressed.connect(func(): launch_requested.emit(selected_map,"orc_tide"))
		else:
			button.name="Mode_"+mode
			button.pressed.connect(_launch.bind(mode))
			mode_buttons[mode]=button
		var tile:=VBoxContainer.new()
		tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tile.add_theme_constant_override("separation",5)
		modes.add_child(tile)
		tile.add_child(button)
		tile.add_child(_label(item[2],14,MUTED))

	var maps:=HBoxContainer.new()
	maps.alignment=BoxContainer.ALIGNMENT_CENTER
	maps.add_theme_constant_override("separation",8)
	stack.add_child(maps)
	maps.add_child(_label("Карта для всех режимов",15,MUTED))
	var group:=ButtonGroup.new()
	for id in MAPS:
		var button:=_button(id.capitalize(),false,15)
		button.name="Map_"+id
		button.toggle_mode=true
		button.button_group=group
		button.custom_minimum_size=Vector2(106,33)
		button.pressed.connect(_select_map.bind(id))
		maps.add_child(button)
		map_buttons[id]=button
	map_hint=_label("",15,GOLD)
	stack.add_child(map_hint)
	back_button=_button("Назад к походу",false,17)
	back_button.custom_minimum_size=Vector2(215,39)
	back_button.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(_show_options.bind(false))
	stack.add_child(back_button)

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
	var text_color:=Color("#291605") if highlighted else INK
	button.add_theme_color_override("font_color",text_color)
	button.add_theme_color_override("font_focus_color",text_color)
	button.add_theme_color_override("font_hover_color",text_color)
	button.add_theme_color_override("font_pressed_color",text_color)
	button.add_theme_stylebox_override("normal",_box(Color("#f4ac59") if highlighted else Color("#211d27"),GOLD if highlighted else Color("#87684d"),7,11,4))
	button.add_theme_stylebox_override("hover",_box(Color("#ffd28d") if highlighted else Color("#41323e"),GOLD,7,11,4))
	button.add_theme_stylebox_override("pressed",_box(Color("#dd8b3c") if highlighted else Color("#653e30"),GOLD,7,11,4))
	var outline:=_box(Color.TRANSPARENT,Color("#fff0b0"),7,0,0,2)
	outline.draw_center=false
	button.add_theme_stylebox_override("focus",outline)
	return button

func _select_map(id: String) -> void:
	if not map_buttons.has(id): return
	selected_map=id
	for key in MAPS:
		map_buttons[key].set_pressed_no_signal(key==id)
	map_hint.text="Большая карта · река, руины и дальние порталы" if id=="frontier" else "Малая карта · враги быстрее добираются до форта"
	journey_map.text="Карта похода  ·  "+id.capitalize()

func _launch(mode: String) -> void:
	var route: Button=routes.get("%s_%s"%[mode,selected_map])
	if route: route.pressed.emit()

func _show_options(opened: bool) -> void:
	chapter.text="✦   ДРУГИЕ РЕЖИМЫ   ✦" if opened else "✦   ТРИ НОЧИ   ✦"
	home.visible=not opened
	options.visible=opened
	mode_buttons["normal" if opened else "journey"].grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if options.is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_show_options(false)

func reopen() -> void:
	show()
	_show_options(false)
