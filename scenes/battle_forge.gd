extends Node
## Cards and deployment belong to one run. The recipe book is shared.
const WORKBENCH = preload("res://scenes/tower_forge.gd")
const COMBAT = preload("res://scenes/forge_combat.gd")
const BASES := {"B":"turret", "K":"catapult", "P":"cannon"}
const START_HAND := {}
const RUNES := "FYMIL"
const NO_CARD := "Нет карты · Выбери это орудие при повышении уровня"
const DROP_TIMES := [2.0, 15.0, 30.0, 50.0, 75.0]
const DROP_KILLS := [1, 12, 28, 48, 75]
const RANGE := 8.0

# Circumscribed radius in centimetres, measured in the installed scale.
# Only used between rotating machines. Character and wall colliders stay small.
const SWEEP_CM := [
	0, 146,123,130,129,129,129,129,108,116,108,
	108,115,115,115,115,131,111,114,107,137,
	129,108,143,110,108,128,136,115,115,115,
	136,119,115,104,108,141,110,108,128,135,
	121,128,107,104,151,167,141,121,118,159,
	147,110,119,157,139,133,108,118,141,115,
	119,163,168,108,114
]
const CHASSIS := {"turret":1,"catapult":2,"cannon":3}

var game: Node3D
var combat: Node3D
var hand := START_HAND.duplicate()
var offers: Array[PackedStringArray] = []
var pending := {}
var workbench: Control
var current_wave := 0
var next_drop := 0
var deal_number := 0
var old_mouse: Input.MouseMode
var original_rig := ""

func setup(live: Node3D, ui: bool) -> void:
	game = live
	combat = COMBAT.new()
	game.siege.add_child(combat)
	combat.setup(game.siege, game)
	if DisplayServer.get_name()!="headless":
		var status := preload("res://scenes/forge_status.gd").new()
		game.siege.add_child(status)
		status.setup(game.siege)
	if not ui:
		return
	# Tab also navigates GUI focus. Consume it before the UI in both states.
	process_mode = Node.PROCESS_MODE_ALWAYS

func tick_wave() -> void:
	if game.siege.wave != current_wave:
		current_wave = game.siege.wave
		next_drop = 0
	if next_drop >= DROP_TIMES.size():
		return
	if game.siege.assault_time() - game.siege.opening.get("started_at", 0.0) < DROP_TIMES[next_drop] and game.siege.kills < DROP_KILLS[next_drop]:
		return
	# Do not issue new offers after the last enemy falls.
	if game.siege.enemies.is_empty() and game.siege.spawn_index >= game.siege.opening.queue.size():
		return
	next_drop += 1
	# All ten rune triplets rotate independently of XP and combat RNG.
	var stride := 1 + floori(deal_number / 5.0) % 2
	var draft := PackedStringArray()
	for i in 3:
		draft.append(RUNES[(deal_number + i * stride) % RUNES.length()])
	offers.append(draft)
	deal_number += 1
	game.events.append({"kind":"forgeOffer","wave":current_wave,"cards":Array(draft)})

func pick_card(index: int) -> void:
	if offers.is_empty() or index < 0 or index >= 3:
		return
	var key: String = offers[0][index]
	if key.length() != 1 or not RUNES.contains(key): return
	offers.pop_front()
	hand[key] = int(hand.get(key, 0)) + 1
	game.events.append({"kind":"forgeCard","card":key})
	if is_instance_valid(workbench):
		workbench.update_battle_hand(available(original_rig), offers)

func _aimed_rig() -> String:
	var aim: Vector2 = game.build.aim_point()
	var distance := 2.0
	var result := ""
	for row in game.build.records.values():
		var at := Vector2(row.x, row.z)
		var gap := aim.distance_to(at)
		if row.hp > 0 and BASES.values().has(row.type) and gap < distance and at.distance_to(game.position_xz) <= RANGE:
			result = row.id
			distance = gap
	return result

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.physical_keycode != KEY_TAB or event.alt_pressed: return
	if not game.play_focused or not game.updating: return
	if get_tree().paused and not is_instance_valid(workbench): return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo: return
	if is_instance_valid(workbench):
		close()
	else:
		open()

