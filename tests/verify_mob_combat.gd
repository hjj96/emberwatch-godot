extends SceneTree
## Exercise the same scene, roster and damage hooks that players use.
const STEP := .025
const MAIN := preload("res://scenes/main_mode.gd")
const MAP_ID := MAIN.MAP_ID
const ROLES := ["orc","runner","archer","thrower","mage","brute","flyer","guardian","champion","warlord"]
var errors: Array[String] = []
var fort: Node3D
var g: Node3D
var raid: Node3D

func _initialize() -> void: _run.call_deferred()

func _check(condition: bool, detail: String) -> void:
	if not condition:
		errors.append(detail)
		push_error(detail)

func _open() -> void:
	fort.menu.mode_buttons[MAIN.ID].pressed.emit()
	g=fort.session
	_check(g.map_id==MAP_ID and is_instance_valid(g.arcade_horde),"wrong session")
	g._set_play_focus(true)
	g.updating=false
	raid=g.siege

func _role(foe: Dictionary) -> String:
	if foe.warlord: return "warlord"
	if foe.thrower: return "thrower"
	if foe.carries_bow: return "archer"
	return foe.family

func _roster(wave: int, expected: Array, sides: int) -> void:
	# Play from the title menu with the real prep timer and spawn schedule.
	# Nothing is enabled or spawned through the engineering panel.
	var seen := {}
	var fronts := {}
	_check(g.arcade_horde.auto_spawn and raid.phase=="prep","automatic first wave disabled")
	raid.wave = wave
	for i in ceili(24.0/STEP):
		g.tick(STEP,Vector2.ZERO)
		for foe in raid.enemies:
			var role := _role(foe)
			if not seen.has(role):
				seen[role]=raid.elapsed
				_check(is_instance_valid(foe.node) and foe.node.is_visible_in_tree(),"missing model for "+role)
			fronts[foe.raid.portal]=true
		if seen.has_all(expected) and fronts.size()==sides: break
	for role in expected: _check(seen.has(role),"missing wave %d role "%wave + role)
	_check(not seen.has("bone"),"undead outside forest roster")
	if wave==1: _check(not seen.has("warlord") and not seen.has("champion"),"premature heavy")
	_check(fronts.size()==sides and raid.wave==wave and raid.assault_time()-(wave-1)*g.arcade_horde.PRESSURE.STAGE_SECONDS<15.0,"mixed groups missed the start")
	_check(g.arcade_horde.warlord.boss.is_empty(),"premature timed boss")
	print("WAVE ",wave," ",g.map_id," front_count=",fronts.size()," spawn_seconds=",seen)
	_clear_actors()

func _spawn(data: Dictionary, at: Vector2) -> Dictionary:
	raid._spawn(data.merged({"portal":0,"x":at.x,"z":at.y,"hp":320},true))
	raid.spawn_index+=1
	return raid.enemies.back()

func _clear_actors() -> void:
	raid.archers.reset()
	raid.throwers.reset()
	raid.hexes.reset()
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
	if not raid.archers.shots.is_empty():
		_check(raid.archers.shots[0].from.distance_to(shot.parts.HandL[0].global_position)<.008,"arrow left the bow away from the grip")
	raid._damage(shot,1000,lane[1],false)
	for i in 28:
		raid.elapsed+=STEP
		raid.archers.tick()
	_check(g.hp==full-15 and raid.archers.shots.is_empty(),"detached arrow hits exactly once")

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
		var mage:=_spawn({"type":"runner","mage":true},lane[0])
		g.position_xz=lane[0]+Vector2.RIGHT*1.1
		_check(not raid.hexes._target(mage).is_empty(),"mage has no reachable siege target")
		raid._enemy(mage,STEP)
		_check(mage.has("hero_swing") and not mage.has("hex_order"),"mage targeted wall through a blocking hero")
		panel=g.build.records[id]
		panel.node.queue_free()
		g.build.records.erase(id)
		g.build.invalidate_index()
	_clear_actors()

func _mage(lane: Array[Vector2], palette: String) -> void:
	var panel: Dictionary=g.build.snap("wall",lane[0].lerp(lane[1],.5),1)
	var id: String=g.build._finish_ground(panel,false)
	g.build.invalidate_index()
	_check(not id.is_empty(),"missing spell target")
	if id.is_empty(): return
	var mage:=_spawn({"type":"runner","mage":true,"palette":palette},lane[0])
	g.position_xz=lane[1]+Vector2.RIGHT*4.
	var raised:=false
	for i in 90:
		raid.elapsed+=STEP
		raid._enemy(mage,STEP)
		if not raised and mage.has("hex_order") and raid.elapsed>=lerpf(mage.hex_order.start,mage.hex_end,.62):
			var wand: Node3D=mage.parts.HandR[0]
			_check(wand.position.y<1.32 if palette=="Slate" else wand.position.y>1.62,"wrong staff wind-up "+palette)
			raised=true
		if not raid.hexes.shots.is_empty(): break
	_check(raised and raid.hexes.shots.size()==1,"missing staff motion or hex "+palette)
	if not raid.hexes.shots.is_empty():
		var gem: Vector3=mage.parts.HandR[0].to_global(Vector3(-.17,1.3,.54))
		_check(raid.hexes.shots[0].from.distance_to(gem)<.008,"hex did not leave the posed staff")
		_check(mage.strike<raid.elapsed-.75,"spell triggered a melee attack")
	g.build.records[id].node.queue_free()
	g.build.records.erase(id)
	g.build.invalidate_index()
	_clear_actors()

