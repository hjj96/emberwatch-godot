extends SceneTree
## Entry, economy, controls, live siege, defeat and re-entry into the main mode.
## Run: godot --headless --path . --script res://tests/verify_arcade_horde.gd

const STEP := 1.0 / 30.0
const MAIN := preload("res://scenes/main_mode.gd")
const MODE := MAIN.ID
const MAP_ID := MAIN.MAP_ID
var failures: PackedStringArray = []

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures.append(message)
		push_error(message)
	return condition

func _starter(forge: Node, label: String) -> bool:
	return _check(forge.starter_id in [1,2,3] and forge.hand.size()==1 and
		forge.card_count(forge.starter_id)==1, label+"expected exactly one starter card")

func _first_slot(g: Node3D, kind: String) -> Vector2:
	# Ask the production placement validator; do not bypass terrain or reach.
	for radius in [4, 6, 8, 10, 12]:
		for z in range(-radius, radius+1, 2):
			for x in range(-radius, radius+1, 2):
				if maxi(absi(x), absi(z)) != radius: continue
				var p := Vector2(x, z)
				g.position_xz = p + Vector2.DOWN*2.7
				if g.build._placement(g.build.snap(kind, p, 0), "", false) == "":
					return p
	return Vector2.INF

func _aim(g: Node3D, p: Vector2) -> void:
	# Move the test camera, not the build selection, and exercise the real LMB.
	var target := Vector3(p.x, g.ground(p), p.y)
	g.cam.global_position = target + Vector3(0, 7, 3.5)
	g.cam.look_at(target, Vector3.UP)
	var pixel: Vector2 = g.aim_pixel()
	var from: Vector3 = g.cam.project_ray_origin(pixel)
	var ray: Vector3 = g.cam.project_ray_normal(pixel)
	var hit := from + ray*((target.y-from.y)/ray.y)
	g.cam.global_position += target-hit

func _click(g: Node3D) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	g.updating = true
	mouse.pressed = true
	g._unhandled_input(mouse)
	mouse.pressed = false
	g._input(mouse)
	g.updating = false

func _tree_contact(g: Node3D, label: String) -> void:
	var start: Vector2 = g.position_xz
	for target: Dictionary in g.resources.values():
		if target.type != "tree" or int(target.hp) <= 0: continue
		var point := Vector2(target.x, target.z)
		for heading: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2.LEFT, Vector2.DOWN]:
			var pos := point + 1.65*heading
			if g._blocked(pos,pos,0.0): continue
			g.position_xz = pos
			if not g._line_clear(point, target.id): continue
			var hp := int(target.hp)
			var facing: float = g.yaw
			g.yaw = atan2(heading.x,heading.y)
			g.attack(target.id)
			for i in 12: g.tick(STEP, Vector2.ZERO)
			_check(int(target.hp)==hp-1 and g.target_id=="",label+"axe must hit one real tree once")
			g.yaw = facing
			g.position_xz = start
			return
	g.position_xz = start
	_check(false, label+"test could not reach a real tree")

func _early_speed(g: Node3D) -> float:
	var start: Vector2 = g.position_xz
	g.pace = Vector2.ZERO
	for i in 6: g.tick(STEP, Vector2.RIGHT)
	var value: float = g.pace.length()
	g.position_xz = start
	g.pace = Vector2.ZERO
	return value

func _kill_current(g: Node3D) -> void:
	# Settle genuine, normally dispatched foes through the existing damage path.
	# This accelerates playthrough only; no sections, resources or spawn indices injected.
	for foe: Dictionary in g.siege.enemies.duplicate():
		if foe.hp > 0:
			g.siege._damage(foe, int(foe.hp), g.position_xz, false)

