extends SceneTree
## Spawn the actual models and lock real projectiles onto a point in Frontier.
const MODE = preload("res://scenes/main_mode.gd")
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")
const RANGED = preload("res://scenes/bestiary/ranged.gd")
var errors: Array[String] = []
var g: Node3D
var battle: Node3D
var source := Vector2(5, 5)
var target := Vector2(5, 10)

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func spawn(id: String, perimeter := false) -> Dictionary:
	var row := {"portal":0, "x":source.x, "z":source.y, "type":"runner", "bestiary":id}
	if perimeter: row.gate = 0
	battle._spawn(row)
	battle.spawn_index += 1
	var foe: Dictionary = battle.enemies.back()
	foe.node.rotation.y = battle._yaw(source.direction_to(target))
	return foe

func retire(foe: Dictionary) -> void:
	battle.ranged.reset()
	battle.enemies.erase(foe)
	foe.node.free()

func advance(foe: Dictionary, seconds: float) -> void:
	var steps := ceili(seconds / .016)
	var dt := seconds / steps
	for i in steps:
		battle.elapsed += dt
		if foe.has("ranged_order"): battle._enemy(foe, dt)
		battle.ranged.tick()

func species(id: String) -> void:
	var foe := spawn(id)
	g.position_xz = target
	g.hp = 100
	battle.damage_remainders.erase("host")
	var is_shooter := RANGED.PROFILES.has(id)
	var draw: bool = battle.ranged.update(foe)
	check(draw == is_shooter, "ranged eligibility " + id)
	if draw:
		check(foe.node.cast_bone >= 0, "missing socket " + id)
		advance(foe, .35)
		check(foe.node.player.current_animation == "Ranged", "windup " + id)
		advance(foe, .54)
		check(battle.ranged.shots.size() == 1, "no launch " + id)
		var shot: Dictionary = battle.ranged.shots[0] if not battle.ranged.shots.is_empty() else {}
		if not shot.is_empty():
			check(shot.from.is_equal_approx(foe.node.cast_point()), "stale launcher pose " + id)
			check(shot.launch == foe.cast_release and shot.launch >= shot.contact, "release timing " + id)
		check(not battle.ranged.update(foe), "cooldown " + id)
		advance(foe, 1.0)
		check(shot.has("stopped_at") and absf(shot.last.distance_to(battle._world(target,MODE.HERO_TORSO))-.48*MODE.ACTOR_SCALE)<.001,
			"projectile passed through the hero "+id)
		var raw := roundi(foe.stats.damage * RANGED.PROFILES[id][3])
		var total := floori(raw * (115 + 5 * foe.threat) / 100.0)
		if RANGED.PROFILES[id][0] in ["venom", "flask"]:
			check(not battle.ranged.poison.is_empty(), "poison missing " + id)
		advance(foe, 1.0)
		check(g.hp == 100-total and battle.ranged.poison.is_empty(), "damage " + id + " " + str(100-g.hp) + "/" + str(total))
	g.position_xz = source
	foe.ranged_ready = 0.0
	foe.next = 0.0
	battle._enemy(foe, .016)
	check(foe.has("hero_swing") and not foe.has("ranged_order"), "melee " + id)
	retire(foe)

func evasions() -> void:
	g.hp = 100
	g.position_xz = target
	var foe := spawn("08-reaver", true)
	battle._enemy(foe, .016)
	check(foe.has("ranged_order"), "mantis did not aim")
	g.position_xz += Vector2.RIGHT * 3.0
	advance(foe, 2.0)
	check(g.hp == 100 and battle.ranged.poison.is_empty(), "homing spit")
	g.position_xz = target
	foe.ranged_ready = 0.0
	battle._enemy(foe, .016)
	check(foe.has("ranged_order"), "second draw")
	battle._damage(foe, 1, target, false)
	check(not foe.has("ranged_order") and battle.ranged.draws.is_empty(), "hit failed to interrupt")
	advance(foe, 1.6)
	battle._enemy(foe, .016)
	advance(foe, .87)
	check(not battle.ranged.shots.is_empty(), "third launch")
	battle.damage_remainders.erase("host")
	battle._damage(foe, foe.hp, target, false)
	battle.enemies.erase(foe)
	g.arcade_horde._prune_sources()
	check(battle.damage_rates.has(foe.id), "lost scaling on projectile at wave boundary")
	advance(foe, .62)
	g.arcade_horde._prune_sources()
	check(not battle.ranged.poison.is_empty() and battle.damage_rates.has(foe.id), "lost scaling on poison")
	advance(foe, 1.5)
	check(g.hp == 97 and battle.ranged.shots.is_empty(), "flight after shooter death")
	g.arcade_horde._prune_sources()
	check(not battle.damage_rates.has(foe.id), "stale source")
	foe.node.free()

