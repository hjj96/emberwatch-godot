extends RefCounted
## Rehearsal director. Only the positions, test funds and timing are staged.
## Pathing, damage, prices, placement, collisions and the paid rebuild stay live.
## No persistent progress is written by this test.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const TITLE := "Пролом и перестройка"
const COST := 5
var panel: Control
var g: Node3D
var phase := 0 # 0 idle, 1 bypass, 2 break, 3 rebuild, 4 complete, -1 interrupted
var done := 0
var spot := Vector2.INF
var out := Vector2.ZERO
var fence := ""
var scout: Dictionary={}
var squad: Dictionary={}
var saw_detour := false
var last_attacker := ""
var cursor := 0
var origin_time := 0.
var marker: Node3D
var card: PanelContainer
var checklist: Label
var hint_key := ""
var next_action: Button
var start_button: Button
var warning: Label
var confirm := false
var pending := false

func setup(ui: Control, column: Control) -> void:
	panel=ui
	g=panel.g
	var toolbar: HBoxContainer=panel.row(column)
	panel.grow(panel.label(toolbar,TITLE,17,UI.TEXT))
	start_button=panel.button("Репетиция…",start_pressed,true)
	toolbar.add_child(start_button)
	warning=panel.label(column,"Короткий обход, закрытый фланг, новый забор за 5 монет.",16,UI.MUTED)
	warning.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func disarm() -> void:
	confirm=false
	if is_instance_valid(start_button):
		start_button.text="Повторить…" if phase!=0 else "Репетиция…"
		warning.add_theme_color_override("font_color",UI.MUTED)
		warning.text="Сначала выйдет один орк, затем отряд из четырёх."

func start_pressed() -> void:
	if pending or not panel.opened: return
	if phase==0 and not confirm:
		confirm=true
		start_button.text=LANG.t("Начать новый тест")
		warning.add_theme_color_override("font_color",UI.DANGER)
		warning.text=LANG.t("Текущий забег будет заменён. Тест начнётся с нуля на той же карте.")
		return
	pending=true
	panel.toggle()
	_restart.call_deferred()

func _restart() -> void:
	if not is_instance_valid(g) or not g.is_inside_tree() or g.is_queued_for_deletion(): return
	var fort: Node=g.get_parent()
	if not is_instance_valid(fort) or fort.get("session")!=g or not fort.has_method("_open_live"): return
	# Use the normal fresh-session entry point, so a repeat never inherits the
	# previous session's events, crew, wallet, tuning, debris or spawn queue.
	fort._open_live(str(g.map_id),"arcade_horde")
	var fresh: Node3D=fort.session
	if is_instance_valid(fresh) and is_instance_valid(fresh.engineering):
		fresh.engineering.breach.begin()

func begin() -> void:
	var arcade: Node=g.get("arcade_horde")
	if not is_instance_valid(arcade): return
	_make_card()
	panel.set_physics_process(true)
	origin_time=g.now
	arcade.due=INF
	if is_instance_valid(arcade.banner): arcade.banner.hide()
	if is_instance_valid(arcade.emblem): arcade.emblem.hide()
	g.progress.coins=20 # 1 centre + 2 shoulders + 1 replacement; no mining or hidden refill.
	for z in [-6,6,-8,8,10,-10]:
		var p:=Vector2(1,z)
		var axis:=Vector2(0,signf(z))
		g.position_xz=p+Vector2.RIGHT*5
		if g.build._placement(g.build.snap("fence",p-Vector2(2,0),0),"",false)!="": continue
		if g.build._placement(g.build.snap("fence",p+Vector2(2,0),0),"",false)!="": continue
		if g._blocked(p+axis*2.9,p+axis*2.9,0.,.4): continue
		fence=arcade.place("fence",p)
		if fence!="":
			spot=p
			out=axis
			break
	if not spot.is_finite() or not g.siege.begin():
		_fail("Не найдена свободная испытательная площадка.")
		return
	g.siege.opening.queue=[]
	cursor=g.events.size()
	scout=_foe(spot+out*2.7,0)
	if scout.is_empty():
		_fail("Разведчик не вышел на поле.")
		return
	_mark_slot()
	phase=1
	_view("Разведчик ищет свободный край забора.")

func _foe(at: Vector2, order: int) -> Dictionary:
	# Lab and scripted actors share a serial namespace; don't advance the
	# normal wave cursor. Use the genuine siege spawn rather than a dummy.
	panel.lab.sequence+=1
	var before: int=g.siege.enemies.size()
	var cursor_was: int=g.siege.spawn_index
	g.siege.spawn_index=order
	g.siege._spawn({"portal":0,"type":"orc","rank":order,"x":at.x,"z":at.y,"lab_tag":panel.lab.sequence})
	g.siege.spawn_index=cursor_was
	if g.siege.enemies.size()==before: return {}
	var foe: Dictionary=g.siege.enemies.back()
	foe.goal=Vector2.ZERO
	return foe

