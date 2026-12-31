extends Node
## The hand belongs to this run. Both field actions use the same tower cards.
const ADVICE = preload("res://scenes/reward_advice.gd")
const LANG = preload("res://scenes/language.gd")
const BOOK = preload("res://scenes/recipe_book.gd")
const MENU = preload("res://scenes/fusion_menu.gd")
const FIELD = preload("res://scenes/field_fusion.gd")
const BURST = preload("res://scenes/fusion_burst.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const BEVELS = preload("res://scenes/structure_bevels.gd")
const COMBAT = preload("res://scenes/forge_combat.gd")
const BASES := {"B":"turret", "K":"catapult", "P":"cannon", "D":"turret", "C":"cannon"}
const UPGRADES = preload("res://scenes/rig_upgrades.gd")
var NO_CARD: String:
	get: return LANG.t("Нет карты · Выбери это орудие при повышении уровня")
var NO_FUSION: String:
	get: return LANG.t("Такого слияния не существует")
var NO_ROOM: String:
	get: return LANG.t("Для поворота этого орудия не хватает места рядом с другой башней.")

# Placement clearance in centimetres. Keep the original building density
# and fusion space independent of the presentation scale.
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
	# The recipe definitions have no run state. Recreate from the source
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
	book.name = "RecipeBook"
	_begin_menu(book)
	if rig.has("forge_id"): book.select_tower(rig.forge_id)

func fusion_open() -> bool:
	return workbench is MENU

func open_fusion() -> void:
	if get_tree().paused or is_instance_valid(workbench) or game.build.selected!="": return
	var rig: Dictionary = game.build._selected_target()
	if not FIELD.live_rig(self,rig) or not game.updating or game.experience.pending>0: return
	if rig.fusion_depth>=RECIPES.MAX_STEPS:
		game._say(LANG.t("Башня уже достигла IV уровня"))
		return
	var menu := MENU.new()
	menu.target = rig
	menu.submitted.connect(_confirm_fusion)
	_begin_menu(menu)

func _confirm_fusion(choice: Dictionary) -> void:
	close()
	# Reacquire after unpausing. Never redirect a click to a different
	# ingredient, another tower under the cursor or a replacement model.
	var rig: Dictionary = game.build._center_target()
	if not FIELD.live_rig(self,rig) or choice not in FIELD.options(self,rig):
		game._say(LANG.t("Состав изменился · выбери слияние заново"))
		return
	if choice.donor=="": fuse(rig.id,choice.component,choice.slot)
	else: fuse_rigs(rig.id,choice.donor)
	game._update_hud()
	game.field_hud.refresh()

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
	if count <= 0 or not RECIPES.is_tower(id): return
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
	# A wall under the cursor is a construction anchor, not a fusion target.
	if rig.is_empty() or (card is int and game.build.is_barrier(rig.type)):
		if card is int:
			select_card(card,index)
			game.build.preview()
		else:
			game._say(LANG.t("Наведи прицел на башню"))
	elif not CHASSIS.has(rig.type):
		game._say(LANG.t("Для улучшения нужна башня"))
	else:
		var item: Dictionary=preload("res://scenes/reward_path.gd").tower_card(card) if card is int else card
		var info:=ADVICE.describe(self,item,rig)
		if info.is_empty():
			game._say(NO_FUSION)
		elif info.blocked:
			game._say(NO_ROOM if card is int else LANG.t(UPGRADES.LIMIT_HINT))
		else:
			game.cancel_melee_input()
			armed={"slot":index,"target":rig.id,"card":card,"info":info}
	game._update_hud()
	game.field_hud.refresh()

# Keep the exact target, recipe and inventory occurrence from the preview.
# A disappearing target or a stale click must not redirect the card.
func commit_armed() -> bool:
	if armed.is_empty(): return false
	var intent:=armed
	armed={}
	var index: int=intent.slot
	var rig: Dictionary=game.build._center_target()
	if index<0 or index>=cards.size() or not is_same(cards[index],intent.card) or rig.get("id","")!=intent.target or game.build.focused_id!=intent.target or rig.get("forge_id",CHASSIS.get(rig.get("type",""),0))!=intent.info.installed:
		game._say(LANG.t("Цель изменилась · Карта сохранена"))
	elif intent.card is int:
		fuse(intent.target,intent.card,index)
	else:
		apply_boost(intent.target,intent.card)
	game._update_hud()
	game.field_hud.refresh()
	return true

func action_hint() -> String:
	if armed.is_empty(): return ""
	if armed.target!=game.build.focused_id: return LANG.t("Верни прицел на башню · ПКМ отмена")
	var action:=LANG.t("Слить")
	var detail: String=armed.info.effect
	if armed.info.has("stats"): detail+=" · "+armed.info.stats
	if armed.card is Dictionary:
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
	if card is Dictionary:
		return UPGRADES.boost_gain(rig.get("boosts",{}),card)>0
	var id := _fusion_result(rig,card)
	return id != 0 and swing_clear(rig,id)

func _fusion_result(rig: Dictionary, card: int) -> int:
	if int(rig.get("fusion_depth",0)) >= RECIPES.MAX_STEPS: return 0
	return RECIPES.result(rig.get("forge_id",CHASSIS[rig.type]),card)

func base_count(kind: String) -> int:
	return card_count(CHASSIS.get(kind, 0))

func grant_base(kind: String, count := 1) -> void:
	grant_card(CHASSIS.get(kind, 0), count)

func select_arcade_rig(kind: String) -> void:
	select_card(CHASSIS.get(kind, 0))

func select_card(id: int, index := -1) -> void:
	game.build.last_hint = ""
	if not RECIPES.is_tower(id) or card_count(id) <= 0:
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
	return combat.rules.catalog[int(rig.forge_id)].name if rig.has("forge_id") else LANG.t(game.build.NAMES[rig.type])

func _kit(id: int) -> Dictionary:
	# Keep the catalogue loadout metadata for existing models and combat FX.
	# It never determines a recipe, inventory price or refund.
	var kind := RECIPES.family(id)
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
	if slot < 0: return false
	var current := int(rig.get("boosts",{}).get(card.stat,0))
	var gained := UPGRADES.boost_gain(rig.get("boosts",{}),card)
	if gained == 0:
		game._say(LANG.t(UPGRADES.LIMIT_HINT))
		return false
	if not rig.has("boosts"): rig.boosts = {}
	var total := current + gained
	rig.boosts[card.stat] = total
	game.arcade_horde.record.changed(rig,card.stat)
	stock.remove_at(slot)
	_remove_card(cards.find_custom(func(item): return is_same(item,card)))
	var label: String = LANG.t(preload("res://scenes/experience_card.gd").TRAIT[card.stat])
	if total==UPGRADES.boost_limit(rig.boosts,card.stat):
		game._say("%s +%d%%  ·  %s"%[label,gained,LANG.t(UPGRADES.LIMIT_HINT)])
	else:
		game._say(LANG.t("%s   ·   %s +%d%%   ·   Всего +%d%%") % [_rig_name(rig),label,gained,total])
	game.events.append({"kind":"towerBoost","source":target,"stat":card.stat,"percent":gained,"nominal":card.percent,"total":total})
	upgrade_fx.play(rig,card.stat)
	return true

func fuse(target: String, card: int, index := -1) -> bool:
	var rig := _upgrade_target(target)
	if rig.is_empty(): return false
	if card_count(card) <= 0:
		game._say(NO_CARD)
		return false
	if index >= 0 and (index >= cards.size() or not is_same(cards[index],card)): return false
	var id := _fusion_result(rig, card)
	if not id:
		game._say(NO_FUSION)
		return false
	if not swing_clear(rig, id):
		game._say(NO_ROOM)
		return false
	_spend_tower(card,index)
	_finish_fusion(rig,id,rig.forge_id)
	return true

func can_merge_rigs(primary: Dictionary, donor: Dictionary) -> bool:
	var result := FIELD.pair(self,primary,donor)
	return result!=0 and swing_clear(primary,result,donor.id)

func fuse_rigs(target: String, donor_id: String) -> bool:
	var rig := _upgrade_target(target)
	var donor: Dictionary = game.build.records.get(donor_id,{})
	var result := FIELD.pair(self,rig,donor)
	if not result: return false
	var combined := FIELD.option(self,rig,result,donor.forge_id,donor)
	if combined.blocked:
		game._say(NO_ROOM)
		return false
	var source: int = rig.forge_id if RECIPES.ingredient(rig.forge_id,result) else donor.forge_id
	rig.type = RECIPES.family(result)
	rig.hp = combined.hp
	rig.max_hp = combined.max_hp
	rig.boosts = combined.boosts
	_finish_fusion(rig,result,source,donor)
	return true

func _finish_fusion(rig: Dictionary, result: int, source: int, donor := {}) -> void:
	_install(rig,_kit(result),true,source)
	upgrade_fx.play_fusion(rig,donor)
	if not donor.is_empty():
		# Release sockets and hostile reservations without a breach or refund.
		donor.hp = 0
		donor.node.hide()
		if donor.node.is_in_group(&"emberwatch_towers"):
			donor.node.remove_from_group(&"emberwatch_towers")
		game.arcade_horde.retire(donor.id)
		combat.fields.blades.erase(donor.id)
		game.build.last_grid = ""
		game.events.append({"kind":"towerAbsorbed","source":rig.id,"donor":donor.id,"tower":result})
		game.arcade_horde.updated = -10.0
	game.build.invalidate_index()
	game.experience.path.watch(rig)
	BURST.trigger(game,rig)

func swing_clear(row: Dictionary, id: int, consumed := "") -> bool:
	var at := Vector2(row.x,row.z)
	var y: float = game.build.mounts.datum(row)
	for other in game.build.records.values()+game.build.blueprints.values():
		if other.get("hp",1)<=0 or other.id==consumed or other.id==row.get("id","") or not CHASSIS.has(other.type): continue
		if absf(y-game.build.mounts.datum(other))>3.0: continue
		var neighbor := int(other.get("forge_id", CHASSIS[other.type]))
		var clearance := (int(SWEEP_CM[id])+int(SWEEP_CM[neighbor])+3)*.01
		if at.distance_squared_to(Vector2(other.x,other.z)) < clearance*clearance: return false
	return true

func bolt_contact(extra: String, victim: Dictionary, from: Vector2, damage: int) -> void:
	combat.spare_hit(extra,victim,from,damage)
	var cards := extra.count("K")
	if cards == 0: return
	var center: Vector2 = victim.at
	var radius := 1.15 + .32*(cards-1)
	combat.fx.burst(center,radius,Color("#ffc575"),false)
	var impact: Vector3 = game.siege.arcade_volley.aim_point(victim,.75)
	for other in game.siege.enemies:
		if other == victim or other.hp<=0: continue
		var gap := center.distance_to(other.at)
		if gap>radius: continue
		var body: Vector3 = game.siege.arcade_volley.aim_point(other,.75)
		if victim.family=="flyer" or other.family=="flyer": gap=impact.distance_to(body)
		if gap>radius or not game.siege.tower_clear(impact,body,""): continue
		game.siege.tower_hit(other,roundi(damage*(.65-.35*gap/radius)),center,false)

func deployment_reason(row: Dictionary, kit: Dictionary = pending) -> String:
	if game.hp <= 0 or game.siege.phase not in ["prep","wave"]: return LANG.t("Забег окончен")
	if kit.is_empty() or not RECIPES.is_tower(kit.id) or card_count(kit.id) <= 0: return NO_CARD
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
	if not RECIPES.is_tower(id) or get_tree().paused: return ""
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

func _install(rig: Dictionary, kit: Dictionary, fusion := false, previous_id := 0) -> void:
	rig.forge_id = kit.id
	game.arcade_horde.record.changed(rig,"fusion" if fusion else "install",previous_id)
	rig.fusion_depth = RECIPES.chain(kit.id).size() - 1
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
	game.events.append({"kind":"forgeInstalled","source":rig.id,"tower":kit.id,"layout":kit.layout,"alternate":kit.alternate,"fusion":fusion})
	var tower: Dictionary = combat.rules.catalog[kit.id]
	if kit.id == starter_id and game.experience.level == 1:
		game._say("%s  ·  %s" % [tower.name,tower.detail],4.5)
	else:
		game._say(LANG.t("Готово · ") + tower.name)
