extends Control
## A pause-safe, session-only QA console. No global input mappings or cheat flags.
const LANG = preload("res://scenes/language.gd")
const Lab=preload("res://scenes/engineering_lab.gd")
const UI = preload("res://scenes/ember_ui.gd")
const BASE_CARD_GRANT := 10
var lab:=Lab.new()
var breach: RefCounted
var g:Node3D
var shade:ColorRect
var shell:PanelContainer
var headline:Label
var status:Label
var sections_switch:CheckButton
var spawn_switch:CheckButton
var tower_cards:Button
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

func button(title:String,cb:Callable,primary:=false)->Button:
	var b:=Button.new()
	b.text=title
	UI.button(b,primary,17)
	b.pressed.connect(cb)
	return b

func label(parent:Control,title:String,px:int=17,tint:Color=UI.MUTED)->Label:
	var l:=Label.new()
	l.text=title
	l.add_theme_font_override("font",UI.body())
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	parent.add_child(l)
	return l

func row(parent:Control)->HBoxContainer:
	var h:=HBoxContainer.new();h.add_theme_constant_override("separation",10);parent.add_child(h);return h

func grow(c:Control)->void: c.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _switch(parent:Control,title:String,tip:String,enabled:bool,change_setting:Callable)->CheckButton:
	var control:=CheckButton.new()
	control.text=title
	control.tooltip_text=tip
	control.button_pressed=enabled
	UI.button(control,false,17)
	control.custom_minimum_size.y=48
	control.add_theme_font_override("font",UI.body())
	control.add_theme_stylebox_override("pressed",UI.box(UI.RAISED,UI.MINT,7,12,6))
	control.add_theme_stylebox_override("hover_pressed",UI.box(UI.RAISED,UI.GOLD,7,12,6))
	control.add_theme_color_override("font_hover_pressed_color",UI.MINT)
	control.add_theme_color_override("button_checked_color",UI.GOLD)
	control.add_theme_color_override("button_unchecked_color",UI.MUTED)
	control.toggled.connect(change_setting)
	grow(control)
	parent.add_child(control)
	return control

func choose(parent:Control,key:String,title:String,items:Array)->OptionButton:
	var h:=row(parent);grow(label(h,title))
	var opt:=OptionButton.new()
	UI.button(opt)
	opt.add_theme_font_override("font",UI.body())
	opt.custom_minimum_size.x=344
	var popup:=opt.get_popup()
	popup.add_theme_font_override("font",UI.body())
	popup.add_theme_font_size_override("font_size",17)
	popup.add_theme_color_override("font_color",UI.TEXT)
	popup.add_theme_color_override("font_hover_color",UI.GOLD)
	popup.add_theme_constant_override("v_separation",10)
	popup.add_theme_stylebox_override("panel",UI.box(UI.INK,UI.LINE,7,10,8))
	popup.add_theme_stylebox_override("hover",UI.box(UI.RAISED,UI.LINE,4))
	for s in items: opt.add_item(str(s))
	h.add_child(opt);picks[key]=opt;return opt

func number(parent:Control,title:String,initial:int,maximum:int)->SpinBox:
	var h:=row(parent);grow(label(h,title))
	var n:=SpinBox.new();n.min_value=1;n.max_value=maximum;n.step=1;n.value=initial;n.custom_minimum_size=Vector2(152,42)
	var field:=n.get_line_edit()
	field.add_theme_font_override("font",UI.body())
	field.add_theme_font_size_override("font_size",17)
	field.add_theme_color_override("font_color",UI.TEXT)
	field.add_theme_color_override("caret_color",UI.GOLD)
	field.add_theme_stylebox_override("normal",UI.box(UI.INK,UI.LINE,7,12,6))
	field.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,UI.MINT,7))
	h.add_child(n);return n

