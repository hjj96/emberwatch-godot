extends Node
## The hand belongs to this run. Base cards place towers. Level and stat cards improve one existing tower.
const ADVICE = preload("res://scenes/reward_advice.gd")
const LANG = preload("res://scenes/language.gd")
const BOOK = preload("res://scenes/tower_gallery.gd")
const LEVELS = preload("res://scenes/tower_levels.gd")
const BEVELS = preload("res://scenes/structure_bevels.gd")
const COMBAT = preload("res://scenes/forge_combat.gd")
const BASES := {"B":"turret", "K":"catapult", "P":"cannon", "D":"turret", "C":"cannon"}
const UPGRADES = preload("res://scenes/rig_upgrades.gd")
var NO_CARD: String:
	get: return LANG.t("Нет карты · Выбери это орудие при повышении уровня")
var NO_ROOM: String:
	get: return LANG.t("Для поворота этого орудия не хватает места рядом с другой башней.")

# Placement clearance in centimetres. Keep the original building density
# and upgrade clearance independent of the presentation scale.
# Only used between rotating machines. Character and wall colliders stay small.
const SWEEP_CM := [
	0, 146,123,130,129,129,129,129,108,116,108,
	108,115,115,115,115,131,111,114,107,137,
	129,108,143,110,108,128,136,115,115,115,
	136,119,115,104,108,141,110,108,128,135,
	121,128,107,104,151,167,141,121,118,159,
	147,110,119,157,139,133,108,118,141,115,
	119,163,168,108,114,
	104,104,108,104,104,104,104,104,104,104,
	104,104,104,104,104,104,104,104,104,104,
	109,107,129,127,113,130,108,136,162,190
]
# Reserve the largest model on each path when placing a base, so building
# a neighbour cannot lock either tower out of its later levels.
static var _sweep_by_id := _line_clearances()

static func _line_clearances() -> Array:
	var result:=SWEEP_CM.duplicate()
	for path: Array in LEVELS.LINES:
		var radius:=0
		for id in path: radius=maxi(radius,SWEEP_CM[id])
		for id in path: result[id]=radius
	return result

const CHASSIS := {"turret":1,"catapult":2,"cannon":3}
const HOTKEYS := [KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9,KEY_0]

var game: Node3D
var combat: Node3D
var upgrade_fx: Node3D
var hand := {}
# One entry per reward, in acquisition order. Tower IDs are integers, boosts
# are the actual dictionaries in experience.boosts (including equal copies).
var cards := []
var page := 0
var starter_id := 0
var pending := {}
var armed := {}
var workbench: Control
var old_mouse: Input.MouseMode

func refresh_language() -> void:
	# The catalogue entries have no run state. Recreate from the source
	# language so switching back to Russian also restores alternate attacks.
	combat.rules = COMBAT.RULES.new()

func setup(live: Node3D, ui: bool) -> void:
	game = live
	combat = COMBAT.new()
	game.siege.add_child(combat)
	combat.setup(game.siege, game)
	upgrade_fx = preload("res://scenes/forge_upgrade_fx.gd").new()
	game.siege.add_child(upgrade_fx)
	upgrade_fx.setup(game)
	# Separate draw from level rewards and the deterministic wave generator.
	var opening := RandomNumberGenerator.new()
	opening.randomize()
	starter_id = opening.randi_range(1,3)
	grant_card(starter_id)
	if DisplayServer.get_name()!="headless":
		var status := preload("res://scenes/forge_status.gd").new()
		game.siege.add_child(status)
		status.setup(game.siege)
	if not ui:
		return
	# Tab also navigates GUI focus. Consume it before the UI in both states.
	process_mode = Node.PROCESS_MODE_ALWAYS

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.alt_pressed: return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key != KEY_TAB: return
	if not game.play_focused or not game.updating: return
	if get_tree().paused and not is_instance_valid(workbench): return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo: return
	if is_instance_valid(workbench):
		close()
	else:
		open()

