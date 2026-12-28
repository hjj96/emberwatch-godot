extends CenterContainer
## Title and pause share one set of preferences. Window changes alone need
## confirmation, so selecting an unusable output can never strand a player.
signal closed
signal exit_requested
signal audio_changed
signal language_changed
signal clicked(primary: bool)

const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const AUDIO = preload("res://scenes/siege_audio.gd")
const LENS = preload("res://scenes/frontier_lens.gd")
const VIDEO = preload("res://scenes/video_options.gd")
const GRAPHICS_PATH := "user://graphics.cfg"
const MSAA_MODES := VIDEO.MSAA
const RENDER_SCALES := VIDEO.SCALES
const PAGE_ICONS = preload("res://assets/oak/settings-glyphs.svg")
const PAGES := ["Экран", "Графика", "Управление", "Звук"]
const CONFIRM_SECONDS := 12
const HINTS := [
	"В полноэкранном режиме разрешение меняет детализацию 3D. Интерфейс остаётся чётким.",
	"Изменения видны сразу. Для более плавной игры снизь масштаб 3D и качество теней.",
	"Чувствительность влияет на поворот и наклон обеих камер.",
	"Громкость музыки, окружения и эффектов регулируется отдельно.",
]
var graphics_path := GRAPHICS_PATH
var audio_path := AUDIO.VOLUME_FILE
var sliders := {}
var sound_button: Button
var _amounts := {}
var _mixer: Node3D
var _slider_changed := false
var _volume_changed := false
var _mute_changed := false
var _pages: Array[VBoxContainer] = []
var _tabs: Array[Button] = []
var _groups := {}
var _controls := {}
var _hint: Label
var _content: VBoxContainer
var _confirmation: VBoxContainer
var _timer_text: Label
var _video_test := {}
var _resolution: OptionButton
var _values: Array[Vector2i] = []
var _fps: OptionButton
var _index := 0
var _deadline := 0

func load_preferences() -> void:
	AUDIO.read_levels(audio_path)
	var config := ConfigFile.new()
	config.load(graphics_path)
	VIDEO.load_config(config,get_window())
	var language: Variant = config.get_value("interface","language",LANG.DEFAULT)
	LANG.select(language if language is String else LANG.DEFAULT)

func setup(mixer: Node3D = null) -> void:
	name = "SettingsOverlay"
	_mixer = mixer
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	set_process(false)
	set_process_input(false)
	var panel := PanelContainer.new()
	panel.name = "Graphics"
	panel.add_theme_stylebox_override("panel",UI.oak_box(44,32))
	panel.custom_minimum_size=Vector2(1020,628)
	add_child(panel)
	_content=VBoxContainer.new()
	_content.add_theme_constant_override("separation",14)
	panel.add_child(_content)
	var heading := _label("НАСТРОЙКИ",36,UI.TEXT)
	heading.add_theme_font_override("font",UI.heading())
	_content.add_child(heading)
	heading.draw.connect(func():
		UI.divider(heading,Vector2(156,heading.size.y*.5),136)
		UI.divider(heading,Vector2(heading.size.x-156,heading.size.y*.5),136))
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation",10)
	_content.add_child(nav)
	var group := ButtonGroup.new()
	for i in PAGES.size():
		var tab := _choice("Page%d"%i,PAGES[i],group,20)
		var glyph:=AtlasTexture.new()
		glyph.atlas=PAGE_ICONS
		glyph.region=Rect2(28*i,0,28,28)
		glyph.filter_clip=true
		tab.icon=glyph
		tab.add_theme_color_override("icon_normal_color",UI.GOLD)
		tab.add_theme_color_override("icon_hover_color",UI.MINT)
		tab.add_theme_color_override("icon_pressed_color",UI.INK)
		tab.add_theme_color_override("icon_hover_pressed_color",UI.INK)
		tab.add_theme_color_override("icon_focus_color",UI.GOLD)
		tab.custom_minimum_size.y=47
		tab.add_theme_font_override("font",UI.heading())
		tab.add_theme_font_size_override("font_size",21)
		tab.pressed.connect(_page.bind(i))
		nav.add_child(tab)
		_tabs.append(tab)
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel",UI.box(Color(UI.INK,.78),Color(UI.LINE,.64),9,22,12))
	well.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_content.add_child(well)
	for i in PAGES.size():
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation",6)
		well.add_child(list)
		_pages.append(list)
		list.hide()
	_build_display(_pages[0])
	_build_graphics(_pages[1])
	_build_input(_pages[2])
	_build_audio(_pages[3])
	_hint=_label("",16,UI.MUTED)
	_content.add_child(_hint)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",16)
	footer.alignment=BoxContainer.ALIGNMENT_CENTER
	_content.add_child(footer)
	_action(footer,"ResetPage","Сбросить раздел",_reset_page)
	if _mixer: _action(footer,"ExitGame","Выйти из игры",func(): exit_requested.emit())
	_action(footer,"Back","Назад   ·   Esc",close,true)
	_build_confirmation(panel)
	_page(0)
	_sync()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#050c18c7"))