func setup(live:Node3D)->void:
	set_physics_process(false) # Only a running rehearsal needs event observations.
	g=live;lab.setup(g);name="EngineeringPanel";process_mode=Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter=Control.MOUSE_FILTER_IGNORE

	shade=ColorRect.new()
	shade.color=Color("#060e1ac4")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()
	shell=PanelContainer.new()
	shade.add_child(shell)
	shell.add_theme_stylebox_override("panel",UI.oak_box(32,26))
	shell.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	shell.offset_left=-420
	shell.offset_right=420
	shell.offset_top=-340
	shell.offset_bottom=340
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",12)
	shell.add_child(col)
	var cap:=row(col)
	grow(label(cap,"EMBERWATCH   /   ПОЛИГОН",15,UI.GOLD))
	label(cap,"●   НА ПАУЗЕ",15,UI.MINT)
	var title:=row(col)
	var heading:=label(title,"ИНЖЕНЕРНАЯ ПАНЕЛЬ",32,UI.TEXT)
	heading.add_theme_font_override("font",UI.heading())
	grow(heading)
	title.add_child(button("Закрыть  ·  F3",toggle))
	headline=label(col,"",17,UI.MUTED)
	headline.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var switches:=row(col)
	sections_switch=_switch(switches,"Бесконечные секции","Стены не расходуют запас секций.",g.arcade_horde.infinite_sections,_toggle_sections)
	spawn_switch=_switch(switches,"Автоматические волны","Запускает волны врагов и таймер вождя. При отключении враги на поле продолжат бой.",g.arcade_horde.auto_spawn,_toggle_spawn)
	var nav:=row(col)
	var names:=["01   Враги","02   Снабжение","03   Физика"]
	for i in names.size():
		var tab:=button(names[i],switch_page.bind(i));grow(tab);nav.add_child(tab);tabs.append(tab)
	var sep:=ColorRect.new()
	sep.color=UI.LINE
	sep.custom_minimum_size.y=1
	col.add_child(sep)
	var scroll:=ScrollContainer.new()
	scroll.custom_minimum_size.y=214
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.add_theme_stylebox_override("panel",UI.box(Color(UI.INK,.62),UI.LINE,7,14,10))
	var thumb:=scroll.get_v_scroll_bar()
	thumb.add_theme_stylebox_override("scroll",UI.box(UI.INK,UI.LINE,5,5,0))
	thumb.add_theme_stylebox_override("grabber",UI.box(UI.LINE,UI.RAISED,5,5,9))
	thumb.add_theme_stylebox_override("grabber_highlight",UI.box(UI.GOLD,UI.LINE,5,5,9))
	thumb.add_theme_stylebox_override("grabber_pressed",UI.box(UI.MINT,UI.GOLD,5,5,9))
	col.add_child(scroll)
	var stack:=VBoxContainer.new();grow(stack);scroll.add_child(stack)
	for i in 3:
		var page:=VBoxContainer.new();page.add_theme_constant_override("separation",10);grow(page);stack.add_child(page);pages.append(page)
	if is_instance_valid(g.get("arcade_horde")):
		breach=preload("res://scenes/engineering_breach.gd").new()
		breach.setup(self,pages[0])
	choose(pages[0],"foe","Тип противника",Lab.FOES);choose(pages[0],"point","Место появления",Lab.POINTS)
	nfoes=number(pages[0],"Число бойцов  ·  от 1 до 100",10,100)
	var actions:=row(pages[0]);actions.add_child(button("Выпустить отряд",spawn,true));actions.add_child(button("Убрать тестовый отряд",clear))
	label(pages[0],"Отряд можно вызвать и без волн.",16)
	var keys:=lab.supply_keys()
	var list:=choose(pages[1],"supply","Запасы и снаряжение",keys)
	for i in keys.size(): list.set_item_metadata(i,keys[i])
	amount=number(pages[1],"Количество",50,9999)
	var tools:=row(pages[1]);tools.add_child(button("Добавить",supply,true));tools.add_child(button("Восстановить здоровье героя и костра",heal))
	label(pages[1],"Одна секция на каждый участок стены.",16)
	tower_cards=button("",_grant_tower_cards)
	tower_cards.tooltip_text="Карты появятся над шкалой опыта. Shift + колесо листает страницы. Повторное нажатие добавит ещё один комплект."
	pages[1].add_child(tower_cards)
	for info in [["hero_speed","Скорость героя",.25,3.],["orc_speed","Скорость орков",.25,3.],["monster_speed","Скорость прочих врагов",.25,3.],["hero_mass","Масса героя в толпе",.25,4.],["orc_mass","Масса орков в толпе",.25,4.],["knockback","Импульс от удара",0.,3.]]:
		var h:=row(pages[2]);var t:=label(h,info[1],17);t.custom_minimum_size.x=246
		var bar:=HSlider.new();bar.min_value=info[2];bar.max_value=info[3];bar.step=.05;bar.value=1.;grow(bar);h.add_child(bar)
		UI.slider(bar)
		var value:=label(h,"",17,UI.TEXT);value.custom_minimum_size.x=60;sliders[info[0]]=[bar,value]
		bar.value_changed.connect(change.bind(info[0],value))
	pages[2].add_child(button("Вернуть обычную физику",reset))
	status=label(col,"",16,UI.MINT)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	switch_page(0)
	refresh_language()

# Keep the selected entries, custom physics and active rehearsal. Plain labels
# use Godot auto-translation; formatted strings need the original data again.
func refresh_language()->void:
	tower_cards.text=LANG.t("Открыть все базовые башни и выдать по %d карт")%BASE_CARD_GRANT
	status.text=LANG.t("Изменения действуют только в текущем забеге.")
	for pair in sliders.values():
		pair[1].text=LANG.decimal("%.2f×"%pair[0].value)
	var list: OptionButton=picks.supply
	for i in list.item_count:
		list.set_item_text(i,lab.supply_name(str(list.get_item_metadata(i))))
	if breach: breach.refresh_language()
	refresh()

