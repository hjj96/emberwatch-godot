extends "res://tests/verify_xp_towers.gd"
## Calibrate opening hits against real Frontier profiles and measure complete
## attack cycles (including effects) with one and four stationary targets.
## Add -- --size-sweep for all attainable shot scales and eight spread targets.
## Add -- --progression-sweep for moving targets, both branches and maximum rate.
const LEVELS = preload("res://scenes/tower_levels.gd")
const SHOT_BOOSTS := [30,60,90,100] # 90 is the cumulative 30 + 60.
const STEP := .025
const DURATION := 40.0
const HEALTH := 1000000
# Sustained group damage by tier. Focus weapons give up some total damage,
# while pure supports are compared by allied hits and time-weighted slow.
const PACK_MIN := [185,300,900,1550,3750]
const PACK_MAX := [410,780,1550,2700,5300]
const SCENARIOS := ["moving","power","control","rapid"]

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.updating = false
	g.position_xz = AT + Vector2.DOWN*2
	siege = g.siege
	siege.phase = "wave"
	combat = g.battle_forge.combat
	g.battle_forge.grant_card(1)
	var token: String = g.battle_forge.place_card(1,AT)
	if token.is_empty():
		push_error("Missing artillery site")
		quit(1)
		return
	rig = g.build.records[token]
	_level_damage()
	_opening()
	_pool()
	var reports := {}
	var footprints := {}
	var sizes:=OS.get_cmdline_user_args().has("--size-sweep")
	var sweep:=OS.get_cmdline_user_args().has("--progression-sweep")
	var scenarios := {}
	if sweep:
		for scenario in SCENARIOS: scenarios[scenario] = {}
	for id in range(1,96):
		_equip(id)
		_cadence(id)
		for branch in ["","power","control"]:
			var base := _power(id,branch)
			if not _status_key(id).is_empty():
				check(base==0,"support profile has damage")
			else:
				check(base>0,"missing attack damage "+branch)
		if DisplayServer.get_name() == "headless" or sizes or sweep or OS.get_environment("EMBERWATCH_DPS") == "1":
			var solo := _sample(1)
			var pack := _sample(4)
			reports[id] = [solo,pack]
			if sizes or OS.get_environment("EMBERWATCH_DPS") == "1":
				print("DPS ",id," ",solo," ",pack)
			if sizes:
				var series := [pack]
				var ranks := [_sample(8)]
				reports[id].append(ranks[0])
				for percent in SHOT_BOOSTS:
					rig.boosts={"size":percent}
					var boosted:=_sample(4)
					check(boosted>=0.0 and is_finite(boosted),"invalid damage at size +%d"%percent)
					if _status_key(id).is_empty():
						check(boosted>0,"no group hit at size +%d"%percent)
					else:
						check(boosted==0,"size caused direct status damage")
					series.append(boosted)
					var wide := _sample(8)
					check(is_finite(wide) and wide>=0.0,"invalid damage on a wide front")
					if not _status_key(id).is_empty(): check(wide==0.0,"size converted a control effect into damage")
					ranks.append(wide)
				rig.erase("boosts")
				footprints[id]=[series,ranks]
				print("SIZES ",id," ",series)
				print("RANKS ",id," ",ranks)
			if sweep:
				for scenario in SCENARIOS:
					rig.branch = scenario if scenario in ["power","control"] else ""
					rig.boosts = {}
					if scenario=="rapid": rig.boosts={"rate":200}
					if scenario=="control": rig.boosts={"damage":50,"rate":50,"size":60}
					var moving: bool = scenario=="moving"
					var sample := [_sample(1,moving),_sample(4,moving)]
					scenarios[scenario][id] = sample
					print(scenario," ",id," ",sample[0]," ",sample[1])
				rig.erase("boosts")
				rig.erase("branch")
		if id % 8 == 0: await process_frame
	for id in reports:
		if not _status_key(id).is_empty():
			check(reports[id].all(func(dps): return dps==0.0),"tower %d status dealt damage" % id)
			continue
		check(reports[id][1] > 0,"tower %d failed to damage a group" % id)
	if not reports.is_empty():
		_levels(reports,footprints)
		for scenario in scenarios: _compare_scenario(scenario,scenarios[scenario])
		await _supports()
	_reset()
	fort._leave_live()
	await process_frame
	print("TOWER BALANCE 95 towers, 19 lines, 76 level increases, base/power/control, opening hits, projectile pool, DPS profiles=",reports.size()," errors=",failures.size())
	quit(0 if failures.is_empty() else 1)

