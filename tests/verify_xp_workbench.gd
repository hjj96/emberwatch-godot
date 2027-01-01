extends SceneTree
## The gallery, field model and hand agree throughout each tower's five levels.
const LEVELS = preload("res://scenes/tower_levels.gd")
const SITE := Vector2(-4,4)
var errors := 0
var g: Node3D
var forge: Node

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	if not ok:
		errors += 1
		push_error(message)
	return ok

func _key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)

func _capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(dir.path_join("gallery-"+tag+".png"))==OK, "capture "+tag)

func _book() -> void:
	var opening: Dictionary = forge.hand.duplicate()
	_key(KEY_TAB)
	var book: Control = forge.workbench
	if not _check(paused and is_instance_valid(book),"open book"): return
	_check(book._visible_ids.size()==95 and book._tiles.size()==95,"all towers available in empty run")
	for id in range(1,96):
		book.select_tower(id)
		_check(book.active==id and book._icons[id] is Texture2D, "book illustration %d" % id)
		if id in [16,32,45,48,52,64,65,66,67,86,94,95]:
			await process_frame
			await _capture(str(id))
	book._preview.pressed.emit()
	_check(is_instance_valid(book._stage) and paused,"existing attack preview")
	for frame in 6: await process_frame
	await _capture("attack")
	_key(KEY_ESCAPE)
	_check(paused and book.visible and not is_instance_valid(book._stage),"return to book")
	for level in range(1,6):
		book._filters[level].pressed.emit()
		_check(book._visible_ids.size()==19 and book.active==LEVELS.line(95)[level-1], "level filter %d" % level)
		for id in book._visible_ids:
			_check(LEVELS.level(id)==level, "wrong level %d" % id)
	book._steps[0].pressed.emit()
	_check(book.active==LEVELS.line(95)[0] and book._visible_ids==LEVELS.BASES, "follow a link across filters")
	await process_frame
	await process_frame
	book._filters[0].pressed.emit()
	_check(book._visible_ids.size()==95,"all towers filter")
	await process_frame
	await process_frame
	var area: Rect2 = book._scroll.get_global_rect()
	_check(area.grow(1).encloses(book._tiles[book.active].get_global_rect()), "keep active tower visible after filtering")
	_key(KEY_ESCAPE)
	_check(not paused and not is_instance_valid(forge.workbench) and forge.hand==opening and not g.pause_menu.opened,"close book without spending")
	await process_frame

func _check_preview(rig: Dictionary, card: Dictionary, next: int) -> void:
	var info: Dictionary = forge.ADVICE.describe(forge, card, rig)
	if not _check(info.get("result", 0) == next and not info.blocked, "preview target %d" % next): return
	var preview: Control = g.field_hud.level_preview
	var catalog: Dictionary = forge.combat.rules.catalog
	preview.present(catalog, info)
	_check(preview.source == catalog[rig.forge_id].name and preview.title == catalog[next].name, "preview names %d" % next)
	_check(preview._effect.contains(catalog[next].role) and not preview._stats.is_empty(), "role and stats %d" % next)
	var counts := {16:3,23:3,26:5,33:3,35:3,39:5,40:3,50:5,62:3}
	if next in counts:
		_check(preview._stats.contains("%d × " % counts[next]), "salvo size %d" % next)
	var fire: Dictionary = forge.COMBAT.BALANCE.METEOR_FIRE
	if next in fire:
		var bonus := "+%d%%" % fire[next]
		_check(preview._effect.contains(bonus) and info.note.contains(bonus) and preview._stats.contains("Урон"),
			"meteor shows both damage and vulnerability %d" % next)
	if next in forge.COMBAT.BALANCE.MIXED_ICE:
		var chill := "%d%%" % forge.COMBAT.BALANCE.MIXED_ICE[next]
		_check(preview._effect.contains(chill) and info.note.contains(chill) and preview._stats.contains("Урон"),
			"ice upgrade shows both damage and slow %d" % next)
	preview.hide()