func open() -> void:
	if is_instance_valid(workbench) or get_tree().paused or game.hp <= 0 or game.siege.phase=="lose":
		return
	if is_instance_valid(game.build_wheel) and game.build_wheel.opened:
		game.build_wheel.close_wheel(false, false)
	original_rig = _aimed_rig()
	game.build.hide_selection()
	game.cancel_melee_input()
	old_mouse = Input.mouse_mode
	if game.engineering and game.engineering.alt_cursor:
		old_mouse = Input.MOUSE_MODE_CAPTURED
		game.engineering.alt_cursor = false
	get_viewport().gui_release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	workbench = WORKBENCH.new()
	workbench.name = "CombatWorkbench"
	workbench.process_mode = Node.PROCESS_MODE_ALWAYS
	workbench.battle_mode = true
	if game.experience:
		for key in BASES:
			workbench.battle_bonuses[key] = game.experience.bonuses.get(BASES[key], {})
	workbench.closed.connect(close)
	workbench.cards_chosen.connect(pick_card)
	workbench.new_tower.connect(_new_tower)
	workbench.deployed.connect(_submit)
	var rig: Dictionary = game.build.records.get(original_rig, {})
	var center := str(BASES.find_key(rig.type)) if not rig.is_empty() else "B"
	workbench.board = rig.get("forge_board", "...."+center+"....")
	workbench.active = int(rig.get("forge_id", 1))
	workbench.alternate = rig.get("forge_alternate", false)
	var bolt_profile: Dictionary = game.build.upgrades.profile("turret", rig.get("branch", "")) if center == "B" else {}
	workbench.configure_battle(available(original_rig), offers, _rig_name(rig), not rig.is_empty(), bolt_profile)
	game.canvas.add_child(workbench)

func _new_tower() -> void:
	original_rig = ""
	workbench.board = "....B...."
	workbench.configure_battle(available(""), offers, "", false)

func base_count(kind: String) -> int:
	return int(hand.get(BASES.find_key(kind), 0))

func grant_base(kind: String, count: int = 1) -> void:
	if count <= 0 or not BASES.values().has(kind): return
	var key: String = BASES.find_key(kind)
	hand[key] = int(hand.get(key, 0)) + count

func select_arcade_rig(kind: String) -> void:
	# Use the same hand, validation and deferred payment as a new workbench build.
	# Never refit a rig left selected by a previous visit to the bench.
	original_rig = ""
	game.build.last_hint = ""
	if base_count(kind) > 0:
		_submit("...."+str(BASES.find_key(kind))+"....", CHASSIS[kind], false)
	else:
		game.build.hide_selection()
		game._say(NO_CARD)

func close() -> void:
	if not is_instance_valid(workbench):
		return
	workbench.hide()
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
	return combat.rules.catalog[int(rig.forge_id)].name if rig.has("forge_id") else game.build.NAMES[rig.type]

func _count(layout: String) -> Dictionary:
	var counts := {}
	for card in layout:
		if card != ".":
			counts[card] = int(counts.get(card, 0)) + 1
	return counts

func available(id: String) -> Dictionary:
	var cards := hand.duplicate()
	var rig: Dictionary = game.build.records.get(id, {})
	if not rig.is_empty():
		var paid := _count(rig.get("forge_board", "...."+str(BASES.find_key(rig.type))+"...."))
		for card in paid:
			cards[card] = int(cards.get(card,0)) + int(paid[card])
	return cards

func _can_pay(layout: String, cards: Dictionary) -> bool:
	var counts := _count(layout)
	for card in counts:
		if int(cards.get(card, 0)) < int(counts[card]):
			return false
	return true

func _pay(layout: String, cards: Dictionary) -> void:
	var counts := _count(layout)
	hand = cards
	for card in counts:
		hand[card] -= counts[card]

