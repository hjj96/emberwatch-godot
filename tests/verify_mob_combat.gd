extends SceneTree
## Exercise the same scene, roster and damage hooks that players use.
const STEP := .025
const ROLES := ["runner","archer","thrower","mage","brute","flyer","bone","guardian","warlord"]
var errors: Array[String] = []
var fort: Node3D
var g: Node3D
var raid: Node3D

func _initialize() -> void: _run.call_deferred()

func _check(condition: bool, detail: String) -> void:
	if not condition:
		errors.append(detail)
		push_error(detail)

func _open(map_id: String, mode: String) -> void:
	fort._open_live(map_id,mode,true)
	g=fort.session
	g.updating=false
	raid=g.siege

func _role(row: Dictionary) -> String:
	for flag in ["warlord","archer","thrower","mage","bone"]:
		if row.get(flag,false): return flag
	return row.type

func _roster(queue: Array, mode: String) -> void:
	var roles := {}
	for row in queue:
		var role := _role(row)
		if not roles.has(role): roles[role]=row
	for role in ROLES:
		var key: String = "orc" if role=="runner" and not roles.has(role) else role
		_check(roles.has(key),"%s lacks %s" % [mode,role])
		if not roles.has(key): continue
		var before: int=raid.enemies.size()
		raid._spawn(roles[key])
		raid.spawn_index+=1
		_check(raid.enemies.size()==before+1,"%s cannot spawn %s" % [mode,role])
		if raid.enemies.size()==before+1:
			var spawned: Dictionary=raid.enemies.back()
			_check(is_instance_valid(spawned.node) and spawned.node.visible,"%s cannot show %s" % [mode,role])
			match role:
				"archer": _check(spawned.carries_bow,"%s archer has no bow"%mode)
				"warlord": _check(spawned.warlord,"%s did not spawn a warlord"%mode)
				"thrower": _check(spawned.thrower,"%s thrower has wrong rig"%mode)
				"runner": _check(spawned.family in ["runner","orc"],"%s incorrect footman"%mode)
				_: _check(spawned.family==role,"%s wrong role for %s" % [mode,role])
	print("ROSTER ",g.map_id," ",mode," ",queue.size()," ",roles.keys())
	_clear_actors()
	raid.spawn_index=0

func _spawn(data: Dictionary, at: Vector2) -> Dictionary:
	raid._spawn(data.merged({"portal":0,"x":at.x,"z":at.y,"hp":320},true))
	raid.spawn_index+=1
	return raid.enemies.back()

func _clear_actors() -> void:
	raid.archers.reset()
	raid.heavy_attacks.reset()
	for foe in raid.enemies:
		if is_instance_valid(foe.node): foe.node.queue_free()
	raid.enemies.clear()

func _find_lane() -> Array[Vector2]:
	for x in range(-13,15,2):
		for z in range(-12,15,2):
			var start:=Vector2(x,z)
			var end:=start+Vector2.RIGHT*5.4
			if g._blocked(start,start,.0,.50) or g._blocked(end,end,.0,.50): continue
			if not raid.projectile_clear(raid._world(start,1.19),raid._world(end,.96),""): continue
			return [start,end]
	return []

func _archer(lane: Array[Vector2]) -> void:
	var shot: Dictionary=_spawn({"type":"runner","archer":true},lane[0])
	g.position_xz=lane[1]
	var full: int=g.hp
	raid.elapsed=5.0
	raid._enemy(shot,STEP)
	_check(shot.has("bow_order") and g.hp==full,"archer locks an aim before release")
	raid._damage(shot,1,lane[1],false)
	_check(not shot.has("bow_order") and raid.archers.shots.is_empty(),"hit cancels a held arrow")
	raid.elapsed=8.0
	raid._enemy(shot,STEP)
	raid.elapsed+=.72
	raid._enemy(shot,STEP)
	_check(raid.archers.shots.size()==1 and g.hp==full,"arrow is in flight before contact")
	raid._damage(shot,1000,lane[1],false)
	for i in 28:
		raid.elapsed+=STEP
		raid.archers.tick()
	_check(g.hp==full-12 and raid.archers.shots.is_empty(),"detached arrow hits exactly once")

	_clear_actors()
	shot=_spawn({"type":"runner","archer":true},lane[0])
	raid.elapsed=14.0
	raid._enemy(shot,STEP)
	raid.elapsed+=.72
	raid._enemy(shot,STEP)
	var middle: Vector2=lane[0].lerp(lane[1],.50)
	var panel: Dictionary=g.build.snap("wall",middle,1)
	var id: String=g.build._finish_ground(panel,false)
	g.build.invalidate_index()
	var previous: int=g.hp
	for i in 28:
		raid.elapsed+=STEP
		raid.archers.tick()
	var report: Array=g.events.filter(func(row): return row.kind=="orcArrowImpact")
	_check(id!="" and g.hp==previous and report.size()==2 and report.back().blocked,"new wall intercepts an arrow already in flight")
	if id!="":
		panel=g.build.records[id]
		panel.node.queue_free()
		g.build.records.erase(id)
		g.build.invalidate_index()
	_clear_actors()