# Check real volleys across each consecutive pair. Raw projectile damage
# alone does not capture burst length, piercing, poison, or reload speed.
func _compare_scenario(scenario: String, reports: Dictionary) -> void:
	for path: Array in LEVELS.LINES:
		for i in range(1,path.size()):
			var id: int = path[i]
			if not _status_key(id).is_empty(): continue
			var source: int = path[i-1]
			for j in 2:
				var before: float = reports[source][j]
				var after: float = reports[id][j]
				check(after>before,"%s %d -> %d (%d targets): %.1f -> %.1f" % [
					scenario,source,id,1 if j==0 else 4,before,after])

func _supports() -> void:
	# With a fixed ally, support value should survive a change of weapon,
	# including upgrades which introduce their own damage (meteors, ship).
	for path: Array in LEVELS.LINES:
		if _status_key(path[0]).is_empty(): continue
		var previous := 0.0
		var chilled := 0.0
		for id: int in path:
			_equip(id)
			var ally := {}
			var gain := _sample(4,false,ally)
			check(gain>previous,"allied DPS at %d: %.1f -> %.1f" % [id,previous,gain])
			previous = gain
			if path[0] in combat.ICE_TOWERS:
				check(ally.slow>chilled,"frost coverage at %d: %.1f -> %.1f" % [id,chilled,ally.slow])
				chilled = ally.slow
			if OS.get_environment("EMBERWATCH_DPS") == "1": print("ALLY ",id," ",gain," ",ally.slow)
		await process_frame

func _levels(reports: Dictionary, footprints: Dictionary) -> void:
	for path: Array in LEVELS.LINES:
		for tier in path.size():
			var tower: int = path[tier]
			if not _status_key(tower).is_empty(): continue
			var pack: float = reports[tower][1]
			check(pack>=PACK_MIN[tier] and pack<=PACK_MAX[tier],"group damage outside tier %d: tower %d, %.1f" % [tier+1,tower,pack])
			if tier>=3:
				check(pack>=1.5*reports[tower][0],"tower %d lacks group impact" % tower)
		for i in range(1,path.size()):
			var source: int = path[i-1]
			var id: int = path[i]
			var label: String = "%d -> %d" % [source,id]
			var reach: float = combat.ATTACKS[source][3] if source>3 else [0.,15.,14.,13.5][source]
			check(combat.ATTACKS[id][3]>=reach, "shorter firing range "+label)
			if source in combat.FIRE_TOWERS:
				var power: int = combat.FIRE_TOWERS.get(id,combat.BALANCE.METEOR_FIRE.get(id,0))
				check(power>combat.FIRE_TOWERS[source] or
					(power==combat.FIRE_TOWERS[source] and reports[id][1]>0),"fire vulnerability "+label)
			if id in combat.ICE_TOWERS:
				check(combat.ICE_TOWERS[id]>combat.ICE_TOWERS[source] and
					combat.BALANCE.SHATTER[id]>combat.BALANCE.SHATTER[source],"frost and shatter "+label)
			if not _status_key(id).is_empty():
				check(not _status_key(source).is_empty(),"lost attack damage "+label)
				continue
			var pack: float = reports[id][1]
			var before: float = reports[source][1]
			check(pack >= 1.25*before,"group DPS %s: %.1f -> %.1f" % [label,before,pack])
			check(reports[id][0] > 0 and reports[id][0] >= 1.20*reports[source][0],"solo DPS %s: %.1f -> %.1f" % [label,reports[source][0],reports[id][0]])
			if footprints.is_empty(): continue
			for formation in 2:
				for step in range(SHOT_BOOSTS.size()+1):
					var previous: float = footprints[source][formation][step]
					var improved: float = footprints[id][formation][step]
					check(improved>previous,"DPS %s (%d targets, shot size %d): %.1f -> %.1f"%
						[label,4*(formation+1),0 if not step else SHOT_BOOSTS[step-1],previous,improved])