func switch_page(idx:int)->void:
	for i in pages.size():
		var active:=i==idx
		pages[i].visible=active
		var tab:=tabs[i]
		UI.button(tab,active,17)

func change(v:float,key:String,readout:Label)->void:
	lab.physics(key,v);readout.text=LANG.decimal(("%.2f×"%v))

func refresh()->void:
	# The field HUD excludes lab actors. The engineer also sees manual spawns.
	var alive:=0
	for foe: Dictionary in g.siege.enemies:
		if foe.hp>0: alive+=int(foe.get("units",1))
	headline.text=LANG.t("%s   ·   Волна %d   ·   Враги  %d   ·   Секции  %s")%[str(g.map_id).capitalize(),int(g.siege.wave),alive,g.arcade_horde.stock_text()]

func _toggle_sections(enabled:bool)->void:
	g.arcade_horde.infinite_sections=enabled
	g.build.preview()
	if breach: breach.refresh_stock()
	status.text=LANG.t("Запас секций не расходуется.") if enabled else LANG.t("Секции снова расходуются.")
	_refresh_settings()

func _toggle_spawn(enabled:bool)->void:
	g.arcade_horde.auto_spawn=enabled
	status.text=LANG.t("Автоматические волны включены.") if enabled else LANG.t("Новые враги и вождь не появятся. Враги на поле продолжат бой.")
	_refresh_settings()

func _refresh_settings()->void:
	lab.edited=true
	g.arcade_horde.updated=-10.0
	g._update_hud()
	refresh()

func spawn()->void:
	if g.arcade_horde.break_left>0:
		status.text=LANG.t("Сейчас передышка. Отряд можно выпустить со следующей волны.")
		return
	var n:=lab.spawn(picks.foe.selected,picks.point.selected,roundi(nfoes.value))
	status.text=LANG.t("В отряде %d %s. Закрой панель, чтобы продолжить.")%[n,UI.form(n,LANG.t("боец"),LANG.t("бойца"),LANG.t("бойцов"))] if n else LANG.t("Отряд не вышел. Нет места, достигнут предел или бой завершён.")
	refresh()

func clear()->void:
	var n:=lab.clear_spawns();status.text=LANG.t("Тестовых бойцов убрано — %d. Бойцы волны остались.")%n;refresh()

func supply()->void:
	var p:OptionButton=picks.supply;var key:=str(p.get_item_metadata(p.selected))
	var n:=lab.grant(key,roundi(amount.value));status.text="%s   +%d"%[lab.supply_name(key),n];refresh()

func _grant_tower_cards()->void:
	var forge:Node=g.battle_forge
	for _pack in BASE_CARD_GRANT:
		for id in forge.RECIPES.BASES: forge.grant_card(id)
	status.text=LANG.t("Получено по %d карт каждой из %d башен   ·   Страницы карт — колёсиком") % [BASE_CARD_GRANT, forge.RECIPES.BASES.size()]
	g.build.preview()
	_refresh_settings()

func heal()->void:
	lab.heal();status.text=LANG.t("Здоровье героя  %d   ·   Здоровье костра  %d")%[g.hp,g.siege.fire];refresh()

func reset()->void:
	lab.reset_physics()
	for i in sliders.values():
		i[0].set_value_no_signal(1.0);i[1].text=LANG.t("1,00×")
	status.text=LANG.t("Скорости, массы и импульс снова стандартные.")

func _another_menu_open()->bool:
	if is_instance_valid(g.summary): return true
	if is_instance_valid(g.armory) and g.armory.opened: return true
	if is_instance_valid(g.pause_menu) and g.pause_menu.opened: return true
	if g.experience and g.experience.overlay and g.experience.overlay.opened: return true
	return g.battle_forge != null and is_instance_valid(g.battle_forge.workbench)

func toggle()->void:
	if opened:
		if breach: breach.disarm()
		opened=false;shade.hide();get_tree().paused=old_pause;Input.mouse_mode=old_mouse
		g.cancel_melee_input();get_viewport().gui_release_focus()
	else:
		if not g.play_focused or _another_menu_open(): return
		old_pause=get_tree().paused;old_mouse=Input.MOUSE_MODE_CAPTURED if alt_cursor else Input.mouse_mode
		alt_cursor=false
		g.cancel_melee_input();opened=true;get_tree().paused=true;shade.show()
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE;refresh()

func _input(e:InputEvent)->void:
	if not e is InputEventKey or e.echo: return
	if not opened and _another_menu_open(): return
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
