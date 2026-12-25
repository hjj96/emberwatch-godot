extends Control
## A non-modal, world-anchored inventory. The target and key assignments stay
## fixed until the menu closes. Neither movement nor attacks pause the run.
const UI = preload("res://scenes/ember_ui.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const WIDTH := 264
const ROW := 52
var game: Node3D
var opened := false
var target_id := ""
var keys: Array[int] = []
var _icons := {}
var _source := 0

func setup(live: Node3D) -> void:
	game = live
	name = "TowerInventory"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in RECIPES.BASES:
		_icons[id] = load("res://assets/forge/%d.webp" % id)
	hide()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED: dismiss()

func dismiss() -> void:
	if opened: game.field_hud.queue_redraw()
	opened = false
	target_id = ""
	keys.clear()
	hide()

func refresh() -> void:
	if not game.play_focused or game.hp <= 0 or game.siege.phase not in ["prep","wave"] or get_tree().paused:
		dismiss()
		return
	var current: String = game.build.focused_id
	var rig: Dictionary = game.build.records.get(current,{})
	var merging: bool = not rig.is_empty() and game.battle_forge.CHASSIS.has(rig.type)
	if opened and current != target_id:
		dismiss()
		return
	if not current.is_empty() and not merging:
		dismiss()
		return
	if not merging:
		if not _ground().is_finite():
			dismiss()
			return
	var changed := not visible or current != target_id
	target_id = current
	var center: Vector2 = game.aim_pixel()
	if merging:
		_source = rig.get("forge_id", game.battle_forge.CHASSIS[rig.type])
		center = game.cam.unproject_position(rig.node.global_position + Vector3.UP)
	else:
		_source = 0
	if not opened and (game.build.selected != "" or game.shortcuts_open):
		hide()
		return
	var w := WIDTH if opened else (112 if merging else 208)
	var h := 46 + maxi(keys.size(),1)*ROW if opened else 34
	var viewport: Vector2 = game.field_hud.size
	var corner := center - Vector2(w+143, h*.5)
	if not merging and not opened: corner = center + Vector2(26, 22)
	position = corner.clamp(Vector2(UI.EDGE,85), viewport - Vector2(w+UI.EDGE, h+145)).round()
	show()
	if changed: queue_redraw()

func _ground() -> Vector2:
	var at: Vector2 = game.build.aim_point(Vector2.INF, true)
	if not at.is_finite() or at.distance_to(game.position_xz) > 12.0: return Vector2.INF
	if game.build.obstructs_placement(at): return Vector2.INF
	return at

func _open() -> void:
	game.shortcuts_open = false
	game.build.cancel_dismantle()
	game.build.hide_selection()
	game.build.update_focus()
	refresh()
	if not visible:
		if game.hp > 0 and game.siege.phase in ["prep","wave"]:
			game._say("Подойди к башне или наведи прицел на землю")
		return
	for id in RECIPES.BASES:
		if game.battle_forge.card_count(id) > 0: keys.append(id)
	opened = true
	game.field_hud.queue_redraw()
	refresh()
	queue_redraw()

func _choose(index: int) -> void:
	if index >= keys.size(): return
	var id := keys[index]
	# Revalidate on the actual input frame, including a disappearing target.
	var rig: Dictionary = game.build._center_target()
	if rig.get("id","") != target_id:
		dismiss()
		return
	var forge: Node = game.battle_forge
	var success := false
	if target_id == "":
		var at := _ground()
		if not at.is_finite():
			dismiss()
			return
		success = not forge.place_card(id, at, game.build.rotation_index).is_empty()
	else:
		success = forge.fuse(target_id, id)
	if success: dismiss()

func handle(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and opened:
		dismiss()
	elif event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if code == KEY_F:
			if opened: dismiss()
			else: _open()
		elif opened and code == KEY_ESCAPE:
			dismiss()
		elif opened and code >= KEY_1 and code <= KEY_9:
			_choose(code - KEY_1)
		else: return false
	else: return false
	game.field_hud.refresh()
	game._update_hud()
	return true

func _text(value: String, rect: Rect2, px: int, tint: Color, middle := false) -> void:
	var font := ThemeDB.fallback_font
	while px > 12 and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > rect.size.x:
		px -= 1
	var baseline := roundf(rect.get_center().y + (font.get_ascent(px)-font.get_descent(px))*.5)
	draw_string(font, Vector2(rect.position.x,baseline), value, HORIZONTAL_ALIGNMENT_CENTER if middle else HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, px, tint)

func _key(value: String, y: float, tone: Color) -> void:
	var bounds := Rect2(9,y-12,24,24)
	draw_style_box(UI.box(tone,tone,5),bounds)
	_text(value,bounds,16,UI.INK,true)

func _draw() -> void:
	var merging := _source != 0
	var title := "Слить" if merging else "Поставить башню"
	if not opened:
		var w := 112 if merging else 208
		draw_style_box(UI.box(Color(UI.INK,.93),UI.LINE,7),Rect2(0,0,w,34))
		_key("F",17,UI.GOLD)
		_text(title,Rect2(43,0,w-49,34),16,UI.TEXT)
		return
	var forge: Node = game.battle_forge
	var catalog: Dictionary = forge.combat.rules.catalog
	draw_style_box(UI.box(Color(UI.INK,.97),UI.GOLD.darkened(.4),9),Rect2(0,0,WIDTH,46+maxi(1,keys.size())*ROW))
	_text("Слияние" if merging else "Установка",Rect2(14,0,150,38),17,UI.GOLD)
	_text("F   Закрыть",Rect2(160,0,100,38),13,UI.MUTED,true)
	if keys.is_empty():
		_text("Нет карт в инвентаре",Rect2(0,39,WIDTH,ROW),16,UI.TEXT,true)
	for i in keys.size():
		var card := keys[i]
		var result := RECIPES.result(_source,card) if merging else 0
		var y := 38 + i * ROW
		var tone := UI.MINT if result or not merging else UI.MUTED
		draw_style_box(UI.box(UI.PANEL,UI.LINE,6),Rect2(5,y,WIDTH-10,ROW-3))
		_key(str(i+1),y+24,tone)
		draw_texture_rect(_icons[card],Rect2(37,y+2,44,44),false)
		_text(catalog[card].name,Rect2(84,y+3,170,22),15,UI.TEXT)
		_text("×%d" % forge.card_count(card),Rect2(84,y+24,36,21),14,UI.GOLD)
		var subtitle: String = catalog[card].role
		if merging: subtitle = catalog[result].name if result else "Нет рецепта"
		_text(subtitle,Rect2(120,y+24,135,21),13,tone)