func _equip(id: int) -> void:
	_reset()
	var kit: Dictionary = g.battle_forge._kit(id)
	rig.type = kit.type
	g.battle_forge._install(rig,kit)

func _cadence(id: int) -> void:
	var base: Dictionary=g.build.upgrades.profile(rig.type)
	var original: float=base.interval if id<=3 else combat.ATTACKS[id][2]
	var saved: Dictionary=rig.get("boosts",{})
	for boost in [0,50,200,300]:
		rig.boosts={"rate":boost}
		var actual: float
		if id==1: actual=siege._bolt_cycle(rig,base)
		elif id<=3: actual=siege.heavy._cycle(rig)
		else: actual=combat._cooldown(rig,id)
		check(is_equal_approx(actual,original/(4.*(1.+mini(boost,200)*.01))),"fire rate x4 vs authored with %d%% boost"%boost)
	rig.boosts=saved

func _power(id: int, branch: String) -> int:
	if not _status_key(id).is_empty(): return int(combat.ATTACKS[id][1])
	if id > 3:
		var raw:=int(combat.ATTACKS[id][1])
		return raw + (combat.BALANCE.power_bonus(raw) if branch=="power" else 0)
	var profile: Dictionary = g.build.upgrades.profile(LEVELS.family(id),branch)
	return int(profile.base+profile.impact) if id==2 else int(profile.damage)

func _opening() -> void:
	# Watch's extra reach and faster bolts should cost some sustained damage
	# relative to Iron Fang, even after the game rounds the hit to whole HP.
	var upgrades: Node=g.build.upgrades
	var base: Dictionary=upgrades.profile("turret")
	var watch: Dictionary=upgrades.profile("turret","control")
	var fang: Dictionary=upgrades.profile("turret","power")
	check(watch.range>base.range and watch.interval<base.interval,"Watch has no reach or cadence advantage")
	check(upgrades.base_damage(watch.damage)/watch.interval<upgrades.base_damage(fang.damage)/fang.interval,
		"Watch eclipses Iron Fang on an open road")
	# Expected hits on a normal target and a runner near the blast centre.
	# Runner mitigation precedes the global bonus. Archers take full damage.
	var hits := {1:[45,30], 2:[80,50], 3:[75,75]}
	for id in hits:
		_equip(id)
		var opening_hp := {"orc":range(39,50)+[76],"runner":range(23,33)+[43],"archer":[40]}
		for family in opening_hp:
			var damage: int = hits[id][1 if family=="runner" else 0]
			for hp: int in opening_hp[family]:
				hp*=10 # full formation at the centre of the blast
				var count := ceili(float(hp)/damage)
				_reset()
				var aim := AT+Vector2(6,0)
				siege._spawn({"portal":0,"type":"runner" if family == "archer" else family,
					"archer":family == "archer","x":aim.x,"z":aim.y,"hp":hp})
				var foe: Dictionary = siege.enemies[0]
				if id == 2: _spawn(aim + Vector2(0,.35))
				for n in count:
					rig.ammo = 6
					check(AIM.wait_for_shot(siege,rig,STEP),"opening shot %d did not launch" % (n+1))
					if id == 1:
						for i in 16: siege.arcade_volley.tick(STEP)
					else:
						rig.ammo = 0
						for i in 31:
							siege.elapsed += STEP
							siege.heavy.tick(STEP)
					var expected := maxi(0,hp-(n+1)*damage)
					check(foe.hp==expected, "%s %d hit %d expected %d HP left, got %d" % [family,hp,n+1,expected,foe.hp])
					if foe.hp==0: break
					siege.elapsed += 4.0
	_reset()

