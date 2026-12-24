extends Control
## A pause-safe, session-only QA console. No global input mappings or cheat flags.
const Lab=preload("res://scenes/engineering_lab.gd")
const GOLD:=Color("#eab777")
const CREAM:=Color("#fff0d3")
const SOFT:=Color("#d4c3b2")
const MOSS:=Color("#acd2a4")
var lab:=Lab.new()
var breach: RefCounted
var g:Node3D
var launcher:Button
var shade:ColorRect
var shell:PanelContainer
var headline:Label
var status:Label
var gold_switch:CheckButton
var spawn_switch:CheckButton
var tabs:Array[Button]=[]
var pages:Array[VBoxContainer]=[]
var picks:={}
var nfoes:SpinBox
var amount:SpinBox
var sliders:={}
var opened:=false
var old_mouse:Input.MouseMode
var old_pause:=false
var alt_cursor:=false

func box(bg:Color,edge:Color,margin:int=8)->StyleBoxFlat:
	var b:=StyleBoxFlat.new()
	b.bg_color=bg;b.border_color=edge;b.set_border_width_all(1);b.set_corner_radius_all(7)
	b.content_margin_left=margin;b.content_margin_right=margin;b.content_margin_top=margin/2.;b.content_margin_bottom=margin/2.
	return b

func button(title:String,cb:Callable,primary:=false)->Button:
	var b:=Button.new();b.text=title;b.custom_minimum_size.y=38
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal",box(Color("#67432f") if primary else Color("#302c33"),Color("#c18d54") if primary else Color("#60535a"),12))
	b.add_theme_stylebox_override("hover",box(Color("#5a4140"),GOLD,12))
	b.add_theme_color_override("font_color",CREAM)
	b.pressed.connect(cb)
	return b

func label(parent:Control,title:String,px:int=16,tint:Color=SOFT)->Label:
	var l:=Label.new();l.text=title;l.add_theme_font_size_override("font_size",px);l.add_theme_color_override("font_color",tint)
	parent.add_child(l);return l

func row(parent:Control)->HBoxContainer:
	var h:=HBoxContainer.new();h.add_theme_constant_override("separation",10);parent.add_child(h);return h

func grow(c:Control)->void: c.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _switch(parent:Control,title:String,tip:String,enabled:bool,change_setting:Callable)->CheckButton:
	var control:=CheckButton.new()
	var caption:=func(on:bool): control.text=title+("  ·  Вкл" if on else "  ·  Выкл")
	caption.call(enabled)
	control.tooltip_text=tip
	control.button_pressed=enabled
	control.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	control.custom_minimum_size.y=36
	control.add_theme_stylebox_override("normal",box(Color("#27242d"),Color("#504751"),12))
	control.add_theme_stylebox_override("pressed",box(Color("#30392e"),Color("#73886b"),12))
	control.add_theme_stylebox_override("hover",box(Color("#413136"),GOLD,12))
	control.add_theme_stylebox_override("hover_pressed",box(Color("#354633"),MOSS,12))
	control.add_theme_color_override("font_color",SOFT)
	control.add_theme_color_override("font_pressed_color",MOSS)
	control.add_theme_color_override("button_checked_color",MOSS)
	control.toggled.connect(caption)
	control.toggled.connect(change_setting)
	grow(control)
	parent.add_child(control)
	return control

func choose(parent:Control,key:String,title:String,items:Array)->OptionButton:
	var h:=row(parent);grow(label(h,title))
	var opt:=OptionButton.new();opt.custom_minimum_size=Vector2(265,34)
	for s in items: opt.add_item(str(s))
	h.add_child(opt);picks[key]=opt;return opt

func number(parent:Control,title:String,initial:int,maximum:int)->SpinBox:
	var h:=row(parent);grow(label(h,title))
	var n:=SpinBox.new();n.min_value=1;n.max_value=maximum;n.step=1;n.value=initial;n.custom_minimum_size=Vector2(130,34)
	h.add_child(n);return n

