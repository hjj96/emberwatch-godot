extends Control
## A single timed defence, followed by optional endless play in the same fort.
const UI = preload("res://scenes/ember_ui.gd")
var game: Node3D
var _won := false
var _mouse: Input.MouseMode

func present(live: Node3D) -> void:
	game=live
	name="RoundSummary"
	process_mode=Node.PROCESS_MODE_ALWAYS
	_won=live.siege.phase=="victory"
	_mouse=Input.mouse_mode
	game.prompt.hide()
	game.cancel_melee_input()
	game.build.hide_selection()
	game.build.cancel_repair()
	game.build.cancel_dismantle()
	get_tree().paused=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var sheet:=PanelContainer.new()
	sheet.add_theme_stylebox_override("panel",UI.oak_box(46,40))
	add_child(sheet)
	sheet.set_anchors_preset(PRESET_CENTER)
	sheet.offset_left=-344
	sheet.offset_right=344
	sheet.offset_top=-228
	sheet.offset_bottom=228
	var stack:=VBoxContainer.new()
	stack.alignment=BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation",16)
	sheet.add_child(stack)
	var crest:=TextureRect.new()
	crest.texture=UI.HELM
	crest.custom_minimum_size.y=56
	crest.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stack.add_child(crest)
	crest.draw.connect(func():
		UI.divider(crest,Vector2(118,28),94)
		UI.divider(crest,Vector2(crest.size.x-118,28),94))
	_label(stack,"ОБОРОНА ВЫСТОЯЛА" if _won else "КОСТЁР ПОГАС",40,UI.GOLD if _won else UI.DANGER)
	var stats:=HBoxContainer.new()
	var time:=floori(game.siege.assault_time()+.00001)
	var duration:="%02d:%02d"%[time/60,time%60]
	stack.add_child(stats)
	for pair in [["Время",duration],["Волна",game.siege.wave],["Побеждено",game.arcade_horde.total_kills],["Уровень",game.experience.level]]:
		var cell:=VBoxContainer.new()
		cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		stats.add_child(cell)
		_label(cell,str(pair[1]),31,UI.TEXT)
		_label(cell,pair[0],17,UI.MUTED)
	var primary: Button
	if _won:
		primary=_button(stack,"Продолжить в бесконечном режиме",_endless,true)
		primary.name="ContinueEndless"
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	stack.add_child(row)
	var restart:=_button(row,"Начать заново",_restart,not _won)
	restart.name="PlayAgain"
	_button(row,"Главное меню",_leave).name="ReturnHome"
	if not _won: primary=restart
	primary.grab_focus()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#050d19c9"))

func _label(parent: Control, caption: String, pixels: int, tint: Color) -> void:
	var label:=Label.new()
	label.text=caption
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font",UI.heading() if pixels>18 else UI.body())
	label.add_theme_font_size_override("font_size",pixels)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)

func _button(parent: Control, caption: String, action: Callable, primary := false) -> Button:
	var button:=Button.new()
	button.text=caption
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	UI.button(button,primary,20)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_BACKSPACE:
			get_viewport().set_input_as_handled()
			_restart()

func _dismiss() -> void:
	hide()
	game.summary=null
	get_tree().paused=false
	Input.mouse_mode=_mouse
	queue_free()

func _endless() -> void:
	if not visible or not _won: return
	game.arcade_horde.continue_endless()
	_dismiss()
	game._update_hud()

func _restart() -> void:
	if not visible: return
	_dismiss()
	game.restart_fort.emit(false)

func _leave() -> void:
	if not visible: return
	_dismiss()
	game.return_to_menu.emit()

func _exit_tree() -> void:
	if visible: get_tree().paused=false