func _submit(layout: String, id: int, alternate: bool) -> void:
	var cards := available(original_rig)
	if not _can_pay(layout, cards) or not combat.rules.resolve(layout).any(func(hit): return hit.row.id == id and hit.alternate == alternate):
		return
	var kit := {"layout":layout, "id":id, "alternate":alternate, "type":BASES[layout[4]]}
	if original_rig != "":
		var rig: Dictionary = game.build.records.get(original_rig, {})
		if rig.is_empty() or rig.hp <= 0 or rig.type != kit.type:
			return
		if not swing_clear(rig, id):
			var reason := "Для поворота этого орудия не хватает места рядом с другой башней."
			if is_instance_valid(workbench): workbench._guide.text = reason
			else: game._say(reason)
			return
		_pay(layout, cards)
		_install(rig, kit)
		close()
		return
	game.build.choose(kit.type)
	pending = kit
	close()
	game._say("%s   ·   Левая кнопка — поставить   ·   Правая — отменить" % combat.rules.catalog[id].name)

func swing_clear(row: Dictionary, id: int) -> bool:
	var at := Vector2(row.x,row.z)
	var y: float = game.build.mounts.datum(row)
	for other in game.build.records.values()+game.build.blueprints.values():
		if other.get("hp",1)<=0 or other.id==row.get("id","") or not CHASSIS.has(other.type): continue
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
	var impact: Vector3 = game.siege._world(center,.75)
	for other in game.siege.enemies:
		if other == victim or other.hp<=0 or other.family=="flyer": continue
		var gap := center.distance_to(other.at)
		if gap>radius or not game.siege.projectile_clear(impact,game.siege._world(other.at,.75),""): continue
		game.siege._damage(other,roundi(damage*(.65-.35*gap/radius)),center,false)

func deployment_reason(row: Dictionary, kit: Dictionary = pending) -> String:
	if game.hp <= 0 or game.siege.phase == "lose": return "Забег окончен"
	if kit.is_empty() or not _can_pay(kit.layout, hand): return NO_CARD
	row.planned_mount = game.build.mounts.enabled
	row.forge_id = kit.id
	return game.build._placement(row, "", false, false, false, "", true)

func placement_hint() -> String:
	var name: String = combat.rules.catalog[int(pending.id)].name
	return game.build.placement_hint(name, "По карте")

func place_base(kind: String, at: Vector2, turns := 0) -> String:
	if not CHASSIS.has(kind): return ""
	var layout := "...." + str(BASES.find_key(kind)) + "...."
	return _deploy({"type":kind,"id":CHASSIS[kind],"layout":layout,"alternate":false}, at, turns)

func place(at: Vector2, turns: int) -> bool:
	if pending.is_empty():
		return false
	if not _deploy(pending, at, turns).is_empty():
		game.build.hide_selection()
	return true

func _deploy(kit: Dictionary, at: Vector2, turns: int) -> String:
	if not at.is_finite(): return ""
	var row: Dictionary = game.build.snap(kit.type, at, turns)
	var reason := deployment_reason(row, kit)
	if reason != "":
		game._say(reason)
		return ""
	var id: String = game.build._finish_ground(row, false)
	if id != "":
		_pay(kit.layout, hand)
		_install(game.build.records[id], kit)
	return id

func _install(rig: Dictionary, kit: Dictionary) -> void:
	rig.forge_id = kit.id
	rig.forge_board = kit.layout
	rig.forge_alternate = kit.alternate
	rig.erase("aim_head")
	rig.erase("head")
	rig.erase("aim_to")
	rig.erase("aim_again")
	rig.erase("forge_probe")
	combat.fit_model(rig)
	game.build.upgrades.set_visual(rig)
	WORKBENCH.record_recipe(int(kit.id), bool(kit.alternate))
	game.events.append({"kind":"forgeInstalled","source":rig.id,"tower":kit.id,"layout":kit.layout,"alternate":kit.alternate})
	game._say("Готово · " + combat.rules.catalog[kit.id].name)
