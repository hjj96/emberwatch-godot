extends SceneTree
## Frontier input -> live simulation -> animation, audio, HUD and completion.
const FX = preload("res://scenes/repair_effects.gd")
const LANG = preload("res://scenes/language.gd")
const WALL := Vector2(1,4)
const STEP := .025
var errors := 0
var g: Node3D
var b: Node3D
var row: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> bool:
	if not ok:
		errors += 1
		push_error("Repair / "+what)
	return ok

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event,true)

func look(at: Vector2) -> void:
	g.position_xz = at
	g.yaw = 0.0
	g.pitch = .77
	g.distance = 4.65
	g._update_view(STEP,true)
	g._update_hud()

func steps(n: int) -> void:
	for i in n: g._physics_process(STEP)

func count(kind: String) -> int:
	return g.events.filter(func(ev): return ev.kind==kind).size()

func capture(label: String) -> void:
	if DisplayServer.get_name()=="headless": return
	g.set_process_unhandled_input(false)
	await process_frame
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not dir.is_empty():
		check(root.get_texture().get_image().save_png(dir.path_join("repair-"+label+".png"))==OK,label)
	g.set_process_unhandled_input(true)
	g._set_play_focus(true)

func run_repair() -> void:
	var tool = b.repair.hammer
	var start: int = row.hp
	var missing: int = row.max_hp-start
	key(KEY_E,true)
	steps(6)
	check(row.hp==start+floori(row.max_hp*.03) and count("repairHit")==0,"wind-up")
	check(tool.hammer.is_visible_in_tree() and not tool.palm.visible,"weapon replacement")
	var raised: Vector3 = tool.face_position()
	await capture("lift")
	steps(6)
	var impact: Vector3 = tool.face_position()
	check(raised.distance_to(impact)>.65,"stationary hammer")
	check(impact.distance_to(FX.contact(g,row))<.12,"hammer missed wall")
	check(count("repairHit")==1,"first strike")
	steps(4)
	await capture("strike")
	if DisplayServer.get_name()!="headless":
		check(g.find_child("RepairStrike",true,false)!=null,"missing strike particles")
		if not g.siege_audio.muted:
			check(g.siege_audio.last_at.has("repair"),"strike sound")
	steps(34) # 1.25 s of work, starting at half durability.
	check(row.hp==start+missing/2 and is_equal_approx(g.crosshair.durability[0],float(row.hp)/row.max_hp),"half bar")
	check(g.crosshair.hint.get_parsed_text().contains("%d / %d"%[row.hp,row.max_hp]),"durability numbers")
	key(KEY_E,false)
	check(not tool.hammer.visible and tool.palm.visible and g.crosshair.durability[0]<0,"release")
	steps(20)
	check(row.hp==start+missing/2 and count("repairHit")==2 and count("repaired")==0,"released at halfway")
	key(KEY_E,true)
	steps(49)
	check(row.hp<row.max_hp and count("repairHit")==5,"early finish")
	steps(1)
	check(row.hp==row.max_hp and b.repair_id=="" and not tool.hammer.visible and tool.palm.visible,"2.5 seconds at half durability")
	check(count("repaired")==1 and g.arcade_horde.sections==0,"free completion")
	check(g.crosshair.durability[0]==1.0,"bar never reached full")
	steps(6)
	await capture("complete")
	if DisplayServer.get_name()!="headless":
		var shine := false
		for child in g.get_children():
			if child is FX.Strike and child.sheen and not child.copies.is_empty(): shine = true
		check(shine,"missing finishing glow")
	key(KEY_E,false)
	key(KEY_E,true)
	steps(24)
	key(KEY_E,false)
	check(count("repairHit")==5 and count("repaired")==1,"repair at full HP")
	await capture("rest")
	check(g.find_child("RepairStrike",true,false)==null,"effect survived")

func durations() -> void:
	for sample in [[75,1.25],[50,2.50],[25,3.75]]:
		row.hp = row.max_hp*sample[0]/100
		key(KEY_E,true)
		var frames := roundi(sample[1]/STEP)
		steps(frames-1)
		check(b.repair_id==row.id and row.hp<row.max_hp,"early finish at %d%%"%sample[0])
		steps(1)
		check(row.hp==row.max_hp and b.repair_id=="","late finish at %d%%"%sample[0])
		key(KEY_E,false)
		print("REPAIR start=%d%% elapsed=%.2fs"%[sample[0],frames*STEP])
	# One missing HP must still produce a contact, without a minimum hold.
	row.hp -= 1
	var before := count("repairHit")
	key(KEY_E,true)
	b.tick_repair(5.0/row.max_hp)
	check(row.hp==row.max_hp and count("repairHit")==before+1,"single HP repair")
	key(KEY_E,false)