func _check_map(fort: Node3D) -> void:
	var label := MAP_ID + ": "
	var before := failures.size()
	if not _check(fort.menu.mode_buttons.keys()==[MODE], label+"expected a single playable mode"):
		return
	var button: Button = fort.menu.mode_buttons[MODE]
	_check(button.text=="Начать оборону!", label+"unexpected main button label")
	if not _check(button.is_visible_in_tree() and not button.disabled, label+"unavailable menu choice"): return
	button.pressed.emit()
	var g: Node3D = fort.session
	if not _check(is_instance_valid(g) and is_instance_valid(g.get("arcade_horde")), label+"menu missed arcade session"): return
	g.updating = false
	g._set_play_focus(true)
	if not _check(is_instance_valid(g.get("siege")) and is_instance_valid(g.get("progress")), label+"session setup incomplete"): return
	_check(g.map_id == MAP_ID and g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL and g.arcade_horde.auto_spawn, label+"wrong map or starting camera")
	_check(g.arcade_horde.sections == 0, label+"initial wall stock")
	if not _starter(g.battle_forge,label): return
	g.battle_forge.clear_hand() # Exercise the no-card purchase rejection for every draw.
	var bag: Dictionary = g.bag.duplicate()
	var stock: Dictionary = g.stock.duplicate()
	var arcade_speed := _early_speed(g)
	_check(arcade_speed>0.0, label+"hero could not move on entry")
	_tree_contact(g, label)
	var late_plan: Dictionary = g.arcade_horde.plan(10)
	if not _check(late_plan.has("cap") and late_plan.has("queue"), label+"broken late assault plan"): return
	_check(late_plan.cap == 200 and late_plan.queue.size() == 207 and late_plan.routes.size() == 4, label+"no large four-front pressure")
	_check(int(late_plan.maxBurst) <= 6, label+"unbounded spawn burst")
	# Once enabled, the opening wave must launch without further input.
	for i in 900:
		g.tick(STEP, Vector2.ZERO)
		if g.siege.phase == "wave" and (g.siege.spawn_index > 0 or g.siege.opening.is_empty()): break
	if not _check(g.siege.phase == "wave" and g.siege.spawn_index > 0, label+"no automatic attack within 30 seconds"): return
	var first_wave: int = g.siege.wave
	var first_count: int = g.siege.opening.queue.size()
	var first_population: int=g.siege.opening.population
	_check(first_count==40 and first_population==200, label+"unexpected first wave size")
	var phase_count: int = g.build.records.size()
	var reserve: float = g.arcade_horde.sections
	var slot := _first_slot(g, "turret")
	if not _check(slot.is_finite(), label+"no valid opening ballista slot"): return
	# Money alone can never buy an unavailable base.
	g.select_build_slot(1)
	_check(g.build.selected=="" and g.battle_forge.pending.is_empty() and
		g.arcade_horde.place("turret",slot)=="" and g.arcade_horde.sections==reserve,label+"stock bypass without a card")
	g.battle_forge.grant_base("turret")
	_aim(g, slot)
	fort._live_key(g, KEY_3)
	if not _check(g.build.selected == "turret", label+"3 did not select a ballista"): return
	_click(g)
	if not _check(g.build.records.size() == phase_count+1 and g.build.blueprints.is_empty(), label+"LMB failed to finish a real ballista during attack"): return
	var rig: Dictionary = {}
	for row: Dictionary in g.build.records.values():
		if row.type == "turret" and Vector2(row.x, row.z).distance_to(slot) < .02: rig = row
	if not _check(not rig.is_empty() and is_instance_valid(rig.node), label+"ballista not present at selected slot"): return
	_check(g.arcade_horde.sections == reserve and g.battle_forge.base_count("turret")==0,label+"ballista must cost exactly one card")
	g.battle_forge.grant_base("turret")
	var repeat: String = g.battle_forge.place_base("turret",slot)
	_check(repeat.is_empty() and g.arcade_horde.sections==reserve and g.battle_forge.base_count("turret")==1,label+"occupied slot spent a card")
	_check(g.bag == bag and g.stock == stock, label+"building consumed or granted forest resources")
	# XP is independent of the wall supply.
	var earned_from: float = g.arcade_horde.sections
	var killed := 0
	var peak := 0

	for i in 5400:
		g.tick(STEP, Vector2.ZERO)
		var population:=0
		for foe: Dictionary in g.siege.enemies:
			population+=int(foe.get("units",1))
		peak = maxi(peak, population)
		if g.siege.phase != "wave" or g.siege.wave != first_wave: break
		if g.siege.enemies.size() >= 5 or g.siege.spawn_index == first_count:
			killed += g.siege.enemies.size()
			_kill_current(g)
		if killed >= 3: break
		if i%30 == 29: await process_frame
	_check(killed >= 3 and g.arcade_horde.sections == earned_from, label+"live kills affected wall stock")
	g.position_xz = Vector2(rig.x,rig.z) + Vector2.DOWN*2
	g.yaw = 0.0
	g.pitch = .68
	g._update_view(.025,true)
	g._update_hud()
	_check(g.build.focused_id==rig.id and g.crosshair.hint.visible and g.crosshair.hint.text.contains("Баллиста"),label+"ballista control upgrade target")
	var branch := "control"
	reserve = g.arcade_horde.sections
	fort._live_key(g, KEY_X)
	_check(rig.get("branch","") == branch and g.arcade_horde.sections == reserve, label+"targeted free "+branch+" upgrade failed")
	var part: Node3D = rig.node.find_child("Upgrade_"+branch+"*", true, false)
	_check(is_instance_valid(part) and part.visible, label+"bought branch is not visible on model")
	# The old recruit key at camp must not spend any sections or spawn allies.
	var camp: Dictionary = g.data.meta.camp
	g.position_xz = Vector2(camp.x, camp.z) + Vector2.RIGHT*1.4
	reserve = g.arcade_horde.sections
	fort._live_key(g, KEY_K)
	_check(g.arcade_horde.sections == reserve, label+"retired K command changed the stock")
	_check(not is_instance_valid(g.get("garrison")) and not is_instance_valid(g.get("companion")), label+"friendly actor in solo arcade")
	g.message_until = -1
	g.arcade_horde.hud()
	var hud: String = (g.prompt.text+" "+g.readout.text+" "+g.preview.text).to_lower()
	for retired in ["нанять","наём","викинги","отряд"]:
		_check(not hud.contains(retired), label+"HUD still advertises "+retired)
	# Do not leave an untested idle loop after the last kill. Clear remaining
	# genuine attackers, waiting through the break to the next dispatch.
	for i in 7200:
		g.tick(STEP, Vector2.ZERO)
		if g.siege.wave > first_wave and g.siege.phase == "wave" and g.siege.spawn_index > 0: break
		_kill_current(g)
		if i%30 == 29: await process_frame
	_check(g.siege.wave > first_wave and g.siege.phase == "wave" and g.siege.spawn_index > 0, label+"no next attack without Enter")
	_check(g.bag == bag and g.stock == stock, label+"arcade loop granted or consumed materials")
	# A solo defeat has a real countdown, with no rescue from an absent player.
	g.hurt_hero(g.HERO_MAX_HP,"solo-test")
	g.arcade_horde.hud()
	_check(g.hp==0 and g.prompt.text.contains("костру") and not g.prompt.text.contains("напарник"), label+"incorrect solo revival hint")
	for i in ceili(g.RESPAWN_SECONDS/STEP)+2:
		g.tick(STEP,Vector2.ZERO)
		if g.hp>0: break
	_check(g.hp>0 and g.events.any(func(e): return e.kind=="heroRevived" and e.method=="camp"), label+"no solo respawn at camp")
	# A broken hearth ends this run. Delay past the prep window to catch phantom restarts.
	g.siege.fire = 0
	for i in 360: g.tick(STEP, Vector2.ZERO)
	_check(g.siege.phase == "lose", label+"lost camp relaunched instead of ending run")
	_check(not g.events.any(func(e): return e.kind in ["arcadeHire","garrisonHit","crewCover","builderHired"]),label+"solo arcade generated a friendly NPC event")
	var final_reserve: int = g.arcade_horde.sections
	var old_session_id := g.get_instance_id()
	fort._live_key(g, KEY_BACKSPACE)
	await process_frame
	await process_frame
	if not _check(is_instance_valid(fort.session) and fort.session.get_instance_id()!=old_session_id and is_instance_valid(fort.session.get("arcade_horde")), label+"Backspace did not start a fresh run"): return
	g = fort.session
	g.updating = false
	_check(g.map_id==MAP_ID and g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL and g.arcade_horde.auto_spawn, label+"restart changed map or camera")
	_check(g.arcade_horde.sections==0 and g.siege.wave==1 and g.build.records.is_empty(), label+"restart kept old economy or fort")
	_starter(g.battle_forge,label+"restart ")
	_check(not is_instance_valid(g.get("garrison")) and not is_instance_valid(g.get("companion")),label+"restart spawned allies")
	fort._live_key(g, KEY_ESCAPE)
	if not _check(fort.session == g and paused and g.pause_menu.opened, label+"Escape did not pause the run"): return
	g.pause_menu.menu_button.pressed.emit()
	if not _check(fort.session == g and paused and g.pause_menu.confirm_button.is_visible_in_tree(), label+"missing return confirmation"): return
	g.pause_menu.confirm_button.pressed.emit()
	if not _check(fort.session == null and fort.menu.visible and not paused, label+"cannot return to menu"): return
	await process_frame
	button.pressed.emit()
	g = fort.session
	if not _check(is_instance_valid(g) and g.map_id==MAP_ID, label+"menu re-entry changed the map"): return
	g.updating = false
	_check(g.siege.phase=="prep" and g.siege.opening.queue.size()==first_count and g.arcade_horde.sections==0, label+"wrong run after re-entry")
	_check(g.experience.level==1 and g.experience.pending==0 and g.arcade_horde.total_kills==0, label+"re-entry retained old rewards")
	_starter(g.battle_forge,label+"re-entry ")
	_check(is_equal_approx(arcade_speed,_early_speed(g)), label+"movement speed changed after re-entry")
	fort._leave_live()
	await process_frame
	print("ARCADE E2E ",MAP_ID," first_wave_enemies=",first_population," observed_active=",peak,
		" final_sections=",final_reserve," ok=",before==failures.size())