func observe() -> void:
	if phase<=0 or phase==4 or g.get_tree().paused: return
	var log: Array=g.events
	# Read only new events and only while this one rehearsal is active.
	while cursor<log.size():
		var e: Dictionary=log[cursor]
		cursor+=1
		match str(e.get("kind","")):
			"arcadeFenceDetour":
				if phase==1 and e.get("foe","")==scout.get("id","") and e.get("fence","")==fence: saw_detour=true
			"raidHit":
				if phase==2 and e.get("target","")==fence: last_attacker=str(e.get("source",""))
			"breach":
				if phase==2 and e.get("target","")==fence and squad.has(last_attacker):
					phase=3;done=2
					# Keep the breach open for the player, with an explicit reason
					# for stopping the controlled drill's attackers.
					_retire_drill_foes(squad)
					# The drill ends its scripted attack without a wave-clear payout.
					g.siege.phase="rehearsal"
					g._say(LANG.t("Пролом подтверждён. Площадка освобождена для ремонта."))
					_view("Отряд отозван. Восстанови отмеченную клетку.")
			"arcadeBuild":
				if phase==3 and e.get("type","")=="fence" and int(e.get("cost",-1))==g.arcade_horde.coin_cost(COST) and e.get("id","")!=fence:
					var row: Dictionary=g.build.records.get(e.id,{})
					# Both 0° and 180° close the same horizontal edge.
					if not row.is_empty() and Vector2(row.x,row.z).is_equal_approx(spot) and is_zero_approx(sin(float(row.yaw))):
						phase=4;done=3
						_view("Участок снова защищён. Повтори испытание через F3.")
						g.get("arcade_horde").updated=-10.0
						g._update_hud()
						panel.set_physics_process(false)
						return
	if phase==1:
		if int(scout.get("hp",0))<=0 or not is_instance_valid(scout.get("node")):
			_fail("Разведчик выбыл до обхода.")
		elif saw_detour and out.dot(Vector2(scout.at)-spot)<-.52:
			var row: Dictionary=g.build.records.get(fence,{})
			if row.is_empty() or row.hp!=row.max_hp:
				_fail("Центральная секция повреждена до обхода.")
				return
			_close_sides()
	if phase in [1,2] and (g.siege.phase!="wave" or g.now-origin_time>60.):
		_fail("Условия испытания изменились. Можно повторить.")

func _retire_drill_foes(ids: Dictionary) -> void:
	for i in range(g.siege.enemies.size()-1,-1,-1):
		var foe: Dictionary=g.siege.enemies[i]
		if not ids.has(foe.id): continue
		foe.hp=0 # In-flight projectile references must see a retired actor.
		if is_instance_valid(foe.node): foe.node.queue_free()
		g.siege.enemies.remove_at(i)

func _close_sides() -> void:
	done=1
	_retire_drill_foes({scout.id:true})
	var a: Node=g.get("arcade_horde")
	if a.place("fence",spot-Vector2(2,0))=="" or a.place("fence",spot+Vector2(2,0))=="":
		_fail("Нет места для боковых секций.")
		return
	for i in 4:
		var foe:=_foe(spot+out*(1.9+float(i)*.78)+Vector2((i%2)*.42,0),i+1)
		if not foe.is_empty(): squad[foe.id]=true
	if squad.size()!=4:
		_fail("Не удалось собрать отряд.")
		return
	phase=2
	_view("Фланги закрыты. Смотри, куда бьёт отряд.")

func rebuild() -> void:
	if phase!=3 or panel.opened or g.get_tree().paused: return
	var a: Node=g.get("arcade_horde")
	var id: String=a.place("fence",spot)
	if id=="": _view("Пока нельзя построить. ",str(g.message))
	else: observe()

func intercept_empty_wave() -> bool:
	if phase not in [1,2]: return false
	_fail("Тестовый отряд выбыл до цели. Волна и монеты не начислены.")
	return true

func _fail(reason: String) -> void:
	phase=-1
	g.siege.phase="rehearsal"
	panel.set_physics_process(false)
	_view(reason)

func _make_card() -> void:
	card=PanelContainer.new()
	panel.add_child(card)
	panel.move_child(card,0) # underneath the pause shade
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	card.offset_left=-366;card.offset_right=-24;card.offset_top=-96;card.offset_bottom=96
	card.add_theme_stylebox_override("panel",UI.oak_box(24,22))
	card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var col:=VBoxContainer.new()
	col.mouse_filter=Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation",8)
	card.add_child(col)
	var title: Label=panel.label(col,"ПОЛИГОН   /   ПРОЛОМ",17,UI.GOLD)
	title.add_theme_font_override("font",UI.heading())
	checklist=panel.label(col,"",16,UI.TEXT)
	checklist.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	next_action=panel.button("",rebuild,true)
	col.add_child(next_action);next_action.hide()
	refresh_price()

func refresh_price() -> void:
	if is_instance_valid(next_action):
		next_action.text=LANG.t("Восстановить здесь   ·   ")+g.arcade_horde.coin_label(COST)

func refresh_language() -> void:
	if not is_instance_valid(checklist): return
	refresh_price()
	_view(hint_key)

func _view(source: String, extra := "") -> void:
	# A placement failure is temporary. Keep the underlying objective for translation.
	if extra.is_empty(): hint_key = source
	var hint := LANG.t(source) + extra
	if phase == -1: hint += LANG.t("  Повтори через F3.")
	var steps:=PackedStringArray()
	for i in 3:
		steps.append(("✓ " if i<done else "· ")+[LANG.t("Обход"),LANG.t("Пролом"),LANG.t("Ремонт")][i])
	checklist.text="%s\n\n%s"%["   ".join(steps),hint]
	next_action.visible=phase==3
	if is_instance_valid(marker): marker.visible=phase!=4 and phase!=-1

func _mark_slot() -> void:
	marker=Node3D.new();marker.name="RehearsalSlot";g.add_child(marker)
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.albedo_color=Color("#ffce78")
	for x in [-1,1]:
		for z in [-1,1]:
			var p:=spot+Vector2(x*1.14,z*.48)
			for axis in 2:
				var m:=BoxMesh.new();m.size=Vector3(.32,.08,.07) if axis==0 else Vector3(.07,.08,.24)
				var cube:=MeshInstance3D.new()
				cube.mesh=m;cube.material_override=mat;cube.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				marker.add_child(cube)
				cube.position=Vector3(p.x-(x*.13 if axis==0 else 0.),g.ground(p)+.095,p.y-(z*.09 if axis==1 else 0.))