func setup(live:Node3D)->void:
	set_physics_process(false) # Only a running rehearsal needs event observations.
	g=live;lab.setup(g);name="EngineeringPanel";process_mode=Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter=Control.MOUSE_FILTER_IGNORE
	launcher=button("Инженер  ·  F3",toggle)
	add_child(launcher);launcher.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	launcher.offset_left=-400;launcher.offset_right=-249;launcher.offset_top=23;launcher.offset_bottom=62
	launcher.tooltip_text="F3: открыть панель. Alt: показать курсор."
	shade=ColorRect.new();shade.color=Color("#100e149a");add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.hide()
	shell=PanelContainer.new();shade.add_child(shell);shell.add_theme_stylebox_override("panel",box(Color("#211e28fa"),Color("#a57950"),22))
	shell.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	shell.offset_left=-365;shell.offset_right=365;shell.offset_top=-244;shell.offset_bottom=244
	var col:=VBoxContainer.new();col.add_theme_constant_override("separation",11);shell.add_child(col)
	var cap:=row(col);grow(label(cap,"EMBERWATCH   /   ПОЛИГОН",13,GOLD));label(cap,"●   НА ПАУЗЕ",13,MOSS)
	var title:=row(col);grow(label(title,"Инженерная панель",30,CREAM));title.add_child(button("Закрыть  ·  F3",toggle))
	headline=label(col,"",15,SOFT)
	var switches:=row(col)
	switches.add_theme_constant_override("separation",36)
	gold_switch=_switch(switches,"Бесконечное золото","Строительство, улучшения и ремонт без списания монет.",g.arcade_horde.infinite_gold,_toggle_gold)
	spawn_switch=_switch(switches,"Автоспавн врагов","Выключи, чтобы остановить волны и таймер вождя. Враги на поле продолжат бой.",g.arcade_horde.auto_spawn,_toggle_spawn)
	var nav:=row(col)
	var names:=["01   Враги","02   Снабжение","03   Физика"]
	for i in names.size():
		var tab:=button(names[i],switch_page.bind(i));grow(tab);nav.add_child(tab);tabs.append(tab)
	var sep:=HSeparator.new();col.add_child(sep)
	var scroll:=ScrollContainer.new();scroll.custom_minimum_size.y=214;scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;col.add_child(scroll)
	var stack:=VBoxContainer.new();grow(stack);scroll.add_child(stack)
	for i in 3:
		var page:=VBoxContainer.new();page.add_theme_constant_override("separation",7);grow(page);stack.add_child(page);pages.append(page)
	if is_instance_valid(g.get("arcade_horde")):
		shell.offset_top-=62
		shell.offset_bottom+=62
		var camera:=choose(pages[0],"camera","Камера",["Вид сверху","От третьего лица"])
		camera.item_selected.connect(change_camera)
		breach=preload("res://scenes/engineering_breach.gd").new()
		breach.setup(self,pages[0])
	choose(pages[0],"foe","Кого вывести",Lab.FOES);choose(pages[0],"point","Откуда появятся",Lab.POINTS)
	nfoes=number(pages[0],"Число бойцов  ·  до 100 за раз",10,100)
	var actions:=row(pages[0]);actions.add_child(button("Выпустить отряд",spawn,true));actions.add_child(button("Убрать тестовых",clear))
	label(pages[0],"Ручной вызов работает и без автоспавна. На поле может быть до 150 врагов.",14)
	var keys:=lab.supply_keys();var names_list:Array=[]
	for key in keys: names_list.append(lab.supply_name(key))
	var list:=choose(pages[1],"supply","Куда и что добавить",names_list)
	for i in keys.size(): list.set_item_metadata(i,keys[i])
	amount=number(pages[1],"Количество",50,9999)
	var tools:=row(pages[1]);tools.add_child(button("Добавить",supply,true));tools.add_child(button("Вылечить героя и костёр",heal))
	label(pages[1],"Монеты идут в кошелёк. Склад и сумка учитываются отдельно.",14)
	for info in [["hero_speed","Скорость героя",.25,3.],["orc_speed","Скорость орков",.25,3.],["monster_speed","Скорость прочих врагов",.25,3.],["hero_mass","Масса героя в толпе",.25,4.],["orc_mass","Масса орков в толпе",.25,4.],["knockback","Импульс от удара",0.,3.]]:
		var h:=row(pages[2]);var t:=label(h,info[1],15);t.custom_minimum_size.x=204
		var bar:=HSlider.new();bar.min_value=info[2];bar.max_value=info[3];bar.step=.05;bar.value=1.;grow(bar);h.add_child(bar)
		var value:=label(h,"1.00×",15,CREAM);value.custom_minimum_size.x=60;sliders[info[0]]=[bar,value]
		bar.value_changed.connect(change.bind(info[0],value))
	pages[2].add_child(button("Вернуть обычную физику",reset))
	status=label(col,"Изменения действуют только в текущем забеге.",14,MOSS)
	switch_page(0)