func _all_levels() -> void:
	var covered := {}
	var sections: float = g.arcade_horde.sections
	for line: Array in LEVELS.LINES:
		forge.clear_hand()
		forge.grant_card(line.front())
		var token: String = forge.place_card(line.front(), SITE)
		if not _check(token!="","deploy start %d" % line.front()): continue
		var rig: Dictionary = g.build.records[token]
		var branch := "power" if line.front()%2 else "control"
		_check(g.arcade_horde.apply_branch(rig,branch), "initial branch %d" % line.front())
		rig.hp -= 3
		var hp: int = rig.hp
		var position: Vector3 = rig.node.position
		var boost := {"stat":"damage","percent":10}
		forge.grant_boost(boost)
		_check(forge.apply_boost(token,boost),"initial boost %d" % line.front())
		var hand: Dictionary = forge.hand.duplicate()
		for index in line.size():
			var id: int = line[index]
			covered[id] = true
			_check(rig.forge_id==id and rig.type==LEVELS.family(id), "weapon %d" % id)
			_check(id<=3 or forge.combat.ATTACKS.has(id),"missing attack %d" % id)
			_check(rig.hp==hp and rig.node.position.is_equal_approx(position) and rig.boosts.damage==10, "preserve position, HP and upgrades %d" % id)
			var badge: Node3D = rig.node.find_child("Upgrade_"+branch+"*", true, false)
			_check(rig.branch==branch and is_instance_valid(badge) and badge.visible, "branch badge %d" % id)
			var card := {"stat":"level"}
			forge.grant_boost(card)
			var can_advance := index<4
			_check(forge.compatible(rig,card)==can_advance, "hotbar status %d" % id)
			if can_advance: _check_preview(rig, card, line[index+1])
			var model: Node3D = rig.node
			_check(not forge.apply_boost(token,card.duplicate()),"foreign card %d" % id)
			_check(forge.apply_boost(token,card)==can_advance, "apply level card %d" % id)
			_check(forge.hand==hand and g.arcade_horde.sections==sections, "unrelated resources spent %d" % id)
			if can_advance:
				_check(forge.cards.is_empty() and g.experience.boosts.is_empty() and rig.node!=model, "one card, one model %d" % id)
				_check(not forge.apply_boost(token,card),"spent card %d" % id)
			else:
				_check(forge.cards==[card] and g.experience.boosts==[card] and rig.node==model and rig.forge_id==id, "preserve card at cap %d" % id)
		g.build.records.erase(token)
		g.build.invalidate_index()
		rig.node.queue_free()
		await process_frame
	_check(covered.size()==95,"all 95 towers on the field")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	forge = g.battle_forge
	g.position_xz = SITE + Vector2.DOWN*2
	g.pitch = .68
	g.yaw = 0.0
	g.distance = 5.2
	g._update_view(.016,true)
	g._update_hud()
	await _book()
	await _all_levels()
	forge.clear_hand()
	for id in LEVELS.BASES: forge.grant_card(id,100)
	_check(g.build_slot_price(1)=="Карта ×99+" and forge.base_count("turret")==100,"large hand")
	var token: String = forge.place_card(1,SITE)
	g.message_until = g.now
	g._update_hud()
	var index: int = forge.cards.size()-1
	forge.turn_page(floori(float(index)/8))
	_check(g.field_hud.inventory[index%8]==LEVELS.BASES.back() and g.build.focused_id==token,"full field inventory")
	await _capture("inventory")
	var card := {"stat":"level"}
	forge.grant_boost(card)
	_key(KEY_TAB)
	_check(paused and forge.workbench.active==1 and not forge.apply_boost(token,card),"book isolates field actions")
	_key(KEY_TAB)
	_check(forge.apply_boost(token,card),"apply level card after book")
	g._update_hud()
	_key(KEY_TAB)
	_check(forge.workbench.active==LEVELS.next(1),"book opens to upgraded tower")
	_key(KEY_TAB)
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("XP TOWER GALLERY 19 bases, 76 upgrades, 19 caps errors=",errors)
	quit(1 if errors else 0)