func open() -> void:
	if is_instance_valid(workbench) or get_tree().paused or game.hp <= 0 or game.siege.phase not in ["prep","wave"]:
		return
	var rig: Dictionary = game.build._selected_target()
	var book := BOOK.new()
	book.name = "TowerBook"
	_begin_menu(book)
	if rig.has("forge_id"): book.select_tower(rig.forge_id)

func _begin_menu(panel: Control) -> void:
	game.build.hide_selection()
	game.build.cancel_repair()
	game.build.crew_repair.stop(game)
	game.build.cancel_dismantle()
	game.jump_buffer = 0.0
	game.cancel_melee_input()
	old_mouse = Input.mouse_mode
	if game.engineering and game.engineering.alt_cursor:
		old_mouse = Input.MOUSE_MODE_CAPTURED
		game.engineering.alt_cursor = false
	get_viewport().gui_release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	workbench = panel
	workbench.process_mode = Node.PROCESS_MODE_ALWAYS
	workbench.game = game
	workbench.closed.connect(close)
	game.canvas.add_child(workbench)

func card_key(id: int) -> String:
	return "BKP"[id-1] if id in [1,2,3] else str(id)

func card_count(id: int) -> int:
	return int(hand.get(card_key(id), 0))

func grant_card(id: int, count := 1) -> void:
	if count <= 0 or id not in LEVELS.BASES: return
	hand[card_key(id)] = card_count(id) + count
	for _copy in count: cards.append(id)
	game.arcade_horde.updated = -10.0

func grant_boost(card: Dictionary) -> void:
	game.experience.boosts.append(card)
	cards.append(card)
	game.arcade_horde.updated = -10.0

func clear_hand() -> void:
	game.build.hide_selection()
	hand.clear()
	game.experience.boosts.clear()
	cards.clear()
	page = 0
	game.arcade_horde.updated = -10.0

func page_count() -> int:
	return maxi(1,ceili(float(cards.size())/HOTKEYS.size()))

func turn_page(step: int) -> void:
	armed.clear()
	page = posmod(page+step,page_count())
	game.field_hud.refresh()

func _remove_card(index: int) -> void:
	armed.clear()
	if index < 0: return
	cards.remove_at(index)
	page = mini(page,page_count()-1)
	game.arcade_horde.updated = -10.0

func _spend_tower(id: int, index: int) -> void:
	hand[card_key(id)] -= 1
	_remove_card(index if index >= 0 else cards.find(id))

func use_slot(slot: int) -> void:
	if slot < 0 or slot >= HOTKEYS.size() or game.hp <= 0 or get_tree().paused: return
	if game.siege.phase not in ["prep","wave"] or not game.play_focused: return
	var index := page*HOTKEYS.size()+slot
	if index >= cards.size(): return
	# Don't let a late key event upgrade the neighbour after aim changed.
	var rig: Dictionary = game.build._center_target()
	if rig.get("id","") != game.build.focused_id:
		game._update_hud()
		return
	if not armed.is_empty() and armed.slot==index:
		commit_armed()
		return
	game.build.hide_selection()
	var card = cards[index]
	game.build.cancel_dismantle()
	game.build.cancel_repair()
	if card is int:
		if CHASSIS.has(rig.get("type","")):
			game._say(LANG.t("Карта башни нужна для постройки · Для повышения нужна карта уровня"))
		else:
			select_card(card,index)
			game.build.preview()
	elif not CHASSIS.has(rig.get("type","")):
		game._say(LANG.t("Наведи прицел на башню"))
	else:
		var info:=ADVICE.describe(self,card,rig)
		if info.is_empty(): return
		if info.blocked:
			game._say(info.effect)
		else:
			game.cancel_melee_input()
			armed={"slot":index,"target":rig.id,"card":card,"info":info}
	game._update_hud()
	game.field_hud.refresh()

