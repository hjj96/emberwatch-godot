extends "res://tests/verify_mob_combat.gd"
## Cover both normal locomotion and the speed override used on long approaches.
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")

func _walk_and_fly() -> void:
	var reference: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(raid.REFERENCE))
	for kind in reference.stats:
		var original: Dictionary=reference.stats[kind]
		var live: Dictionary=raid.db.stats[kind]
		_check(is_equal_approx(live.speed,original.speed*.5*.70),kind+" march speed")
		_check(live.interval==original.interval,kind+" attack interval changed")
	_check(is_equal_approx(raid.db.stats.guardian.speed,raid.RunicGuardian.SPEED*.70),"guardian speed")
	for skin in ["08-reaver","16-snail","B01-gorr"]:
		var entry: Dictionary={}
		ROSTER.assign(entry,skin)
		var unit:=_spawn(entry,Vector2(8,-9))
		var spec: Dictionary=ROSTER.UNITS[skin]
		_check(is_equal_approx(unit.stats.speed,spec.speed*.70),skin+" speed")
		_check(unit.stats.interval==spec.interval,skin+" attack interval changed")
	var chief:=_spawn({"type":"champion","warlord":true,"haste":true},Vector2(-8,-9))
	_check(is_equal_approx(chief.stats.speed,reference.stats.champion.speed*.5*.70*g.arcade_horde.PRESSURE.EVENTS.HASTE),"warlord haste")
	var start:=Vector2(0,-10)
	var bat:=_spawn({"type":"flyer"},start)
	raid._bat(bat,STEP)
	_check(is_equal_approx(start.distance_to(bat.at),reference.stats.flyer.speed*.5*.70*.92*STEP),"flight distance")
	_clear_actors()

func _approach(wave: int, seconds: float) -> void:
	raid.wave=wave
	var entry:={"portal":0,"gate":0,"type":"runner","palette":"Moss","raid_pack":0,
		"raid_slot":0,"raid_lane":0.0,"raid_hook":0.0,"raid_depth":0.0,"raid_pace":1.0,
		"approach_seconds":seconds}
	var lane: Dictionary=g.raid_forest.departure(entry)
	var road:=Vector2(lane.start).distance_to(lane.neck)+Vector2(lane.neck).length()-17.
	var expected:=clampf(road/seconds,1.85*.95,1.85*2.85) if wave<3 else minf(road/seconds,5.4)
	var unit:=_spawn(entry,lane.start)
	_check(is_equal_approx(unit.stats.speed*unit.approach_pace,expected*.70),"wave %d, %.2fs approach" % [wave,seconds])
	_clear_actors()

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	_open()
	raid.begin()
	g.arcade_horde.auto_spawn=false
	_walk_and_fly()
	for wave in [1,3]:
		for seconds in [2.,12.,60.]: _approach(wave,seconds)
	fort._leave_live()
	fort.queue_free()
	await process_frame
	await process_frame
	print("ENEMY PACE walking, flight, haste, approach and caps errors=",errors.size())
	quit(int(not errors.is_empty()))
