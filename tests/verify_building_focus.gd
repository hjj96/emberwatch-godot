extends SceneTree
## --script res://tests/verify_building_focus.gd
## Set EMBERWATCH_CAPTURE_DIR to capture the wall, neighbor and mid-hold indicator.
const UI = preload("res://scenes/ember_ui.gd")
const LANG = preload("res://scenes/language.gd")
const STEP := .025
const WALL := Vector2(1,4)
const NEIGHBOR := Vector2(3,4)
const RIG := Vector2(-4,4)
var g: Node3D
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> bool:
	if not ok:
		errors += 1
		push_error("Building focus / " + what)
	return ok

func _button(code: Key, down: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	if down and code in [KEY_E,KEY_Q]:
		event.unicode = ("у" if code==KEY_E else "й").unicode_at(0)
	event.pressed = down
	event.echo = down and echo
	root.push_input(event,true)

func _key(code: Key, echo := false) -> void:
	_button(code,true,echo)
	_button(code,false)

func _hold_repair(echo := false) -> void:
	_button(KEY_E,true,echo)
	g.build.tick_repair(5.0)
	_button(KEY_E,false)

func _hold(seconds: float, echo := false) -> void:
	_button(KEY_Q,true,echo)
	g.build.tick_dismantle(seconds)
	_button(KEY_Q,false)

func _refund_text(row: Dictionary) -> String:
	return "Секция возвращена в запас" if row.get("spent_section",false) else "Разобрано · "+g.battle_forge._rig_name(row)

func _look(at: Vector2, id: String) -> void:
	g.position_xz = at
	g._update_view(STEP,true)
	g._update_hud()
	var center: Vector2 = root.get_visible_rect().get_center()
	_check(g.crosshair.is_visible_in_tree() and g.crosshair.get_global_rect().get_center().distance_to(center)<.6,
		"dot moved from screen center")
	_check(g.build.focused_id==id,"expected '%s', got '%s' at %s"%[id,g.build.focused_id,at])
	var hint: RichTextLabel = g.crosshair.hint
	_check(hint.is_visible_in_tree()==(id!=""),"hint visibility at "+str(at))
	if id=="": return
	var row: Dictionary = g.build.records[id]
	var title: String = g.battle_forge._rig_name(row)
	var expected := "%s\nПрочность   %d / %d\nУ (E)    Ремонт · держать\nЙ (Q)    Разобрать" % [title,row.hp,row.max_hp]
	_check(hint.get_parsed_text()==expected, "unexpected focus text for "+title)
	if row.hp==row.max_hp:
		_check(hint.text.contains("[color=#%s]У (E)"%UI.MUTED.to_html(false)),"repair key active at full HP")
	var box := hint.get_global_rect()
	var hud: Rect2 = g.field_hud.get_global_rect()
	var shortcuts := hud.end - Vector2(UI.EDGE, UI.GAUGE_BOTTOM + UI.GAUGE_SIZE.y)
	_check(hud.encloses(box) and box.size.x == UI.SHORTCUT_WIDTH and box.end.distance_to(shortcuts-Vector2(0,6)) < 1,
		"hint not above F1/Esc for %s (%s)"%[title,box])
	_check(box.size.y >= 70 and box.size.y <= 135 and hint.get_content_height() <= box.size.y,
		"hint height for %s (%s)"%[title,box])

func _remove(row: Dictionary, neighbor := {}) -> void:
	var amount := int(row.get("spent_section",false))
	var balance: float = g.arcade_horde.sections
	var cards: Dictionary = g.battle_forge.hand.duplicate()
	var start: int = g.events.size()
	_button(KEY_Q,true)
	g.build.tick_dismantle(.49)
	_check(row.hp>0 and g.arcade_horde.sections==balance,"early removal at 0.49 s for "+row.id)
	g.build.tick_dismantle(.01)
	_check(row.hp==0 and g.arcade_horde.sections==balance+amount,"missing removal at 0.5 s for "+row.id)
	_check(g.message==_refund_text(row),"refund notification for "+row.id)
	if not neighbor.is_empty():
		_look(Vector2(neighbor.x,neighbor.z+2),neighbor.id)
		_button(KEY_Q,true,true)
	g.build.tick_dismantle(.6)
	_button(KEY_Q,false)
	_check(neighbor.is_empty() or neighbor.hp>0,"held Q removed a second target")
	_check(row.hp==0 and g.arcade_horde.sections==balance+amount and g.battle_forge.hand==cards,
		"expected one refund of %s and no cards for %s"%[amount,row.id])
	var changes: Array = g.events.slice(start)
	var removed := changes.filter(func(e): return e.kind=="dismantled")
	_check(removed.size()==1 and removed[0].target==row.id and removed[0].get("sections")==amount and
		not changes.any(func(e): return e.kind in ["raidHit","breach"]),"invalid removal event for "+row.id)

func _capture(view: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	# Mouse recapture on the first rendered frame must not turn the scripted camera.
	g.set_process_unhandled_input(false)
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(dir.path_join("focus-"+view+".png"))==OK,"save "+view)
	g.set_process_unhandled_input(true)

func _sections() -> void:
	g.position_xz = Vector2(2,6)
	var a: String = g.arcade_horde.place("wall",WALL)
	var b: String = g.arcade_horde.place("wall",NEIGHBOR)
	if not _check(a!="" and b!="","adjacent sections"): return
	var wall: Dictionary = g.build.records[a]
	var neighbor: Dictionary = g.build.records[b]
	wall.hp -= 10
	neighbor.hp -= 10
	var balance: float = g.arcade_horde.sections
	_look(WALL+Vector2.DOWN*2,a)
	await _capture("wall")
	_check(g.preview.text.contains("У (E)") and g.preview.text.contains("Й (Q)"),"F1 building controls")
	_key(KEY_J)
	_key(KEY_DELETE)
	_check(wall.hp==wall.max_hp-10 and g.arcade_horde.sections==balance,"retired building keys still active")
	_hold(.5,true)
	_hold_repair(true)
	_check(wall.hp==wall.max_hp-10 and g.arcade_horde.sections==balance,"key echo changed a section")
	_key(KEY_Q)
	g.build.tick_dismantle(.6)
	_hold(.49)
	g.build.tick_dismantle(.6)
	_check(wall.hp==wall.max_hp-10 and g.arcade_horde.sections==balance,"short or interrupted hold removed a section")
	_hold_repair()
	_hold_repair()
	_look(WALL+Vector2.DOWN*2,a)
	await _capture("repaired")
	_check(wall.hp==wall.max_hp and neighbor.hp==neighbor.max_hp-10 and g.arcade_horde.sections==balance,
		"second repair targeted damaged neighbor or spent sections")
	# Between an input event and the next HUD update, never redirect Q.
	g.position_xz = NEIGHBOR+Vector2.DOWN*2
	g._update_view(STEP,true)
	_hold(.5)
	_check(wall.hp==wall.max_hp and neighbor.hp==neighbor.max_hp-10,"stale selection")
	_look(NEIGHBOR+Vector2.DOWN*2,b)
	_check(g.readout.text.contains(g.arcade_horde.section_label()),"stock after repair")
	# Moving the center ray off the neighbor for one frame must cancel the hold,
	# even if the hero faces the original target again before the deadline.
	_button(KEY_Q,true)
	g.build.tick_dismantle(.3)
	g.position_xz = WALL+Vector2.DOWN*2
	g._update_view(STEP,true)
	g.build.tick_dismantle(STEP)
	g._update_hud()
	_check(g.build.focused_id==a,"adjacent section not selected")
	_look(NEIGHBOR+Vector2.DOWN*2,b)
	g.build.tick_dismantle(.6)
	_button(KEY_Q,false)
	_check(wall.hp==wall.max_hp and neighbor.hp==neighbor.max_hp-10 and g.arcade_horde.sections==balance,
		"hold resumed after changing targets")
	_button(KEY_Q,true)
	g.build.tick_dismantle(.3)
	_key(KEY_F3)
	_key(KEY_F3)
	_look(NEIGHBOR+Vector2.DOWN*2,b)
	g.build.tick_dismantle(.6)
	_button(KEY_Q,false)
	_check(neighbor.hp==neighbor.max_hp-10 and g.arcade_horde.sections==balance,"hold resumed after F3")
	_key(KEY_F3)
	_check(paused and g.engineering.opened,"engineering panel")
	_hold_repair()
	_key(KEY_Q)
	_key(KEY_F3)
	g.build.tick_dismantle(.6)
	_check(neighbor.hp==neighbor.max_hp-10 and g.arcade_horde.sections==balance,"E or Q passed through F3")
	_look(NEIGHBOR+Vector2.DOWN*2,b)
	_button(KEY_Q,true)
	g.build.tick_dismantle(.3)
	g.yaw = PI
	g._update_view(STEP,true)
	g.build.tick_dismantle(STEP)
	_look(NEIGHBOR+Vector2.DOWN*2,"")
	g.yaw = 0.0
	_look(NEIGHBOR+Vector2.DOWN*2,b)
	g.build.tick_dismantle(.6)
	_button(KEY_Q,false)
	_check(neighbor.hp==neighbor.max_hp-10 and g.arcade_horde.sections==balance,"hold resumed after looking away")
	g.yaw = PI
	_look(NEIGHBOR+Vector2.DOWN*2,"")
	_hold_repair()
	_hold(.5)
	_check(neighbor.hp==neighbor.max_hp-10,"interacted behind player")
	g.yaw = 0.0
	g.pitch = .34 # Center ray passes through the neighbor, but the hero is too far.
	_look(NEIGHBOR+Vector2.DOWN*5,"")
	_hold_repair()
	_hold(.5)
	_check(neighbor.hp==neighbor.max_hp-10 and g.arcade_horde.sections==balance,"interacted out of reach")
	g.pitch = .68
	_look(NEIGHBOR+Vector2.DOWN*2,b)
	await _capture("neighbor")
	_button(KEY_Q,true)
	# Check the actual live input → camera → hold → HUD loop at 60 Hz.
	for i in 15: g._physics_process(1.0/60.0)
	_check(is_equal_approx(g.crosshair.hold,.5),"halfway ring after 15 physics frames")
	await _capture("hold")
	_button(KEY_Q,false)
	_check(is_zero_approx(g.crosshair.hold),"ring stayed on screen after release")
	_remove(neighbor,wall)
	_check(wall.hp==wall.max_hp,"Q affected another section")
	_look(NEIGHBOR+Vector2.DOWN*2,"")
	_check(g.prompt.text.contains(_refund_text(neighbor)),"missing visible refund on the HUD")
	_hold(.5)
	_check(g.arcade_horde.sections==balance+1,"repeated hold refunded the rubble")
	_check(g.readout.text.contains(g.arcade_horde.section_label()),"returned section missing from HUD")
	var replacement: String = g.arcade_horde.place("wall",NEIGHBOR)
	if not _check(replacement!="" and replacement!=b,"rebuild before rubble cleanup"): return
	g.now += .7
	g.arcade_horde.tick()
	await process_frame
	_check(not g.build.records.has(b) and not is_instance_valid(neighbor.node) and g.build.records.has(replacement),
		"cleanup left old model or erased replacement")
	_look(NEIGHBOR+Vector2.DOWN*2,replacement)
	_remove(g.build.records[replacement])
	_check(g.arcade_horde.sections==balance+1,"replacing and dismantling must preserve stock")
	_look(WALL+Vector2.DOWN*2,a)
	_remove(wall)
	_key(KEY_F3)
	g.engineering.sections_switch.button_pressed = true
	_check(g.engineering.lab.grant("sections",2)==2 and g.arcade_horde.sections==balance+4,
		"F3 grant lost sections")
	g.engineering.sections_switch.button_pressed = false
	_key(KEY_F3)

func _breach() -> void:
	var id: String = g.arcade_horde.place("wall",WALL)
	if not _check(id!="","wall before breach"): return
	_look(WALL+Vector2.DOWN*2,id)
	var balance: float = g.arcade_horde.sections
	var start: int = g.events.size()
	var wall: Dictionary = g.build.records[id]
	_button(KEY_Q,true)
	g.build.tick_dismantle(.49)
	g.siege._structure_hit(wall,{"id":"test-attacker"},wall.max_hp)
	# Destroyed by an enemy just before the hold would have completed.
	g.build.tick_dismantle(.01)
	_button(KEY_Q,false)
	_hold(.5)
	var changes: Array = g.events.slice(start)
	_check(wall.hp==0 and g.arcade_horde.sections==balance and changes.any(func(e): return e.kind=="breach") and
		not changes.any(func(e): return e.kind=="dismantled"),"refund for an enemy breach")

func _rigs() -> void:
	var forge: Node = g.battle_forge
	var hero := RIG+Vector2.DOWN*2
	g.position_xz = hero
	for kind in ["turret","catapult","cannon","forge"]:
		var id: String
		if kind=="forge":
			_key(KEY_TAB)
			if not _check(paused and is_instance_valid(forge.workbench),"Tab opens tower gallery"): return
			_key(KEY_TAB)
			id = preload("res://tests/tower_fixture.gd").deploy(forge,7,RIG)
			if not _check(not paused and id!="" and forge.pending.is_empty(),"levelled tower placement"): return
			_check(g.build.records[id].forge_id==7,"wrong recipe")
		else:
			forge.grant_base(kind)
			id = forge.place_base(kind,RIG)
			if not _check(id!="","place "+kind): return
		var row: Dictionary = g.build.records[id]
		var balance: float = g.arcade_horde.sections
		row.hp -= 1
		_look(hero,id)
		_hold_repair()
		_check(row.hp==row.max_hp and g.arcade_horde.sections==balance,"repair "+kind)
		if kind=="turret":
			for stat in ["damage","rate","range","size","size","size","size"]:
				var card := {"stat":stat,"percent":30 if stat=="size" else 20}
				forge.grant_boost(card)
				_check(forge.apply_boost(id,card),"apply bonus "+stat)
				_look(hero,id)
				_check(g.crosshair.bonuses==row.boosts and not is_same(g.crosshair.bonuses,row.boosts),"refresh bonus "+stat)
			_check(g.crosshair.bonuses["size"]==100,"display capped size rather than sum of cards")
			for title in g.crosshair.STATS.values():
				for caption in [title,LANG.ENGLISH.get_message(title)]:
					_check(caption!="" and UI.body().get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x<=105,"bonus label width "+str(caption))
			_check(UI.body().get_string_size("+500%",HORIZONTAL_ALIGNMENT_RIGHT,-1,14).x<=50,"bonus percentage width")
			await _capture("bonuses")
			LANG.select("en")
			g.refresh_language()
			_check(g.crosshair.bonuses==row.boosts and g.crosshair.hint.text.contains("Ballista"),"translated bonuses")
			await _capture("bonuses-en")
			LANG.select("ru")
			g.refresh_language()
		if kind=="forge":
			_key(KEY_Z)
			_check(row.get("branch","")=="power","upgrade forged rig")
			row.hp = 1
		_look(hero,id)
		_remove(row)
		_look(hero,"")
		_check(g.crosshair.bonuses.is_empty(),"stale bonuses after removing "+kind)

func _catalog() -> void:
	var forge: Node = g.battle_forge
	_key(KEY_F3)
	g.engineering.sections_switch.button_pressed = true
	_key(KEY_F3)
	var expected: float = g.arcade_horde.sections
	var seen := {}
	for recipe in forge.combat.rules.patterns:
		var id := preload("res://tests/tower_fixture.gd").deploy(forge,recipe.row.id,RIG,recipe.alternate)
		if not _check(id!="" and forge.pending.is_empty(), "place catalog rig "+str(recipe.row.id)): return
		var rig: Dictionary = g.build.records[id]
		var layout: String = recipe.row.grid.replace("*",str(forge.BASES.find_key(rig.type)))
		_check(rig.forge_id==recipe.row.id and rig.forge_board==layout, "wrong catalog loadout")
		seen[rig.forge_id] = true
		rig.hp -= 1
		_look(RIG+Vector2.DOWN*2,id)
		if rig.forge_id==52 and not recipe.alternate: await _capture("long-name")
		_hold_repair()
		_check(rig.hp==rig.max_hp and g.arcade_horde.sections==expected,"catalog repair "+str(rig.forge_id))
		_remove(rig)
		if seen.size()%10==0:
			g.now += .7
			g.arcade_horde.tick()
			await process_frame
	_check(seen.size()==forge.combat.rules.catalog.size(),"missing forge models")
	_key(KEY_F3)
	g.engineering.sections_switch.button_pressed = false
	_key(KEY_F3)
	_check(g.arcade_horde.sections==expected,"refunds lost after switching off infinite sections")
	print("Building focus / unique forge models ",seen.size())

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	LANG.select("ru")
	await process_frame
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.arcade_horde.sections = 200.0
	g.yaw = 0.0
	g.pitch = .68
	_check(g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"must start in orthographic view")
	await _sections()
	_check(g.siege.begin(),"start wave")
	_breach()
	await _rigs()
	await _catalog()
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("BUILDING FOCUS Frontier, orthographic view, adjacent sections, rigs, tower gallery and refunds, errors=",errors)
	quit(1 if errors else 0)