# Keep the exact tower, level and inventory occurrence from the preview.
# A disappearing target or a stale click must not redirect the card.
func commit_armed() -> bool:
	if armed.is_empty(): return false
	var intent:=armed
	armed={}
	var index: int=intent.slot
	var rig: Dictionary=game.build._center_target()
	var same_card:=index>=0 and index<cards.size() and is_same(cards[index],intent.card)
	var same_site:bool=rig.get("id","")==intent.target and game.build.focused_id==intent.target
	var installed:int=rig.get("forge_id",CHASSIS.get(rig.get("type",""),0))
	if not same_card or not same_site or installed!=intent.info.installed:
		game._say(LANG.t("Цель изменилась · Карта сохранена"))
	else:
		apply_boost(intent.target,intent.card)
	game._update_hud()
	game.field_hud.refresh()
	return true

func action_hint() -> String:
	if armed.is_empty(): return ""
	if armed.target!=game.build.focused_id: return LANG.t("Верни прицел на башню · ПКМ отмена")
	var action:=LANG.t("Уровень башни")
	var detail: String=armed.info.effect
	if armed.info.has("stats"): detail+=" · "+armed.info.stats
	if armed.card.stat!="level":
		action=LANG.t(preload("res://scenes/building_focus.gd").STATS[armed.card.stat])
		var ring: Node3D=game.build.tower_range
		if armed.card.stat=="range" and ring.visible and ring.previous_reach>0:
			detail+=" · "+LANG.decimal(LANG.t("%.1f → %.1f м")%[ring.previous_reach,ring.reach])
		if armed.card.stat=="size" and ring.visible and ring.footprints.y>0:
			var scale:=2.0 if ring.sample_shape==ring.Sample.STRIP else 1.0
			var sample:=LANG.t("Ширина") if scale>1.0 else LANG.t("Радиус")
			detail+=" · "+sample+" "+LANG.decimal(LANG.t("%.1f → %.1f м")%[ring.footprints.x*scale,ring.footprints.y*scale])
		if armed.card.stat=="range" or (armed.card.stat=="size" and ring.footprints.y>0):
			detail+=" · "+LANG.t("Золото — сейчас, бирюза — после")
	return "%s · %s · %s"%[action,armed.info.usage,detail]

func compatible(rig: Dictionary, card: Variant) -> bool:
	if rig.is_empty() or rig.hp <= 0 or not CHASSIS.has(rig.type): return false
	if not card is Dictionary or not game.experience.valid_boost(card): return false
	if card.stat=="level":
		var id:=LEVELS.next(rig.get("forge_id",CHASSIS[rig.type]))
		return id!=0 and swing_clear(rig,id)
	return UPGRADES.boost_gain(rig.get("boosts",{}),card)>0

func base_count(kind: String) -> int:
	return card_count(CHASSIS.get(kind, 0))

func grant_base(kind: String, count := 1) -> void:
	grant_card(CHASSIS.get(kind, 0), count)

func select_arcade_rig(kind: String) -> void:
	select_card(CHASSIS.get(kind, 0))

func select_card(id: int, index := -1) -> void:
	game.build.last_hint = ""
	if id not in LEVELS.BASES or card_count(id) <= 0:
		game.build.hide_selection()
		game._say(NO_CARD)
		return
	# choose() clears the previous kit. Keep the exact tower card for
	# both the preview model and the eventual debit in _deploy().
	var kit := _kit(id)
	kit.slot = index if index >= 0 else cards.find(id)
	if kit.slot >= 0: page = floori(float(kit.slot)/HOTKEYS.size())
	game.build.choose(kit.type)
	pending = kit

func close() -> void:
	if not is_instance_valid(workbench):
		return
	workbench.hide()
	workbench.set_process_input(false)
	workbench.queue_free()
	workbench = null
	get_tree().paused = false
	Input.mouse_mode = old_mouse