func _page(index: int) -> void:
	_index=index
	for i in _pages.size():
		_pages[i].visible = i==index
		_tabs[i].button_pressed = i==index
	_update_hint()

func _action(parent: Control, key: String, caption: String, action: Callable, primary := false) -> void:
	var b:=_button(caption,primary,19)
	b.name=key
	b.custom_minimum_size=Vector2(244,45)
	parent.add_child(b)
	b.pressed.connect(action)

func _row(stack: VBoxContainer, caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y=44
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",8)
	stack.add_child(row)
	var title:=_label(caption,18,UI.TEXT)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	title.custom_minimum_size.x=285
	row.add_child(title)
	return row

func _choices(row: HBoxContainer, key: String, labels: Array, action: Callable, ids := []) -> void:
	var group:=ButtonGroup.new()
	_groups[key]=[]
	for i in labels.size():
		var button := _choice(key+str(i) if ids.is_empty() else ids[i],labels[i],group)
		button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		button.pressed.connect(action.bind(i))
		row.add_child(button)
		_groups[key].append(button)

func _select(key: String, index: int) -> void:
	var list: Array=_groups[key]
	for i in list.size(): list[i].button_pressed=i==index

func _option(row: HBoxContainer,key: String) -> OptionButton:
	var option:=OptionButton.new()
	option.name=key
	option.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	option.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	UI.button(option)
	row.add_child(option)
	var popup:=option.get_popup()
	popup.add_theme_font_override("font",UI.body())
	popup.add_theme_font_size_override("font_size",17)
	popup.add_theme_color_override("font_color",UI.TEXT)
	popup.add_theme_color_override("font_hover_color",UI.GOLD)
	popup.add_theme_constant_override("v_separation",10)
	popup.add_theme_stylebox_override("panel",UI.box(UI.INK,UI.LINE,8,12,10))
	popup.add_theme_stylebox_override("hover",UI.box(UI.RAISED,UI.LINE,5))
	return option

func _slider(stack: VBoxContainer, caption: String, key: String, minimum: int, maximum: int, callback: Callable) -> HSlider:
	var row:=_row(stack,caption)
	var slider:=HSlider.new()
	slider.name=key
	slider.min_value=minimum
	slider.max_value=maximum
	slider.step=1
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	slider.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	UI.slider(slider)
	row.add_child(slider)
	var value:=_label("",18,UI.GOLD)
	value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	value.custom_minimum_size.x=68
	row.add_child(value)
	_controls[key]=slider
	_amounts[key]=value
	slider.value_changed.connect(callback.bind(key))
	return slider

func _readout(key: String, value: int) -> void:
	_controls[key].set_value_no_signal(value)
	_amounts[key].text="%d%%"%value

func _build_display(stack: VBoxContainer) -> void:
	_choices(_row(stack,"Режим экрана"),"WindowMode",["В окне","На весь экран"],_change_mode)
	_resolution=_option(_row(stack,"Разрешение"),"Resolution")
	_resolution.item_selected.connect(_change_resolution)
	_slider(stack,"Яркость","Brightness",65,135,_change_slider)
	_choices(_row(stack,"Вертикальная синхронизация"),"VSync",["Выкл.","Вкл."],_option_changed.bind("vsync"))
	_fps=_option(_row(stack,"Частота кадров"),"FrameLimit")
	for limit in VIDEO.LIMITS:
		_fps.add_item("Без ограничений" if limit==0 else "%d FPS"%limit)
	_fps.item_selected.connect(_option_changed.bind("fps"))

func _build_graphics(stack: VBoxContainer) -> void:
	_choices(_row(stack,"Качество графики"),"Quality",["Низкое","Среднее","Высокое","Ультра"],_option_changed.bind("preset"))
	_choices(_row(stack,"Качество текстур"),"Textures",["Низкое","Среднее","Высокое"],_option_changed.bind("textures"))
	_choices(_row(stack,"Тени"),"Shadows",["Выкл.","Мягкие","Детальные"],_option_changed.bind("shadows"))
	_choices(_row(stack,"Сглаживание 3D"),"MSAA",["Выкл.","MSAA 2×","MSAA 4×"],_option_changed.bind("msaa"))
	var labels: Array=[]
	var ids: Array=[]
	for factor in RENDER_SCALES:
		var percent:=roundi(factor*100)
		labels.append("%d%%"%percent)
		ids.append("RenderScale%d"%percent)
	_choices(_row(stack,"Масштаб рендера 3D"),"RenderScale",labels,_option_changed.bind("scale"),ids)
	_choices(_row(stack,"Эффекты экрана"),"Effects",["Выкл.","Чётко","Кино"],_option_changed.bind("effects"))

func _build_input(stack: VBoxContainer) -> void:
	_choices(_row(stack,"Язык"),"Language",["Русский","English"],_option_changed.bind("language"),["Language_ru","Language_en"])
	for b in _groups.Language: b.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
	_slider(stack,"Чувствительность мыши","Sensitivity",20,250,_change_slider)
	_choices(_row(stack,"Инверсия мыши по вертикали"),"InvertY",["Выкл.","Вкл."],_option_changed.bind("invert"))
	stack.add_child(_label("V   Сменить вид камеры      ·      Shift + колесо   Масштаб",17,UI.MINT))

func _build_audio(stack: VBoxContainer) -> void:
	var sound:=_row(stack,"Звук")
	sound_button=_button("",false,17)
	sound_button.name="Mute"
	sound_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sound_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	sound_button.pressed.connect(_toggle_sound)
	sound.add_child(sound_button)
	for pair in [["effects","Эффекты"],["nature","Окружение"],["music","Музыка"]]:
		sliders[pair[0]]=_slider(stack,pair[1],pair[0],0,100,_change_volume)

func _change_slider(value: float, key: String) -> void:
	if key=="Brightness": VIDEO.brightness=roundi(value)
	else: VIDEO.sensitivity=roundi(value)
	_readout(key,roundi(value))
	if key=="Brightness": get_tree().call_group(&"frontier_graphics",&"refresh_graphics")
	_slider_changed=true

func _option_changed(index: int, key: String) -> void:
	match key:
		"language":
			LANG.select(LANG.CODES[index])
			language_changed.emit()
		"preset": VIDEO.preset(index)
		"textures": VIDEO.textures=index
		"shadows": VIDEO.shadows=index
		"vsync": VIDEO.vsync=index>0
		"fps": VIDEO.max_fps=VIDEO.LIMITS[index]
		"invert": VIDEO.invert_y=index>0
		"msaa": VIDEO.msaa=MSAA_MODES[index]
		"scale": VIDEO.scale_3d=RENDER_SCALES[index]
		"effects": LENS.quality=index
	_commit()

func _reset_page() -> void:
	match _index:
		0:
			VIDEO.brightness=100
			VIDEO.vsync=true
			VIDEO.max_fps=0
			_commit()
			if not VIDEO.fullscreen or VIDEO.resolution!=Vector2i.ZERO:
				_test_display(true,Vector2i.ZERO)
			return
		1: VIDEO.preset(2)
		2:
			VIDEO.sensitivity=100
			VIDEO.invert_y=false
		3:
			if AUDIO.muted_for_run: _toggle_sound()
			for key in sliders: _change_volume(80 if key=="music" else 100,key)
	_commit()

func _commit() -> void:
	VIDEO.apply(get_window())
	_save_graphics()
	_sync()

func _sync() -> void:
	_update_sound()
	for key in sliders: _readout(key,AUDIO.levels[key])
	_select("Language",LANG.CODES.find(LANG.current))
	_select("WindowMode",int(VIDEO.fullscreen))
	_sync_resolutions()
	_select("VSync",int(VIDEO.vsync))
	_fps.select(VIDEO.LIMITS.find(VIDEO.max_fps))
	_select("Quality",VIDEO.quality())
	_select("Textures",VIDEO.textures)
	_select("Shadows",VIDEO.shadows)
	_select("InvertY",int(VIDEO.invert_y))
	_select("MSAA",MSAA_MODES.find(VIDEO.msaa))
	_select("Effects",LENS.quality)
	_select("RenderScale",RENDER_SCALES.find(VIDEO.scale_3d))
	_readout("Brightness",VIDEO.brightness)
	_readout("Sensitivity",VIDEO.sensitivity)
	_update_hint()

func _update_hint() -> void:
	_hint.text="Свои настройки · выбранные параметры сохраняются автоматически." if _index==1 and VIDEO.quality()<0 else HINTS[_index]

func _sync_resolutions() -> void:
	_values.clear()
	_resolution.clear()
	var screen:=get_window().current_screen
	var available:=Vector2i(3840,2160)
	if DisplayServer.get_name()!="headless":
		available=DisplayServer.screen_get_size(screen) if VIDEO.fullscreen else DisplayServer.screen_get_usable_rect(screen).size-Vector2i(24,64)
	for dims: Vector2i in VIDEO.RESOLUTIONS:
		if dims!=VIDEO.resolution and (dims.x>available.x or dims.y>available.y): continue
		var label:="Авто" if dims==Vector2i.ZERO else "%d × %d"%[dims.x,dims.y]
		_values.append(dims)
		_resolution.add_item(label)
	_resolution.select(_values.find(VIDEO.resolution))

func _change_mode(value: int) -> void:
	if VIDEO.fullscreen!=(value>0): _test_display(value>0,Vector2i.ZERO)

func _change_resolution(index: int) -> void:
	if VIDEO.resolution!=_values[index]: _test_display(VIDEO.fullscreen,_values[index])

func _build_confirmation(panel: PanelContainer) -> void:
	_confirmation=VBoxContainer.new()
	panel.add_child(_confirmation)
	_confirmation.alignment=BoxContainer.ALIGNMENT_CENTER
	_confirmation.add_theme_constant_override("separation",26)
	var question:=_label("Сохранить режим экрана?",32,UI.GOLD)
	question.add_theme_font_override("font",UI.heading())
	_confirmation.add_child(question)
	_timer_text=_label("",20,UI.TEXT)
	_confirmation.add_child(_timer_text)
	var row:=HBoxContainer.new()
	row.alignment=BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation",20)
	_confirmation.add_child(row)
	_action(row,"RevertDisplay","Отменить   ·   Esc",_resolve_display.bind(false))
	_action(row,"KeepDisplay","Сохранить",_resolve_display.bind(true),true)
	_confirmation.hide()

func _test_display(full: bool, pixels: Vector2i) -> void:
	if not _video_test.is_empty(): return
	var w:=get_window()
	_video_test={"fullscreen":VIDEO.fullscreen,"resolution":VIDEO.resolution,"mode":w.mode,"position":w.position,"size":w.size}
	VIDEO.fullscreen=full
	VIDEO.resolution=pixels
	VIDEO.apply_window(w)
	VIDEO.apply(w)
	_content.hide()
	_confirmation.show()
	_deadline=Time.get_ticks_msec()+CONFIRM_SECONDS*1000
	_process(0)
	set_process(true)
	find_child("KeepDisplay",true,false).grab_focus()

func _process(_dt: float) -> void:
	var left:=ceili((_deadline-Time.get_ticks_msec())*.001)
	if left<=0: _resolve_display(false)
	else: _timer_text.text=LANG.t("Возврат прежних настроек через %d с")%left

func _resolve_display(keep: bool) -> void:
	if _video_test.is_empty(): return
	set_process(false)
	if keep:
		VIDEO.changed_display=true
		_save_graphics()
	else:
		_restore_display()
	_video_test.clear()
	_confirmation.hide()
	_content.show()
	_sync()
	_resolution.grab_focus()

func _restore_display() -> void:
	VIDEO.fullscreen=_video_test.fullscreen
	VIDEO.resolution=_video_test.resolution
	var w:=get_window()
	if DisplayServer.get_name()!="headless":
		w.mode=_video_test.mode
		if w.mode==Window.MODE_WINDOWED:
			w.size=_video_test.size
			w.position=_video_test.position
	VIDEO.apply(w)

func _change_volume(value: float, group: String) -> void:
	var level:=roundi(value)
	if _mixer: _mixer.set_level(group,level)
	else: AUDIO.levels[group]=level
	_readout(group,level)
	_volume_changed=true
	audio_changed.emit()

func _toggle_sound() -> void:
	if _mixer: _mixer.toggle()
	else: AUDIO.muted_for_run=not AUDIO.muted_for_run
	_mute_changed=true
	_update_sound()
	audio_changed.emit()

func _update_sound() -> void:
	sound_button.text="Включить звук" if AUDIO.muted_for_run else "Выключить звук"

func open() -> void:
	_sync()
	show()
	set_process_input(true)
	_tabs[_index].grab_focus()

func close() -> void:
	if not visible: return
	if not _video_test.is_empty():
		_resolve_display(false)
		return
	_flush_changes()
	set_process_input(false)
	hide()
	closed.emit()

func _flush_changes() -> void:
	if _slider_changed: _save_graphics()
	if not _volume_changed and not _mute_changed: return
	AUDIO.save_levels(audio_path,_mute_changed)
	_volume_changed=false
	_mute_changed=false

func _exit_tree() -> void:
	# A discarded preview must never be written as the user's preferred mode.
	if not _video_test.is_empty(): _restore_display()
	_flush_changes()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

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

func _choice(id: String, caption: String, group: ButtonGroup, padding := 10) -> Button:
	var button := _button(caption, false, 17)
	button.add_theme_constant_override("outline_size",0)
	button.name = id
	button.custom_minimum_size = Vector2(94,39)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state in ["normal","hover"]:
		button.add_theme_stylebox_override(state, UI.face(false,padding,3))
	for state in ["pressed","hover_pressed"]:
		button.add_theme_stylebox_override(state,UI.face(true,padding,3))
		button.add_theme_color_override("font_"+state+"_color",UI.INK)
	button.toggle_mode = true
	button.button_group = group
	return button

func save_camera_motion(enabled:bool) -> void:
	VIDEO.dynamic_camera=enabled
	_save_graphics()

func _save_graphics() -> void:
	_slider_changed=false
	var config:=ConfigFile.new()
	config.load(graphics_path)
	config.set_value("interface","language",LANG.current)
	VIDEO.write(config)
	var error:=config.save(graphics_path)
	if error!=OK: push_warning(LANG.t("Не удалось сохранить настройки графики (%s)")%error_string(error))
