extends CanvasLayer
## Modal choices run while the simulation, input and sounds are paused.
var journey: Node
var veil: ColorRect
var center: CenterContainer
var column: VBoxContainer
var headline: Label
var kicker: Label
var story: Label
var actions: VBoxContainer

func setup(owner_node: Node) -> void:
	journey=owner_node
	layer=12
	process_mode=Node.PROCESS_MODE_ALWAYS
	hide()
	veil=ColorRect.new()
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center=CenterContainer.new()
	veil.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel:=PanelContainer.new()
	center.add_child(panel)
	panel.add_theme_stylebox_override("panel",_frame("#1c1921f8","#af8658",25,19))
	column=VBoxContainer.new()
	panel.add_child(column)
	column.add_theme_constant_override("separation",9)
	kicker=_label(14,"#e8b880")
	headline=_label(28,"#fff0d6")
	headline.add_theme_font_override("font",preload("res://assets/ember-hewn.ttf"))
	story=_label(16,"#e2d7cc")
	story.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	actions=VBoxContainer.new()
	actions.add_theme_constant_override("separation",7)
	column.add_child(actions)

func _frame(fill: String, edge: String, x: int, y: int) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(fill)
	style.border_color=Color(edge)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_top=y
	style.content_margin_bottom=y
	style.content_margin_left=x
	style.content_margin_right=x
	return style

func _label(px: int, tint: String) -> Label:
	var label:=Label.new()
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",Color(tint))
	column.add_child(label)
	return label

func _option(title: String, action: String) -> void:
	var btn:=Button.new()
	btn.name=action
	btn.text=title
	btn.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size",17)
	btn.add_theme_color_override("font_color",Color("#ffefd8"))
	btn.add_theme_stylebox_override("normal",_frame("#824627" if actions.get_child_count()==0 else "#2b2630","#a17b55",12,8))
	btn.add_theme_stylebox_override("hover",_frame("#9a5732","#efbf80",12,8))
	var focus:=_frame("#00000000","#ffd197",0,0)
	focus.set_border_width_all(2)
	btn.add_theme_stylebox_override("focus",focus)
	btn.pressed.connect(journey.respond.bind(action))
	actions.add_child(btn)

func present(kind: String, g: Node3D) -> void:
	for child in actions.get_children():
		actions.remove_child(child)
		child.queue_free()
	var width:=get_viewport().get_visible_rect().size.x
	column.custom_minimum_size.x=minf(435,width-76)
	veil.color=Color("#100d1622" if kind=="victory" else "#100d16a1")
	center.anchor_right=.49 if kind=="victory" and width>=1000 else 1.0
	match kind:
		"pause":
			kicker.text="ТРИ НОЧИ   /   ПАУЗА" if not journey.endless else "ОБОРОНА   /   ПАУЗА"
			headline.text="Огонь под защитой".to_upper()
			story.text="Сохрани огонь три ночи, чтобы клан нашёл дорогу домой. При выходе поход завершится." if not journey.endless else "Поход пройден. При выходе текущая оборона завершится."
			_option("Вернуться в бой" if g.siege.phase=="wave" else "Продолжить","resume")
			_option("Выйти в меню","menu")
		"post":
			kicker.text="ВТОРОЙ РАССВЕТ   /   ДОЗОРНЫЕ"
			headline.text="ВЫБЕРИ ПОСТ"
			story.text="С севера идут 29 врагов, с запада — 8. Куда отправить дозорных? Вожак с юга останется тебе."
			_option("Прикрыть север","north")
			_option("Удерживать запад","west")
		"defeat":
			kicker.text="НОЧЬ %d   /   ОТБИТО %d ИЗ %d"%[g.siege.wave,g.siege.kills,g.siege.opening.queue.size()]
			headline.text="КОСТЁР ПОГАС"
			story.text="Когда прозвучит тревога, вернись к огню. Даже один орк может погасить костёр." if not journey.endless else "Клан спасён. После победы форт выдержал ещё %d ночей."%(journey.nights-3)
			_option("Начать новый поход","retry")
			_option("В меню","menu")
		"victory":
			kicker.text="ТРЕТИЙ РАССВЕТ   /   ПОБЕДА"
			headline.text="КЛАН ВЕРНУЛСЯ"
			story.text="Кузнец, дозорные и семьи нашли дорогу к огню. Твой форт выдержал три ночи. Можно остаться и защищать его дальше."
			_option("Продолжить с этим фортом","continue")
			_option("Завершить поход","menu")
	show()
	actions.get_child(0).grab_focus()

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if journey.screen=="pause": journey.respond("resume")
		elif journey.screen=="defeat": journey.respond("menu")