func change_camera(index:int)->void:
	g.arcade_horde.top_view=index==0
	# The panel keeps the cursor until it closes, even after several switches.
	old_mouse=Input.MOUSE_MODE_VISIBLE if index==0 else Input.MOUSE_MODE_CAPTURED
	g.crosshair.visible=index!=0
	g._update_view(0.0,true)

func switch_page(idx:int)->void:
	for i in pages.size():
		pages[i].visible=i==idx;tabs[i].modulate=Color.WHITE if i==idx else Color("#b1a39d")
		tabs[i].add_theme_color_override("font_color",GOLD if i==idx else CREAM)

func change(v:float,key:String,readout:Label)->void:
	lab.physics(key,v);readout.text="%.2f×"%v

func refresh()->void:
	var wallet: String="∞  (в запасе %d)"%g.progress.coins if g.arcade_horde.infinite_gold else str(g.progress.coins)
	headline.text="%s   ·   Волна %d   ·   Врагов: %d   ·   Монеты: %s"%[str(g.map_id).capitalize(),int(g.siege.wave),g.siege.enemies.size(),wallet]

func _toggle_gold(enabled:bool)->void:
	g.arcade_horde.infinite_gold=enabled
	g.build.preview()
	if breach: breach.refresh_price()
	status.text="Монеты не тратятся. Подобранное золото остаётся в запасе." if enabled else "Обычные цены восстановлены."
	_refresh_settings()

func _toggle_spawn(enabled:bool)->void:
	g.arcade_horde.auto_spawn=enabled
	status.text="Автоспавн возобновлён." if enabled else "Новые враги и вождь не появятся. Враги на поле продолжат бой."
	_refresh_settings()

func _refresh_settings()->void:
	lab.edited=true
	g.arcade_horde.updated=-10.0
	g._update_hud()
	refresh()

func spawn()->void:
	var n:=lab.spawn(picks.foe.selected,picks.point.selected,roundi(nfoes.value))
	status.text="Вышли на поле: %d. Закрой панель, чтобы продолжить."%n if n else "Никого не добавлено: нет места, достигнут лимит или бой завершён."
	refresh()

func clear()->void:
	var n:=lab.clear_spawns();status.text="Убрано тестовых бойцов: %d. Бойцы волны остались."%n;refresh()

func supply()->void:
	var p:OptionButton=picks.supply;var key:=str(p.get_item_metadata(p.selected))
	var n:=lab.grant(key,roundi(amount.value));status.text="%s: +%d."%[lab.supply_name(key),n];refresh()

func heal()->void:
	lab.heal();status.text="Герой: %d ОЗ. Костёр: %d ОЗ."%[g.hp,g.siege.fire];refresh()

func reset()->void:
	lab.reset_physics()
	for i in sliders.values():
		i[0].set_value_no_signal(1.0);i[1].text="1.00×"
	status.text="Скорости, массы и импульс снова стандартные."

func toggle()->void:
	if opened:
		if breach: breach.disarm()
		opened=false;shade.hide();launcher.show();get_tree().paused=old_pause;Input.mouse_mode=old_mouse
		g.cancel_melee_input();get_viewport().gui_release_focus()
	else:
		if not g.play_focused: return
		old_pause=get_tree().paused;old_mouse=Input.MOUSE_MODE_CAPTURED if alt_cursor else Input.mouse_mode
		alt_cursor=false
		if is_instance_valid(g.build_wheel): g.build_wheel.close_wheel(false,false)
		g.cancel_melee_input();opened=true;get_tree().paused=true;shade.show();launcher.hide()
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE;refresh()

func _input(e:InputEvent)->void:
	if g.experience and g.experience.overlay and g.experience.overlay.opened: return
	if not opened and g.battle_forge and is_instance_valid(g.battle_forge.workbench): return
	if not e is InputEventKey or e.echo: return
	if e.physical_keycode==KEY_ALT and not opened:
		if e.pressed and g.play_focused and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
			alt_cursor=true;Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		elif not e.pressed and alt_cursor:
			alt_cursor=false;Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		return
	if not e.pressed: return
	if e.physical_keycode==KEY_F3 or (opened and e.physical_keycode==KEY_ESCAPE):
		toggle();get_viewport().set_input_as_handled()

func _physics_process(_dt:float)->void:
	if breach: breach.observe()

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and alt_cursor:
		alt_cursor=false;Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _exit_tree()->void:
	if opened:
		get_tree().paused=old_pause;Input.mouse_mode=old_mouse