func _heavy(lane: Array[Vector2]) -> void:
	var at := lane[0]
	var hero := at+Vector2.RIGHT*1.65
	var spider := _spawn({"type":"brute"},at)
	g.position_xz=hero
	raid.elapsed=18.0
	var hp: int=g.hp
	raid._enemy(spider,STEP)
	_check(spider.has("heavy_order") and g.hp==hp,"spider telegraphs a lunge")
	g.position_xz=at+Vector2.RIGHT*4.5
	raid.elapsed+=.55
	raid._enemy(spider,STEP)
	_check(g.hp==hp and not spider.has("heavy_order"),"spider misses when the hero leaves the marker")
	g.position_xz=hero
	raid.elapsed+=3.0
	raid._enemy(spider,STEP)
	raid.elapsed+=.55
	raid._enemy(spider,STEP)
	_check(g.hp<hp,"spider lunge can hit")
	_clear_actors()

	var guardian := _spawn({"type":"guardian"},at)
	g.position_xz=hero
	raid.elapsed=27.0
	hp=g.hp
	raid._enemy(guardian,STEP)
	_check(guardian.has("heavy_order") and guardian.node.state==&"CrossStrike","runic guard starts the cross strike clip")
	raid.elapsed+=.64
	raid._enemy(guardian,STEP)
	_check(g.hp<hp,"cross strike resolves on contact")
	raid.elapsed+=3.5
	raid._enemy(guardian,STEP)
	_check(guardian.has("heavy_order") and guardian.node.state==&"GroundSlam","next runic attack uses the slam clip")
	g.air=.70
	hp=g.hp
	raid.elapsed+=.87
	raid._enemy(guardian,STEP)
	_check(g.hp==hp,"hero jumps above the ground slam")
	g.air=0.0
	_clear_actors()

func _finale(map_id: String) -> void:
	_open(map_id,"arcade_horde")
	var arcade: Node=g.arcade_horde
	raid.begin()
	g.now=arcade.finale.due-.1
	arcade.tick()
	_check(arcade.finale.boss.is_empty(),"no boss before timer")
	g.now+=.11
	arcade.tick()
	arcade.tick()
	var arrivals: Array=g.events.filter(func(row): return row.kind=="arcadeBoss")
	var boss: Dictionary=arcade.finale.boss
	_check(arrivals.size()==1 and not boss.is_empty(),"one boss at the end of the timer")
	if boss.is_empty(): return
	_check(boss.hp==1200 and boss.warlord and raid.opening.queue.size()==raid.spawn_index,"boss owns the final slot")
	raid._damage(boss,1500,Vector2.ZERO)
	raid.tick(STEP)
	_check(raid.phase=="win" and raid.fire>0 and raid.enemies.is_empty(),"boss defeat completes the run")
	fort._restart_fort(false,g,map_id)
	g=fort.session
	_check(g.arcade_horde.finale.boss.is_empty() and g.siege.phase=="prep","restart resets the finale")

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id in ["compact","frontier"]:
		_open(map_id,"normal")
		_roster(raid._wave_plan(8).queue,"normal")
		_open(map_id,"fort_test")
		_roster(g.fort_test.scenario.opening.queue,"fort")
		raid.begin()
		var lane:=_find_lane()
		_check(not lane.is_empty(),"open combat lane "+map_id)
		if not lane.is_empty():
			_archer(lane)
			_heavy(lane)
		_open(map_id,"orc_tide")
		_roster(g.fort_test.scenario.opening.queue,"tide")
		_open(map_id,"creator")
		for i in 3: g.creator.cycle()
		_roster(g.creator.plan().queue,"creator")
		_open(map_id,"arcade_horde")
		_roster(g.arcade_horde.plan(7).queue,"arcade")
		_finale(map_id)
		fort._leave_live()
		await process_frame
	print("MOB COMBAT five modes, archer, spider, guardian and finale, errors=",errors.size())
	quit(int(not errors.is_empty()))