func _exit_tree() -> void:
	if is_instance_valid(workbench):
		get_tree().paused = false
		Input.mouse_mode = old_mouse

func _rig_name(rig: Dictionary) -> String:
	if rig.is_empty():
		return ""
	if not rig.has("forge_id"): return LANG.t(game.build.NAMES[rig.type])
	return "%s · %s"%[combat.rules.catalog[rig.forge_id].name, LANG.t("УР. %d")%LEVELS.level(rig.forge_id)]

func _kit(id: int) -> Dictionary:
	# Keep the catalogue loadout metadata for existing models and combat FX.
	var kind := LEVELS.family(id)
	var layout: String = combat.rules.catalog[id].grid.replace("*", str(BASES.find_key(kind)))
	return {"id":id, "type":kind, "layout":layout, "alternate":false}

func _upgrade_target(target: String) -> Dictionary:
	var rig: Dictionary = game.build.records.get(target, {})
	if rig.is_empty() or rig.hp <= 0 or not CHASSIS.has(rig.type): return {}
	if get_tree().paused or game.hp <= 0 or game.siege.phase not in ["prep","wave"]: return {}
	if game.position_xz.distance_to(Vector2(rig.x,rig.z)) > game.build.SERVICE_RANGE: return {}
	return rig

func apply_boost(target: String, card: Dictionary) -> bool:
	var rig := _upgrade_target(target)
	if rig.is_empty() or not game.experience.valid_boost(card): return false
	var stock: Array = game.experience.boosts
	# Value equality would allow a stale selection to spend another copy.
	var slot := stock.find_custom(func(item): return is_same(item,card))
	var index:=cards.find_custom(func(item): return is_same(item,card))
	if slot < 0 or index < 0: return false
	if card.stat=="level":
		var next_id:=LEVELS.next(rig.get("forge_id",CHASSIS[rig.type]))
		if not next_id:
			game._say(LANG.t(ADVICE.MAX_HINT))
			return false
		if not swing_clear(rig,next_id):
			game._say(NO_ROOM)
			return false
		stock.remove_at(slot)
		_remove_card(index)
		# Change only this weapon. Keep its site, health, branch and bonuses.
		_install(rig,_kit(next_id))
		game.build.invalidate_index()
		upgrade_fx.play(rig,"level")
		return true
	var current := int(rig.get("boosts",{}).get(card.stat,0))
	var gained := UPGRADES.boost_gain(rig.get("boosts",{}),card)
	if gained == 0:
		game._say(LANG.t(UPGRADES.LIMIT_HINT))
		return false
	if not rig.has("boosts"): rig.boosts = {}
	var total := current + gained
	rig.boosts[card.stat] = total
	game.arcade_horde.record.changed(rig)
	stock.remove_at(slot)
	_remove_card(index)
	var label: String = LANG.t(preload("res://scenes/experience_card.gd").TRAIT[card.stat])
	if total==UPGRADES.boost_limit(rig.boosts,card.stat):
		game._say("%s +%d%%  ·  %s"%[label,gained,LANG.t(UPGRADES.LIMIT_HINT)])
	else:
		game._say(LANG.t("%s   ·   %s +%d%%   ·   Всего +%d%%") % [_rig_name(rig),label,gained,total])
	game.events.append({"kind":"towerBoost","source":target,"stat":card.stat,"percent":gained,"nominal":card.percent,"total":total})
	upgrade_fx.play(rig,card.stat)
	return true

func swing_clear(row: Dictionary, id: int) -> bool:
	var at := Vector2(row.x,row.z)
	var y: float = game.build.mounts.datum(row)
	for other in game.build.records.values()+game.build.blueprints.values():
		if other.get("hp",1)<=0 or other.id==row.get("id","") or not CHASSIS.has(other.type): continue
		if absf(y-game.build.mounts.datum(other))>3.0: continue
		var neighbor := int(other.get("forge_id", CHASSIS[other.type]))
		var clearance := (int(_sweep_by_id[id])+int(_sweep_by_id[neighbor])+3)*.01
		if at.distance_squared_to(Vector2(other.x,other.z)) < clearance*clearance: return false
	return true