func _pool() -> void:
	_equip(1)
	_spawn(AT+Vector2(6,0))
	var foe: Dictionary = siege.enemies[0]
	var shots: int = siege.arcade_volley.COUNT + 8
	check(AIM.face(rig,foe),"failed to aim before projectile pool test")
	for i in shots: siege._shot(rig,foe,false)
	check(siege.arcade_volley.bolts.size()==shots,"lost in-flight bolts when streaks fill")
	for i in 24: siege.arcade_volley.tick(STEP)
	check(foe.hp==10000-shots*45 and siege.arcade_volley.promised.is_empty(),"pool damage and reservations")
	_reset()

func _level_damage() -> void:
	_equip(1)
	rig.boosts = {"damage":50}
	check(_fire()==roundi(9*5.0*1.50),"boosted ballista damage")
	check(preload("res://tests/tower_fixture.gd").upgrade(g.battle_forge,rig.id) and rig.forge_id==16,"ballista level II")
	check(_fire()==3*roundi(15*5.0*1.50),"boosted burst after level up")
	rig.erase("boosts")
	check(_fire()==3*roundi(15*5.0),"unboosted burst after level up")
	_reset()

func _sample(count: int, moving := false, ally: Variant = null) -> float:
	_reset()
	combat.fit_model(rig)
	# Spawn indices affect approach goals and target priorities. Start each
	# sample from the same formation and weapon bearing, even in a sweep.
	siege.spawn_index=0
	var points := [Vector2(6,0),Vector2(5.2,.25),Vector2(6.6,-.65),Vector2(6.25,1.1)]
	if count==8:
		# An identical formation for every tower. Leave a body-width between
		# neighbours and keep a second rank for flank and broadside attacks.
		points = [
			Vector2(5.2,0),Vector2(5.2,-1.4),Vector2(5.2,1.4),
			Vector2(6.7,0),Vector2(6.7,-2.1),Vector2(6.7,2.1),
			Vector2(8.2,-.7),Vector2(8.2,.7),
		]
	for i in count:
		_spawn(AT+points[i],HEALTH)
	check(AIM.face(rig,siege.enemies[0]),"failed to align the test rig")
	var duration := 25.0 if ally!=null else DURATION
	var slow := 0.0
	var dealt := 0
	for i in roundi(duration/STEP):
		siege.elapsed += STEP
		if moving:
			var offset := Vector2(0,2.0*sin(i*STEP*TAU/8.0))
			for j in count: siege.enemies[j].at = AT+points[j]+offset
		if rig.forge_id == 1:
			siege._turrets(STEP)
			siege.arcade_volley.tick(STEP)
		elif rig.forge_id <= 3:
			siege.heavy.tick(STEP)
		else:
			combat.tick()
		# Return displaced test actors to their approach after each frame.
		if moving: continue
		for j in count:
			var foe: Dictionary = siege.enemies[j]
			foe.at = AT+points[j]
			if ally==null: continue
			slow += (1.0-siege._ice_speed(foe))*STEP
			if (i+1)%roundi(1.0/STEP)==0:
				var impact: int = combat.COMBOS.shatter(combat,foe,"ally",75)
				siege.tower_hit(foe,impact,AT,false)
				dealt -= 75
	if ally!=null: ally.slow = snappedf(slow*100.0/duration/count,.1)
	var status := _status_key(rig.forge_id)
	if not status.is_empty():
		check(siege.enemies.any(func(foe): return foe.has(status)),"%s missed group of %d" % [status,count])
	for foe in siege.enemies:
		check(foe.hp>0,"DPS measurement capped by target health (%d targets)"%count)
		dealt += HEALTH-int(foe.hp)
	return snappedf(dealt/duration,.1)
