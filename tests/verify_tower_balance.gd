extends "res://tests/verify_xp_towers.gd"
## Calibrate opening hits against real Frontier profiles and measure complete
## attack cycles (including effects) with one and four stationary targets.
## Add -- --size-sweep for all attainable shot scales and eight spread targets.
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const SHOT_BOOSTS := [30,60,90,100] # 90 is the cumulative 30 + 60.
const STEP := .025
const DURATION := 40.0
const HEALTH := 1000000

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
	_fusion_damage()
	_opening()
	_pool()
	var reports := {}
	var footprints := {}
	var sizes:=OS.get_cmdline_user_args().has("--size-sweep")
	for id in range(1,96):
		_equip(id)
		_cadence(id)
		for branch in ["","power","control"]:
			var base := _power(id,branch)
			if not _status_key(id).is_empty():
				check(base==0,"support profile has damage")
			elif RECIPES.PAIRS.has(id):
				var pair: Array = RECIPES.PAIRS[id]
				check(base > _power(pair[0],branch) and base > _power(pair[1],""),"non-increasing damage "+branch)
		if DisplayServer.get_name() == "headless" or sizes or OS.get_environment("EMBERWATCH_DPS") == "1":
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
		if id % 8 == 0: await process_frame
	for id in reports:
		if not _status_key(id).is_empty():
			check(reports[id].all(func(dps): return dps==0.0),"tower %d status dealt damage" % id)
			continue
		check(reports[id][1] > 0,"tower %d failed to damage a group" % id)
		if not RECIPES.PAIRS.has(id): continue
		var source: int = RECIPES.PAIRS[id][0]
		var other: int = RECIPES.PAIRS[id][1]
		var group_min: float=1.2*(reports[source][1]+reports[other][1])
		check(reports[id][1]>=group_min,"group DPS %d + %d -> %d: %.1f, required %.2f" % [source,other,id,reports[id][1],group_min])
		if sizes:
			check(reports[id][2] >= 1.1*(reports[source][2]+reports[other][2]),"wide DPS vs pair %d"%id)
			# The installed weapon keeps its size card. A second foundation
			# bought with the unused ingredient would start with no card.
			for formation in 2:
				var minimum:=1.2 if formation==0 else 1.1
				for step in range(1,SHOT_BOOSTS.size()+1):
					var kept: float=footprints[source][formation][step]+footprints[other][formation][0]
					check(footprints[id][formation][step]>=minimum*kept,
						"size +%d%% (%d targets) vs keeping both towers %d + %d -> %d"%[SHOT_BOOSTS[step-1],4*(formation+1),source,other,id])
		# The serpent needs two targets. The drakkar fires into a rear rank.
		if id not in [43,62]:
			var solo_min: float=1.15*(reports[source][0]+reports[other][0])
			check(reports[id][0]>0.0 and reports[id][0]>=solo_min,"solo DPS %d + %d -> %d: %.1f, required %.2f" % [source,other,id,reports[id][0],solo_min])
	if not reports.is_empty(): _tiers(reports)
	_reset()
	fort._leave_live()
	await process_frame
	print("TOWER BALANCE 95 towers, 85 fusions, base/power/control, opening hits, projectile pool, DPS profiles=",reports.size()," errors=",failures.size())
	quit(0 if failures.is_empty() else 1)

# Compare against each recipe's own starting tower. The median prevents
# a handful of unusually strong area attacks from masking a weak tier.
func _tiers(reports: Dictionary) -> void:
	var targets := [1.8,3.0,5.0]
	for depth in range(1,RECIPES.MAX_STEPS+1):
		var ratios: Array[float] = []
		for id in RECIPES.PAIRS:
			var path := RECIPES.chain(id)
			if path.size()!=depth+1 or not _status_key(id).is_empty(): continue
			var opening: float = reports[path.front()][1]
			if opening>0:
				var ratio: float = reports[id][1]/opening
				ratios.append(ratio)
				if id>=68:
					check(ratio>=targets[depth-1],"weak damage for tower %d" % id)
					var limits := preload("res://scenes/forge_resonance.gd").LIMIT
					check(limits[id]>limits[path[-2]],"fusion did not increase target count %d" % id)
		if ratios.is_empty():
			check(false,"no measurements for tier %d" % depth)
			continue
		ratios.sort()
		var mid := floori(ratios.size()*.5)
		var median := ratios[mid] if ratios.size()%2 else (ratios[mid-1]+ratios[mid])*.5
		print("PACK TIER ",depth," recipes=",ratios.size()," median=",snappedf(median,.01))
		check(median >= targets[depth-1],"weak damage for fusion tier %d" % depth)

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
	var profile: Dictionary = g.build.upgrades.profile(RECIPES.family(id),branch)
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

func _fusion_damage() -> void:
	# Round once after both multipliers. Keep the card across a real 1+1 fusion.
	_equip(1)
	rig.boosts = {"damage":50}
	check(_fire()==roundi(9*5.0*1.50),"boosted ballista damage")
	g.battle_forge.grant_card(1)
	check(g.battle_forge.fuse(rig.id,1) and rig.forge_id==16,"ballista fusion")
	check(_fire()==3*roundi(24*5.0*1.50),"boosted burst after fusion")
	rig.erase("boosts")
	check(_fire()==3*roundi(24*5.0),"unboosted burst after fusion")
	_reset()

func _sample(count: int) -> float:
	_reset()
	combat.fit_model(rig)
	# Spawn indices affect approach goals and target priorities. Start each
	# sample from the same formation and weapon bearing, even in a sweep.
	siege.spawn_index=0
	var points := [Vector2(6,0),Vector2(5.2,.25),Vector2(6.6,-.65),Vector2(6.25,1.1)]
	if rig.forge_id==62: points[3]=Vector2(8.2,.25)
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
	for i in roundi(DURATION/STEP):
		siege.elapsed += STEP
		if rig.forge_id == 1:
			siege._turrets(STEP)
			siege.arcade_volley.tick(STEP)
		elif rig.forge_id <= 3:
			siege.heavy.tick(STEP)
		else:
			combat.tick()
		# Return displaced test actors to their approach after each frame.
		for j in count: siege.enemies[j].at = AT+points[j]
	var status := _status_key(rig.forge_id)
	if not status.is_empty():
		check(siege.enemies.any(func(foe): return foe.has(status)),"%s missed group of %d" % [status,count])
	var dealt := 0
	for foe in siege.enemies:
		check(foe.hp>0,"DPS measurement capped by target health (%d targets)"%count)
		dealt += HEALTH-int(foe.hp)
	return snappedf(dealt/DURATION,.1)