func _stress(fort: Node3D) -> void:
	# User hardware FPS is NOT measured. Only the wave index and survivability
	# are changed for this diagnostic. Use unmodified dispatch, HP, movement
	# and gate times; retain actual casualties and all map collisions.
	fort.menu.mode_buttons[MODE].pressed.emit()
	var g: Node3D = fort.session
	_check(g.map_id==MAP_ID,"stress scenario launched the wrong map")
	g.updating = false
	g.siege.wave = g.arcade_horde.PRESSURE.PEAK_WAVE
	g.siege.fire = 100000
	g.recover_at = 100000
	var seen := {}
	var families := {}
	var approaches := {}
	var peak := 0
	var at_peak := -1.0
	for i in 3000:
		g.tick(STEP, Vector2.ZERO)
		var count := 0
		for foe: Dictionary in g.siege.enemies:
			if foe.hp <= 0: continue
			count += int(foe.get("units",1))
			if foe.has("squad"):
				_check(foe.formation.size()+1==foe.units and foe.squad.health.size()==foe.units-1,"lost ranks")
			if seen.has(foe.id): continue
			seen[foe.id] = true
			families[foe.family] = int(families.get(foe.family,0))+1
			if foe.has("raid"): approaches[foe.raid.portal] = true
		if count > peak: peak = count
		if peak == 2000 and at_peak < 0: at_peak = g.siege.elapsed
		if at_peak > 0 and g.siege.elapsed > at_peak+1: break
		if i%45 == 44: await process_frame
	var passed: bool = peak==2000 and int(g.siege.opening.cap)==200 and approaches.size()==4 and families.size()>=2
	_check(passed, MAP_ID+": 2000 simultaneous fighters on all four fronts")
	print("ARCADE STRESS ",MAP_ID," planned=",g.siege.opening.population," formations_dispatched=",g.siege.spawn_index,
		" first_seen=",seen.size()," peak_living=",peak," wave_seconds_to_cap=",snappedf(at_peak-g.siege.opening.started_at,.01),
		" route_count=",approaches.size()," families=",families," ok=",passed)
	fort._leave_live()
	await process_frame

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	if OS.get_cmdline_user_args().has("--stress"):
		await _stress(fort)
	else:
		await _check_map(fort)
	if fort.session:
		fort._leave_live()
		await process_frame
	quit(0 if failures.is_empty() else 1)