func tower_shot() -> void:
	target = Vector2(-4,-4)
	source = target + Vector2.UP * 5.0
	g.position_xz = target + Vector2.DOWN * 2.7
	var tower: Dictionary = g.build.snap("turret", target, 0)
	if g.build._placement(tower, "", false) != "" or g.build._finish_ground(tower, false).is_empty():
		check(false, "tower placement")
		return
	g.position_xz = Vector2(9,9)
	var before: int = tower.hp
	var foe := spawn("56-ballista")
	battle._enemy(foe, .016)
	check(foe.has("ranged_order") and foe.ranged_order.target == tower.id, "tower aim")
	if foe.has("ranged_order"):
		var point: Vector3=foe.ranged_order.to
		check(Vector2(point.x,point.z).distance_to(target)>=g.build.shape(tower)[4],"hidden tower impact")
	advance(foe,.87)
	if not battle.ranged.shots.is_empty():
		var shot: Dictionary=battle.ranged.shots.front()
		check(shot.damage==18 and shot.building_damage==45,"siege bolt carries separate damage")
		battle._damage(foe,foe.hp,source,false)
		battle.enemies.erase(foe)
		g.arcade_horde._prune_sources()
	else:
		check(false,"siege bolt not in flight")
	advance(foe,1.2)
	check(before-tower.hp==60, "exact siege hit after shooter death")
	retire(foe)

func wall_spell() -> void:
	target=Vector2(4,-4)
	source=target+Vector2.UP*4.2
	g.position_xz=target+Vector2.DOWN*2.7
	var wall: Dictionary=g.build.snap("wall",target,0)
	if g.build._finish_ground(wall,false).is_empty():
		check(false,"wall placement")
		return
	g.build.invalidate_index()
	g.position_xz=Vector2(-9,9)
	for id in ["09-abyss","12-hexer"]:
		var foe:=spawn(id)
		foe.ranged_ready=INF
		var hp: int=wall.hp
		var launches:=0
		battle._enemy(foe,.02)
		check(foe.has("hex_order"),"wall draw "+id)
		if foe.has("hex_order"):
			var spot: Vector3=foe.hex_order.to
			check(g._gap(Vector2(spot.x,spot.z),g.build.shape(wall))>=g.build.shape(wall)[4],"hidden wall impact "+id)
		foe.forge_time=battle.elapsed+.4
		for i in 125:
			battle.elapsed+=.02
			if foe.has("forge_time"): battle._slow_attack(foe,.02)
			battle._enemy(foe,.02)
			battle.hexes.tick()
			var player: AnimationPlayer=foe.node.player
			check(player.current_animation!=&"Attack","melee pose during spell "+id)
			if foe.get("cast_release",-1.)==battle.elapsed:
				launches+=1
				check(player.current_animation==&"Ranged" and not battle.hexes.shots.is_empty(),"release "+id)
				if not battle.hexes.shots.is_empty():
					check(foe.node.cast_point().is_equal_approx(battle.hexes.shots[0].from),"spell socket "+id)
		check(launches==1 and wall.hp<hp and battle.hexes.shots.is_empty(),"spell contact "+id)
		retire(foe)

func run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort.menu.mode_buttons[MODE.ID].pressed.emit()
	g = fort.session
	g.updating = false
	g.arcade_horde.auto_spawn = false
	g.air = 0
	g.recover_at = -1.0
	battle = g.siege
	check(battle.begin(), "start wave")
	var regular := 0
	for id: String in ROSTER.UNITS:
		if id.begins_with("B"):
			check(not RANGED.PROFILES.has(id), "ranged boss " + id)
			continue
		regular += 1
		species(id)
	check(regular == 60 and RANGED.PROFILES.size() == 18, "expected 18 of 60")
	evasions()
	tower_shot()
	wall_spell()
	print("BESTIARY ranged=", RANGED.PROFILES.size(), "/", regular, " errors=", errors.size(), " ok=", errors.is_empty())
	fort._leave_live()
	await process_frame
	quit(0 if errors.is_empty() else 1)
