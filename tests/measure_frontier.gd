extends SceneTree
## Reproducible full round. No spawns, resource grants, warps or clock jumps.
## godot --headless --path . --script res://tests/measure_frontier.gd -- 27 active
## Use the project physics rate by default. Append --40hz for a comparison
## with earlier runs using the largest unsplit gameplay step (25 ms).
## Profiles: active (prioritizes fusable towers and area damage, uses G and axe),
## mixed (takes the first two towers/boosts available), casual (builds only),
## breaks (same draft and attacks as mixed, spends cards only in breaks after the opener),
## fortified (active with a stone perimeter), flanks (leaves an opening on each road),
## idle (negative control). Seed fixes the starter, the draft and the roads.
const MAIN = preload("res://scenes/main_mode.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const WALL_SLOTS := {"fortified":[-1,1,-3,3,-5,5], "flanks":[-3,3,-5,5]}
const BUILD_INTERVAL := {"breaks":8.0, "casual":4.2}
var g: Node3D
var mode := "active"
var run_seed := 27
var sites: Array[Vector2] = []
var next_build := 0.0
var next_action := 0.0
var move := Vector2.ZERO
var peak := 0
var near_fort := {}
var near_fire := {}
var reached_fort := 0
var reached_fire := 0
var peak_near_fort := 0
var low := 100000
var opened := 0
var uses := 0
var fusions := 0
var spent := 0
var knockouts := 0
var sections := 0
var wall_sites: Array[Vector2] = []
var next_site := Vector2.INF
var previous_hp := 0
var frames := 0
var previous_wave := 1
var arrivals := 0
var queued := 0
var damage := 0
var peak_round := 0
var peak_formations := 0
var fired_on := 0.0
var lowest_defences := 999
var late_samples := 0
var total_earned := 0
var spent_time := 0.0
var lowest_hp := 10000
var lost := 0
var first_draft := -1.0
var final_draft := -1.0
var first_iv := -1.0
var iv_shot := -1.0
var iv_type := 0
var iv_source := ""
var cursor := 0

func _initialize() -> void:
	_run.call_deferred()

func _valid_profile() -> bool:
	return mode in ["active","mixed","breaks","casual","idle"] or WALL_SLOTS.has(mode)

func _wall_slots() -> Array:
	return WALL_SLOTS.get(mode,[])

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()>0: run_seed = args[0].to_int()
	if args.size()>1: mode = args[1]
	if not _valid_profile():
		push_error("Unknown replay profile: "+mode)
		quit(2)
		return
	if args.size()>3 or (args.size()==3 and args[2]!="--40hz"):
		push_error("Expected a seed, profile and optional --40hz")
		quit(2)
		return
	var hz := 40 if args.size()==3 else Engine.physics_ticks_per_second
	var step := 1.0/hz
	seed(run_seed)
	var camera := Camera3D.new()
	root.add_child(camera)
	g = preload("res://scenes/live.gd").new()
	root.add_child(g)
	g.open(MAIN.MAP_ID,camera,false)
	g._set_play_focus(true)
	g.experience._rng.seed = run_seed
	g.arcade_horde.route_seed = run_seed
	var forge: Node = g.battle_forge
	# Replay one of the three valid openings instead of the OS entropy draw.
	forge.clear_hand()
	forge.starter_id = 1 + posmod(run_seed,3)
	forge.grant_card(forge.starter_id)
	for z in range(-12,13,4):
		for x in range(-12,13,4):
			if x or z: sites.append(Vector2(x,z))
	sites.sort_custom(func(a,b): return a.length_squared()+a.y*.4 < b.length_squared()+b.y*.4)
	var slots:=_wall_slots()
	if not slots.is_empty():
		for side in [Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]:
			for slot in slots:
				wall_sites.append(side*6+side.orthogonal()*slot)
	print("RUN seed=",run_seed," mode=",mode," starter=",forge.starter_id," hz=",hz," dt=",step)
	while g.siege.phase in ["wave","prep"] and g.now < 1810.0:
		if mode != "idle" and g.hp>0:
			while g.experience.pending:
				if not _pick():
					push_error("Could not choose from %s" % [g.experience.choices])
					quit(1)
					return
			if g.now>=next_action and g.build.wall_site.is_empty():
				_decide()
				next_action=g.now+.2
		var fire: int = g.siege.fire
		var opening: Dictionary = g.siege.opening
		var count: int = g.siege.spawn_index
		g.tick(step,move,true)
		if frames % maxi(1,roundi(hz*.1))==0: _sample_approach()
		if iv_shot<0: _follow_iv()
		if not g.build.wall_site.is_empty():
			g.build.tick_wall(step)
			if g.build.wall_site.is_empty():
				if not g.build.last_wall_id.is_empty(): sections+=1
				g.build.hide_selection()
		damage+=maxi(0,fire-g.siege.fire)
		if fire>g.siege.fire and fired_on==0.0: fired_on=g.siege.assault_time()
		frames+=1
		if g.hp<=0 and previous_hp>0: knockouts+=1
		previous_hp=g.hp
		low=mini(low,g.siege.fire)
		lowest_hp=mini(lowest_hp,g.hp)
		if g.siege.wave!=previous_wave:
			_report(opening,count)
			previous_wave=g.siege.wave
			peak=0
		peak=maxi(peak,_survivors())
		peak_formations=maxi(peak_formations,g.siege.enemies.size())
		peak_round=maxi(peak_round,peak)
		if frames%120==0: await process_frame
	_report(g.siege.opening,g.siege.spawn_index)
	var chief: bool=g.arcade_horde.warlord.summoned and g.arcade_horde.warlord.boss.is_empty()
	var alive:=_survivors()
	var actual: int=g.arcade_horde.total_kills+alive
	print("CHOICES first_draft=",snappedf(first_draft,.01)," draft_80=",snappedf(final_draft,.01),
		" first_iv=",snappedf(first_iv,.01)," tower=",iv_type," first_iv_launch=",snappedf(iv_shot,.01))
	print("CHECK scheduled=",queued," dispatched=",arrivals," accounted=",actual,
		" alive=",alive," boss_defeated=",chief," hero_xp=",total_earned," first_hit=",snappedf(fired_on,.1),
		" min_late_towers=",lowest_defences if late_samples else 0)
	if g.siege.phase=="victory":
		if absf(g.siege.assault_time()-g.arcade_horde.PRESSURE.ROUND_SECONDS)>step+.000001 or peak_formations>g.arcade_horde.PRESSURE.MAX_ENEMIES or actual!=arrivals:
			push_error("Clock, roster or population mismatch in a complete run")
			quit(1)
			return
	print("RESULT ",mode," ",run_seed," ",g.siege.phase," at=",snappedf(g.siege.assault_time(),.01)," hp=",g.siege.fire," low=",low," level=",g.experience.level," kills=",g.arcade_horde.total_kills," deaths=",knockouts," G=",uses," built=",opened," fused=",fusions," boosts=",spent," damage=",damage," min_hero=",lowest_hp," peak=",peak_round," arrivals=",arrivals," missing=",queued-arrivals," lost=",lost," walls=",sections)
	var finished: bool=g.siege.phase in ["lose","victory"]
	g.queue_free()
	camera.queue_free()
	await process_frame
	await process_frame
	quit(0 if finished else 1)

func _survivors() -> int:
	var n:=0
	for foe: Dictionary in g.siege.enemies:
		if foe.hp>0: n+=int(foe.get("units",1))
	return n

# At each radius count the fighters still alive when their formation
# first crosses it. Knockback and subsequent return never add a second visit.
func _sample_approach() -> void:
	var nearby := 0
	for foe: Dictionary in g.siege.enemies:
		if foe.hp<=0: continue
		var distance_sq: float=foe.at.length_squared()
		if distance_sq>144.0: continue
		var units: int=foe.get("units",1)
		if not near_fort.has(foe.id):
			near_fort[foe.id]=true
			reached_fort+=units
		nearby+=units
		if distance_sq<=36.0 and not near_fire.has(foe.id):
			near_fire[foe.id]=true
			reached_fire+=units
	peak_near_fort=maxi(peak_near_fort,nearby)

func _report(opening: Dictionary, cursor_index: int) -> void:
	var raid: Node = g.siege
	var chief := int(previous_wave == g.arcade_horde.PRESSURE.BOSS_WAVE and g.arcade_horde.warlord.summoned)
	var count:=0
	for i in cursor_index: count+=int(opening.queue[i].get("units",1))
	arrivals += count+chief
	queued += opening.population+int(previous_wave==g.arcade_horde.PRESSURE.BOSS_WAVE)
	var living := 0
	var durability := 0
	var intact := 0
	for row in g.build.records.values():
		if row.hp<=0 or row.type=="wall": continue
		living+=1
		intact+=row.hp
		durability+=row.max_hp
	lost=opened-living
	if previous_wave>=18:
		lowest_defences=mini(lowest_defences,living)
		late_samples+=1
	total_earned=g.experience.xp
	for level in range(1,g.experience.level):
		total_earned+=g.experience.level_cost(level)
	print("APPROACH ",previous_wave," total=",arrivals," r12=",reached_fort," r6=",reached_fire," peak12=",peak_near_fort)
	print("WAVE ",previous_wave," t=",snappedf(raid.assault_time(),.1)," fire=",raid.fire," min=",low,
		" peak=",peak," arrived=",count+chief," kills=",g.arcade_horde.total_kills," lvl=",g.experience.level,
		" hp=",g.hp," down=",knockouts," rigs=",living," lost=",lost," intact=",intact,"/",durability,
		" xp=",total_earned," hand=",g.battle_forge.cards.size()," real=",Time.get_ticks_msec()/1000)

# Level 80 unlocks stronger boosts. The first tier IV is always a fusion
# and can be completed well before that milestone.
func _follow_iv() -> void:
	if cursor>g.events.size(): cursor=0 # compact_log retained the newest entries
	for i in range(cursor,g.events.size()):
		var e: Dictionary=g.events[i]
		if e.kind=="forgeInstalled" and first_iv<0 and RECIPES.chain(e.tower).size()==4:
			first_iv=g.siege.assault_time()
			iv_type=e.tower
			iv_source=e.source
		elif e.kind=="forgeLaunch" and e.source==iv_source and e.tower==iv_type:
			iv_shot=g.siege.assault_time()
			break
	cursor=g.events.size()

func _pick() -> bool:
	var best := -INF
	var choice := -1
	var track: Node = g.experience
	if track.picked.is_empty():
		if first_draft<0: first_draft=g.siege.assault_time()
		if track.level-track.pending+1==80: final_draft=g.siege.assault_time()
	for i in track.choices.size():
		if i in track.picked: continue
		var card: Dictionary=track.choices[i]
		var score := 0.0
		if card.stat=="base":
			score=10*RECIPES.chain(card.tower).size()
			if card.tower in [7,11,15,17,27,41,47,51,52,53,54,55,56,57]: score*=.35
			if card.tower in [1,3,5,14,66,67]: score+=1
		elif card.stat!="walls":
			score=card.percent*.5
		if not wall_sites.is_empty() and card.stat=="walls" and g.arcade_horde.sections<5: score=60
		if mode in ["mixed","breaks"]: score=1 if card.stat!="walls" else 0
		if mode=="casual": score=1 if card.stat=="base" else 0
		if score>best:
			best=score
			choice=i
	return track.choose(choice)

func _decide() -> void:
	var at: Vector2=g.position_xz
	var goal := Vector2(2,2)
	var best := 20.0
	var threats := 0
	for foe in g.siege.enemies:
		if foe.hp<=0: continue
		var pos: Vector2=foe.at
		if pos.length_squared()>144: continue
		threats+=1
		var weight := pos.length()+at.distance_to(pos)*.55
		if weight<best:
			best=weight
			goal=pos
	var attack := mode!="casual" and best<20
	if mode!="casual" and threats>=3 and g.hearth_call.cast(): uses+=1
	if not wall_sites.is_empty() and g.arcade_horde.sections>0 and opened>=2 and threats==0 and g.now>=next_build:
		if _defend(): return
	var building: bool = g.now >= next_build and not g.battle_forge.cards.is_empty()
	# No tactical placements or fusions during the attack, including wave 24.
	if mode=="breaks" and opened>0 and g.arcade_horde.break_left<=0.0: building=false
	if building:
		next_site=Vector2.INF
		if _build():
			next_build=g.now+BUILD_INTERVAL.get(mode,2.2)
			return
		# Avoid retrying an illegal site every input poll.
		next_build=g.now+.65
	if not attack:
		# Patrol just inside the first ring, visiting the next clear building site.
		var angle := floorf(g.now/4.0)*PI*.5
		goal=Vector2(2,2).rotated(angle)
		if building and not next_site.is_finite():
			for site in sites:
				if at.distance_to(site)>11.9 and not _occupied(site):
					next_site=site.move_toward(Vector2.ZERO,4)
					break
		if next_site.is_finite() and at.distance_to(next_site)>1.0: goal=next_site
		elif mode=="casual": goal=Vector2(-2,2)
	var delta := goal-at
	move=delta.normalized() if delta.length()>(1.8 if attack else .7) else Vector2.ZERO
	if attack and delta.length()<3.1:
		g.yaw=-Vector2.UP.angle_to(delta)
		g.melee_held=true
	else: g.melee_held=false

func _defend() -> bool:
	# Simulate aiming at a snapped joint. Validate reach and collision now
	# and again after the real hold. No melee or other construction during it.
	var build: Node = g.build
	for point in wall_sites:
		var side := 1.0 if absf(point.x)==6 else 0.0
		var site: Dictionary = build.snap("wall",point,side)
		if g.arcade_horde.reason(site)!="": continue
		build.choose("wall")
		build.begin_wall(site)
		g.melee_held=false
		move=Vector2.ZERO
		next_build=g.now+build.wall_duration+.5
		return true
	return false

func _occupied(site: Vector2) -> bool:
	for row in g.build.nearby(site):
		if row.hp>0 and site.distance_squared_to(Vector2(row.x,row.z))<9.0: return true
	return false

func _build() -> bool:
	var forge: Node=g.battle_forge
	var at: Vector2=g.position_xz
	if mode!="casual":
		for rig in g.build.nearby(at):
			if rig.hp<=0 or not rig.has("forge_id") or at.distance_to(Vector2(rig.x,rig.z))>g.build.SERVICE_RANGE: continue
			for card in forge.cards:
				if not forge.compatible(rig,card): continue
				if card is Dictionary:
					if forge.apply_boost(rig.id,card):
						spent+=1
						return true
				elif opened>=4 and forge.fuse(rig.id,card):
					fusions+=1
					return true
	for card in forge.cards:
		if card is not int: continue
		for site in sites:
			if at.distance_to(site)>11.9 or _occupied(site): continue
			if forge.place_card(card,site)!="":
				opened+=1
				return true
		break
	return false