func _throw(lane: Array[Vector2], palette: String) -> void:
	var foe:=_spawn({"type":"runner","thrower":true,"palette":palette},lane[0])
	g.position_xz=lane[1]
	raid._enemy(foe,STEP)
	_check(foe.has("throw_order") and is_instance_valid(foe.get("rock_prop")),"missing held rock")
	var held: Node3D=foe.get("rock_prop")
	foe.forge_time=raid.elapsed+.5
	var loaded:=false
	for i in 75:
		raid.elapsed+=STEP
		raid._enemy(foe,STEP)
		if not raid.throwers.shots.is_empty(): break
		if not foe.has("throw_order") or not is_instance_valid(held): continue
		var carry: Vector3=foe.parts.HandR[0].get_parent().to_local(held.global_position)
		# Expand the torso capsule (rounded at eye level) by the boulder radius.
		var core:=Vector3(carry.x,maxf(0.,carry.y-1.75),carry.z)
		_check(core.length()>.45+float(raid.throwers.cfg.rockRadius),"stone crosses torso or helmet "+palette+" "+str(carry))
		if not loaded and raid.elapsed>=lerpf(foe.throw_order.start,foe.throw_order.end,.66):
			_check(carry.y>2.5 if palette=="Ash" else carry.x<-.83,"wrong boulder wind-up "+palette)
			loaded=true
	_check(loaded and raid.throwers.shots.size()==1,"missing slowed motion or boulder "+palette)
	if not raid.throwers.shots.is_empty():
		var rock: Dictionary=raid.throwers.shots[0]
		var grip: Vector3=foe.parts.HandL[0].global_position.lerp(foe.parts.HandR[0].global_position,.5)+Vector3.UP*.12
		_check(rock.model==held and held.get_parent()==raid.throwers,"release swapped the held rock")
		_check(rock.from.distance_to(grip)<.008 and rock.from.distance_to(rock.model.global_position)<.008,"rock jumped on release")
		raid.throwers.reset()
		_check(rock.has("stopped_at") and raid.throwers.reservations.is_empty(),"reset left a boulder cue")
	_clear_actors()

func _heavy(lane: Array[Vector2]) -> void:
	var at := lane[0]
	var spider := _spawn({"type":"brute"},at)
	var hero: Vector2=at+Vector2.RIGHT*float(spider.melee_reach)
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
	g.position_xz=at+Vector2.RIGHT*float(guardian.melee_reach)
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

func _intercept(lane: Array[Vector2]) -> void:
	g.arcade_horde.auto_spawn=false
	var origin:=lane[0]
	var forward:=origin.direction_to(lane[1])
	var foe:=_spawn({"type":"runner","palette":"Moss"},origin)
	foe.goal=origin+forward*3.0
	g.position_xz=origin+forward*1.1
	g.hp=100
	g.recover_at=-1.0
	raid.damage_remainders.erase("host")
	foe.next=raid.elapsed+.5
	for i in 16: g.tick(STEP,Vector2.ZERO)
	_check(foe.at.distance_to(origin)<.02 and g.hp==100 and not foe.has("hero_swing"),"runner pushed through a blocking hero on cooldown")
	for i in 10: g.tick(STEP,Vector2.ZERO)
	_check(foe.has("hero_swing") and g.hp==100,"blocking hero did not trigger a telegraphed attack")
	for i in 70: g.tick(STEP,Vector2.ZERO)
	var planted: Vector2=foe.at
	var expected: Vector2=g.position_xz-forward*foe.melee_reach
	_check(g.hp==86 and planted.distance_to(expected)<.02,"runner did not hold at blade distance for a second attack")
	g.position_xz=origin+forward.orthogonal()*3.0
	for i in 22: g.tick(STEP,Vector2.ZERO)
	_check((foe.at-planted).dot(forward)>.25 and g.hp==86,"runner stayed locked after hero stepped aside")
	_clear_actors()

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	_open()
	_roster(1, ["runner","orc","archer"], 2)
	var lane:=_find_lane()
	_check(not lane.is_empty(),"open combat lane "+MAP_ID)
	if not lane.is_empty():
		_archer(lane)
		_mage(lane,"CreamCrest")
		_mage(lane,"Slate")
		_throw(lane,"Ash")
		_throw(lane,"CreamCrest")
		_heavy(lane)
		_intercept(lane)
	fort._leave_live()
	await process_frame
	_open()
	_roster(8, ROLES, 4)
	fort._leave_live()
	fort.queue_free()
	await process_frame
	await process_frame
	print("MOB COMBAT ",MAP_ID," archer, mage, thrower, spider, guardian, interception, errors=",errors.size())
	quit(int(not errors.is_empty()))