func deployment_reason(row: Dictionary, kit: Dictionary = pending) -> String:
	if game.hp <= 0 or game.siege.phase not in ["prep","wave"]: return LANG.t("Забег окончен")
	if kit.is_empty() or kit.id not in LEVELS.BASES or card_count(kit.id) <= 0: return NO_CARD
	if kit.has("slot") and (kit.slot < 0 or kit.slot >= cards.size() or not is_same(cards[kit.slot],kit.id)): return NO_CARD
	row.planned_mount = game.build.mounts.enabled
	row.forge_id = kit.id
	return game.build._placement(row, "", false, false, false, "", true)

func placement_hint() -> String:
	var title: String = combat.rules.catalog[int(pending.id)].name
	var branch: String=pending.get("branch","")
	var choice:=LANG.t("Z Мощь · X Контроль")
	if branch!="":
		var info: Dictionary=game.build.upgrades.offer({"type":pending.type,"forge_id":pending.id},branch)
		choice="%s · %s"%[info.name,info.description]
	return game.build.placement_hint(title,choice)

func select_branch(path: String) -> bool:
	if pending.is_empty() or path not in ["power","control"]: return false
	if pending.get("branch","")==path: pending.erase("branch")
	else: pending.branch=path
	game.build.preview()
	game._update_hud()
	return true

func place_base(kind: String, at: Vector2, turns := 0.0) -> String:
	return place_card(CHASSIS.get(kind, 0), at, turns)

func place_card(id: int, at: Vector2, turns := 0.0) -> String:
	if id not in LEVELS.BASES or get_tree().paused: return ""
	return _deploy(_kit(id), at, turns)

func place(at: Vector2, turns: float) -> bool:
	if pending.is_empty():
		return false
	if not _deploy(pending, at, turns).is_empty():
		game.build.hide_selection()
	return true

func _deploy(kit: Dictionary, at: Vector2, turns: float) -> String:
	if not at.is_finite(): return ""
	var row: Dictionary = game.build.snap(kit.type, at, turns)
	var reason := deployment_reason(row, kit)
	if reason != "":
		game._say(reason)
		return ""
	var id: String = game.build._finish_ground(row, false)
	if id != "":
		_install(game.build.records[id], kit)
		_spend_tower(kit.id,kit.get("slot",-1))
		if kit.has("branch"): game.arcade_horde.apply_branch(game.build.records[id],kit.branch)
	return id

func _install(rig: Dictionary, kit: Dictionary) -> void:
	rig.forge_id = kit.id
	game.arcade_horde.record.changed(rig)
	rig.forge_board = kit.layout
	rig.forge_alternate = kit.alternate
	rig.erase("aim_head")
	rig.erase("head")
	rig.erase("aim_to")
	rig.erase("aim_again")
	rig.erase("heavy_tracking")
	rig.erase("idle_reason")
	rig.erase("bolt_tracking")
	rig.erase("forge_probe")
	combat.fit_model(rig)
	# ForgeParts must split the original vertex stream before changing the profile.
	BEVELS.apply(rig.node)
	game.build.upgrades.set_visual(rig)
	game.events.append({"kind":"forgeInstalled","source":rig.id,"tower":kit.id,"layout":kit.layout,"alternate":kit.alternate,"level":LEVELS.level(kit.id)})
	var tower: Dictionary = combat.rules.catalog[kit.id]
	if kit.id == starter_id and game.experience.level == 1:
		game._say("%s  ·  %s" % [tower.name,tower.detail],4.5)
	else:
		game._say(LANG.t("Готово · ") + _rig_name(rig))