func interruptions() -> void:
	row.hp -= 100
	var origin: Vector2 = g.position_xz
	for why in ["pause","focus","aim","dismantle","build"]:
		look(origin)
		key(KEY_E,true)
		steps(4)
		check(b.repair_id==row.id,"repair before "+why)
		var hp: int = row.hp
		match why:
			"pause":
				g.pause_menu.open_menu()
				check(paused and b.repair_id=="","paused action")
				g.pause_menu.close_menu()
			"focus":
				g._set_play_focus(false)
				g._set_play_focus(true)
			"aim":
				look(origin+Vector2.RIGHT*4)
			"dismantle":
				key(KEY_Q,true)
				key(KEY_Q,false)
			"build":
				key(KEY_2,true)
				key(KEY_2,false)
				b.hide_selection()
		look(origin)
		steps(4)
		check(row.hp==hp and b.repair_id=="" and not b.repair.hammer.hammer.visible,"held through "+why)
		key(KEY_E,false)
	# Damage just before completion must not be erased by the last tick.
	row.hp = row.max_hp/2
	key(KEY_E,true)
	steps(96)
	g.siege._structure_hit(row,{"id":"orc"},15)
	var hit_hp: int = row.hp
	steps(4)
	check(row.hp==hit_hp+5 and row.hp<row.max_hp and b.repair_id==row.id,"incoming damage overwritten")
	key(KEY_E,false)
	LANG.select("en")
	g._update_hud()
	check(g.crosshair.hint.get_parsed_text().contains("Repair · hold"),"translated hint")
	LANG.select("ru")

func second_player() -> void:
	# A closer, healthy rig must not intercept / for a legacy ammo reload.
	g.battle_forge.grant_base("turret")
	var id: String = g.battle_forge.place_base("turret",WALL+Vector2.RIGHT*2)
	if not check(id!="","adjacent ballista"): return
	row.hp = row.max_hp/2
	g.crew.set_local(true)
	g.crew.at = WALL+Vector2(1.45,1.55)
	g.crew.set_local_focus(true)
	# The camera now frames both players. Stand on opposite sides of the
	# centre line so the reticle still points at the wall, beside the rig.
	look(WALL+Vector2(-1.34,1.48))
	steps(2)
	check(b._selected_target().get("id","")==row.id,"shared camera aimed at the wall")
	key(KEY_SLASH,true)
	steps(8)
	var tool = b.crew_repair.hammer
	if not check(b.crew_repair.id==row.id,"second player repair"): return
	check(tool.hammer.visible and not tool.palm.visible and g.crosshair.durability[1]>0,"second player equipment")
	check(b._selected_target().get("id","")==row.id and not b.repair_action(),"simultaneous work on one target")
	key(KEY_SLASH,false)
	steps(2)
	check(b.crew_repair.id=="" and not tool.hammer.visible and tool.palm.visible,"release /")
	g.crew.local_pad_id = 0
	for pressed in [false,true,false]:
		g.crew._sample_local_controls(Vector2.ZERO,false,Vector2.ZERO,false,pressed)
		b.tick_repair(.1)
		check((b.crew_repair.id==row.id)==pressed,"gamepad hold or release")
	g.crew.local_pad_id = -1
	key(KEY_SLASH,true)
	b.tick_repair(2.19) # 0.2 s on keyboard + 0.1 s on gamepad + 2.19 s.
	check(row.hp<row.max_hp and b.crew_repair.id==row.id,"second player finished early")
	b.tick_repair(.01)
	check(row.hp==row.max_hp and g.arcade_horde.sections==0,"second player completion")
	key(KEY_SLASH,false)
	row.hp -= 80
	var rig: Dictionary = b.records[id]
	rig.hp -= 100
	key(KEY_SLASH,true)
	key(KEY_E,true)
	b.tick_repair(.5)
	check(b.crew_repair.id==id and b.repair_id==row.id and rig.hp==rig.max_hp-100+floori(rig.max_hp*.1)
		and row.hp==row.max_hp-80+floori(row.max_hp*.1),
		"two independent targets")
	key(KEY_E,false)
	g.crew.set_local(false)
	check(b.crew_repair.id=="","disconnected during repair")

func loss() -> void:
	look(WALL+Vector2.DOWN*1.48)
	key(KEY_E,true)
	steps(12)
	check(b.repair_id==row.id,"repair before destruction")
	g.siege._structure_hit(row,{"id":"orc"},10000)
	steps(4)
	key(KEY_E,false)
	check(b.repair_id=="" and row.hp==0 and not b.repair.hammer.hammer.visible,"revived rubble")
	await capture("destruction")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	LANG.select("ru")
	await process_frame
	fort._open_live()
	g = fort.session
	b = g.build
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.arcade_horde.sections = 1
	look(WALL+Vector2.DOWN*1.48)
	var id: String = g.arcade_horde.place("wall",WALL)
	if check(id!="","place wall"):
		row = b.records[id]
		row.hp = row.max_hp/2
		g._update_hud()
		if check(b.focused_id==id,"aim at wall"):
			await run_repair()
			durations()
			interruptions()
			second_player()
			await loss()
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("REPAIR Frontier errors=",errors)
	quit(1 if errors else 0)
