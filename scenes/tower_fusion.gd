extends Control
## A non-modal, world-anchored inventory. The target and key assignments stay
## fixed until the menu closes. Neither movement nor attacks pause the run.
const UI = preload("res://scenes/ember_ui.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const CARD = preload("res://scenes/experience_card.gd")
const UPGRADES = preload("res://scenes/rig_upgrades.gd")
const WHEEL = preload("res://scenes/build_wheel.gd")
const BARRIERS := ["Забор", "Стена"]
const WIDTH := 294
const ROW := 47
const PAGE_SIZE := 8
const UPGRADE_TOP := 106
const GROUND_TOP := 38
const FOOTER := 32
var game: Node3D
var opened := false
var target_id := ""
var keys: Array[int] = []
var boost_cards: Array[Dictionary] = []
var page := 0
var _quantities: Array[int] = []
var _icons := {}
var _source := 0
var _coins := -1.0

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
	_source = 0
	keys.clear()
	boost_cards.clear()
	_quantities.clear()
	page = 0
	hide()

func page_count() -> int:
	return maxi(1, ceili(float(keys.size()+boost_cards.size()) / PAGE_SIZE))

func _rows() -> int:
	return mini(PAGE_SIZE, keys.size()+boost_cards.size()-page*PAGE_SIZE)

func _height() -> int:
	if not _source: return GROUND_TOP + (_rows()+1)*ROW + 5
	return UPGRADE_TOP + maxi(_rows(),1)*ROW + (FOOTER if page_count() > 1 else 5)

func _turn(step: int) -> void:
	if page_count() <= 1: return
	page = posmod(page+step,page_count())
	queue_redraw()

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
	# Only an aimed tower has an idle F prompt. On bare ground the ray
	# test is needed only for opening or keeping the build menu open.
	if not merging and (not opened or not _ground().is_finite()):
		if visible or opened: dismiss()
		return
	var changed := not visible or current != target_id
	target_id = current
	var center: Vector2 = game.aim_pixel()
	if merging:
		_source = rig.get("forge_id", game.battle_forge.CHASSIS[rig.type])
		center = game.cam.unproject_position(rig.node.global_position + Vector3.UP)
	else:
		_source = 0
		if _coins != game.progress.coins:
			_coins = game.progress.coins
			changed = true
	if not opened and (game.build.selected != "" or game.shortcuts_open):
		hide()
		return
	var w := WIDTH if opened else 162
	var h := _height() if opened else 34
	var viewport: Vector2 = game.field_hud.size
	# Keep the reticle, status plates and transient combat message clear.
	var ratio := clampf((viewport.y - 251.0)/h, .5, 1.0)
	scale = Vector2.ONE * ratio
	var extent := Vector2(w,h)*ratio
	var corner := center - Vector2(extent.x+143, extent.y*.5)
	corner.x = minf(corner.x, game.aim_pixel().x - extent.x - 26)
	position = corner.clamp(Vector2(UI.EDGE,106), viewport - extent - Vector2(UI.EDGE,145)).round()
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
	target_id = game.build.focused_id
	opened = true
	refresh()
	if not opened:
		if game.hp > 0 and game.siege.phase in ["prep","wave"]:
			game._say("Подойди к башне или наведи прицел на землю")
		return
	for id in RECIPES.BASES:
		if game.battle_forge.card_count(id) > 0: keys.append(id)
	if _source:
		# Group identical rewards for display only. Preserve the actual first
		# card in each stack so applying one can consume it by identity.
		var stacks := {}
		for card in game.experience.boosts:
			var key := "%s:%d" % [card.stat,card.percent]
			if not stacks.has(key):
				stacks[key] = boost_cards.size()
				boost_cards.append(card)
				_quantities.append(0)
			_quantities[stacks[key]] += 1
	game.field_hud.queue_redraw()
	refresh()
	queue_redraw()

func _choose(index: int) -> void:
	var count := _rows() + (0 if _source else BARRIERS.size())
	if index < 0 or index >= count: return
	index += page*PAGE_SIZE
	# Revalidate on the actual input frame, including a disappearing target.
	var rig: Dictionary = game.build._center_target()
	if rig.get("id","") != target_id:
		dismiss()
		return
	var forge: Node = game.battle_forge
	if target_id == "":
		if not _ground().is_finite():
			dismiss()
			return
		var barrier := index - keys.size()
		var card := keys[index] if barrier < 0 else 0
		dismiss()
		if barrier >= 0: game.select_build_slot(barrier)
		else: forge.select_card(card)
		game.build.preview()
		return
	if index < keys.size():
		if forge.fuse(target_id,keys[index]): dismiss()
	elif forge.apply_boost(target_id,boost_cards[index-keys.size()]):
		dismiss()

func handle(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and opened:
		match event.button_index:
			MOUSE_BUTTON_RIGHT: dismiss()
			MOUSE_BUTTON_WHEEL_UP: _turn(-1)
			MOUSE_BUTTON_WHEEL_DOWN: _turn(1)
			_: return false
	elif event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if code == KEY_F:
			if opened: dismiss()
			else: _open()
		elif opened and code == KEY_ESCAPE:
			dismiss()
		elif opened and code == KEY_F1:
			dismiss()
			return false
		elif opened and code in [KEY_PAGEUP, KEY_PAGEDOWN]:
			_turn(1 if code == KEY_PAGEDOWN else -1)
		elif opened and code >= KEY_1 and code <= KEY_9:
			_choose(code - KEY_1)
		elif opened and code == KEY_0:
			_choose(9)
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

func _key(value: String, y: float, tone: Color, x := 9) -> void:
	var bounds := Rect2(x,y-12,24,24)
	draw_style_box(UI.box(tone,tone,5),bounds)
	_text(value,bounds,16,UI.INK,true)

func _totals(title: String, boosts: Dictionary) -> void:
	draw_style_box(UI.box(UI.PANEL,UI.LINE,6),Rect2(5,35,WIDTH-10,66))
	_text("Бонусы  ·  "+title,Rect2(10,36,WIDTH-20,21),14,UI.TEXT,true)
	var x := 6
	for stat in ["damage","rate","range"]:
		var width := 126 if stat == "rate" else 78
		var value := int(boosts.get(stat,0))
		var tone: Color = CARD.TONES[stat] if value else UI.MUTED
		var label: String = "Дальность" if stat == "range" else CARD.TRAIT[stat]
		_text(label,Rect2(x,57,width,18),13,UI.MUTED,true)
		_text("+%d%%" % value,Rect2(x,74,width,24),16,tone,true)
		x += width

func _tower_row(slot: int, y: int, id: int, catalog: Dictionary) -> void:
	var result := RECIPES.result(_source,id) if _source else 0
	var tone := UI.MINT if result or not _source else UI.MUTED
	_key(str(slot+1),y+22,tone)
	draw_texture_rect(_icons[id],Rect2(37,y+1,42,42),false)
	_text(catalog[id].name,Rect2(84,y+1,WIDTH-94,22),15,UI.TEXT)
	_text("×%d" % game.battle_forge.card_count(id),Rect2(84,y+21,36,21),14,UI.GOLD)
	var subtitle: String = catalog[id].role
	if _source: subtitle = catalog[result].name if result else "Нет рецепта"
	_text(subtitle,Rect2(120,y+21,WIDTH-130,21),13,tone)

# Keep both paid sections on the same page even with all eight tower cards.
func _barriers(y: int) -> void:
	for i in BARRIERS.size():
		var x := 5 + i*143
		var kind: String = game.BUILD_SLOTS[i]
		var price: int = game.arcade_horde.coin_cost(game.arcade_horde.PRICES[kind])
		var tone := UI.GOLD if game.progress.coins >= price else UI.DANGER
		draw_style_box(UI.box(UI.PANEL,UI.LINE,6),Rect2(x,y,141,ROW-3))
		_key(str((keys.size()+i+1)%10),y+22,tone,x+4)
		WHEEL.draw_icon(self,i,Vector2(x+48,y+22),32)
		_text(BARRIERS[i],Rect2(x+68,y+1,70,22),15,UI.TEXT)
		_text(game.build_slot_price(i),Rect2(x+68,y+21,70,21),13,tone)

func _boost_row(slot: int, y: int, index: int, boosts: Dictionary) -> void:
	var card := boost_cards[index]
	var tone: Color = CARD.TONES[card.stat]
	var current := int(boosts.get(card.stat,0))
	var gained := UPGRADES.boost_gain(current,card)
	var after := current + gained
	if gained == 0: tone = UI.MUTED
	_key(str(slot+1),y+22,tone)
	CARD.draw_boost(self,card.stat,Vector2(58,y+22),40)
	_text(CARD.TRAIT[card.stat],Rect2(84,y+1,WIDTH-154,22),15,UI.TEXT)
	_text("+%d%%" % card.percent,Rect2(WIDTH-66,y,58,23),16,tone,true)
	_text("×%d" % _quantities[index],Rect2(84,y+21,36,21),14,UI.GOLD)
	var result := "Даст +%d%% · Итог +%d%%" % [gained,after] if gained else "Предел достигнут"
	_text(result,Rect2(114,y+21,WIDTH-122,21),13,tone)

func _draw() -> void:
	if not opened:
		var w := 162
		draw_style_box(UI.box(Color(UI.INK,.93),UI.LINE,7),Rect2(0,0,w,34))
		_key("F",17,UI.GOLD)
		_text("Улучшение",Rect2(43,0,w-49,34),16,UI.TEXT)
		return
	var catalog: Dictionary = game.battle_forge.combat.rules.catalog
	var top := UPGRADE_TOP if _source else GROUND_TOP
	var boosts: Dictionary = game.build.records.get(target_id,{}).get("boosts",{})
	draw_style_box(UI.box(Color(UI.INK,.97),UI.GOLD.darkened(.4),9),Rect2(0,0,WIDTH,_height()))
	_text("Улучшение" if _source else "Строительство",Rect2(14,0,174,35),18,UI.GOLD)
	_text("F   Закрыть",Rect2(WIDTH-100,0,96,35),14,UI.MUTED,true)
	if _source: _totals(catalog[_source].name,boosts)
	else: _barriers(top+_rows()*ROW)
	if _source and _rows() == 0:
		_text("Нет карт для улучшения",Rect2(0,top,WIDTH,ROW),16,UI.TEXT,true)
	for slot in _rows():
		var index := page*PAGE_SIZE+slot
		var y := top + slot*ROW
		draw_style_box(UI.box(UI.PANEL,UI.LINE,6),Rect2(5,y,WIDTH-10,ROW-3))
		if index < keys.size():
			_tower_row(slot,y,keys[index],catalog)
		else:
			_boost_row(slot,y,index-keys.size(),boosts)
	if page_count() > 1:
		var y := _height()-FOOTER
		_text("Колесо мыши   ·   Page Up / Down",Rect2(10,y,222,FOOTER-2),13,UI.MUTED)
		_text("%d / %d" % [page+1,page_count()],Rect2(WIDTH-62,y,56,FOOTER-2),15,UI.GOLD,true)
