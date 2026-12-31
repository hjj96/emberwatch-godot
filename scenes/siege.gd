extends Node3D
const FORGE_BALANCE = preload("res://scenes/forge_balance.gd")
## Main-mode siege. Wave planning and rewards belong to ArcadeHorde.
const LANG = preload("res://scenes/language.gd")
const MOVE_SPEED_SCALE := preload("res://scenes/main_mode.gd").MOVE_SPEED_SCALE
const TideLocomotion = preload("res://scenes/orc_tide_locomotion.gd")
const OrcPerformance = preload("res://scenes/orc_performance.gd")
const OrcStance = preload("res://scenes/orc_stance.gd")
const EnemyFall = preload("res://scenes/enemy_fall.gd")
const Departure = preload("res://scenes/enemy_departure.gd")
const Reach = preload("res://scenes/enemy_reach.gd")
const Strike = preload("res://scenes/structure_strike.gd")
const EnemyMelee = preload("res://scenes/enemy_melee.gd")
const DamageType = preload("res://scenes/damage_type.gd")
const ForgeMotion = preload("res://scenes/forge_motion.gd")
const BestiaryActor = preload("res://scenes/bestiary/bestiary_actor.gd")
const ThreatRoster = preload("res://scenes/bestiary/threat_roster.gd")
const RALLY = preload("res://scenes/bestiary/rally.gd")
var ranged := preload("res://scenes/bestiary/ranged.gd").new()
var boss_combat := preload("res://scenes/bestiary/boss_combat.gd").new()
const RunicGuardian = preload("res://scenes/runic_guardian.gd")
const SkeletonRig = preload("res://scenes/skeleton_rig.gd")
const OrcHitActing = preload("res://scenes/orc_hit_acting.gd")
const LegacyGaze = preload("res://scenes/legacy_gaze.gd")
const WoodlandMotion = preload("res://scenes/woodland_motion.gd")
var tide_fx: Node3D
var arcade_volley: Node3D
const REFERENCE := "res://data/normal-campaign.json"
const DAMAGE_UNITS := 400 * 100
const PANEL_RATE := 245
const PLATFORM = preload("res://scenes/forge_platform.gd")
const BOLT_LIFT := 1.49 * PLATFORM.FIELD_SCALE + PLATFORM.HEIGHT
const MOTION_PARTS := ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]
var g: Node3D
var db: Dictionary
var campaign: Dictionary
var opening: Dictionary
var wave := 1
var departure_delay := 0.0
var held_spawns := 0.0
var active_portals := {}
var damage_rates: Dictionary[String, Vector2i] = {}
var damage_remainders := {}
var last_clear := {}
var latest_breach := {}
var opening_contacts := 0
var cast := {}
const Infantry = preload("res://scenes/infantry.gd")
var formations: Node3D
var rank_cells: Dictionary[Vector2i,float]={}
var horde_render: Node3D
var horde_kernel: RefCounted
var _prepared_wave:=-1
var _prepared_count:=0
var horde_terrain: PackedFloat64Array
const HORDE_EXTENSION := "res://native/bin/ember_horde.gdextension"
var phase := "prep"
var elapsed := 0.0
var fire := 300
var spawn_index := 0
var kills := 0
var enemies: Array = []
var last_axe_impacts: Array[Dictionary] = []
var paths := AStarGrid2D.new()
var nav_ready := false
const CROWD_CELL := 2.4
const NO_PEERS := []
const CrowdSpawn = preload("res://scenes/crowd_spawn.gd")
const CrowdMotion = preload("res://scenes/crowd_motion.gd")
enum StepMode { FREE, MARCH, BRACE, RECOIL }
var motion: RefCounted=CrowdMotion.new()
var planning_steps:=false
var _view_space: Transform3D
var _detail_edge := Vector2.ZERO
var _detail_scale2 := 1.0
var crowd := {}
var raid_leads := {}
var raid_path_budget := 3
var heavy: Node3D
var traps: Node
var roller: Node3D
var throwers: Node3D
var hexes: Node3D
var rifts: Node3D
var archers: Node3D
var enemy_fx := preload("res://scenes/enemy_shot_fx.gd").new()
var heavy_attacks: Node3D

func setup(live: Node3D) -> void:
	g=live
	arcade_volley=preload("res://scenes/arcade_volley.gd").new()
	add_child(arcade_volley)
	arcade_volley.setup(g,self)
	db=JSON.parse_string(FileAccess.get_file_as_string(REFERENCE))
	# db belongs to this session. Native and script motion read the same speed.
	for stats: Dictionary in db.stats.values(): stats.speed*=.5*MOVE_SPEED_SCALE
	db.stats.guardian=db.stats.champion.duplicate()
	db.stats.guardian.merge({"hp":RunicGuardian.HP,"damage":14,"radius":.60,"speed":RunicGuardian.SPEED*MOVE_SPEED_SCALE,"interval":1.95,"reach":.84},true)
	campaign=db.maps[g.map_id]
	heavy=preload("res://scenes/heavy_rigs.gd").new()
	add_child(heavy)
	heavy.setup(self,g)
	traps=preload("res://scenes/floor_traps.gd").new()
	add_child(traps)
	traps.setup(self,g)
	roller=preload("res://scenes/rolling_boulder.gd").new()
	add_child(roller)
	roller.setup(self,g)
	throwers=preload("res://scenes/orc_throwers.gd").new()
	add_child(throwers)
	throwers.setup(g,self)
	hexes=preload("res://scenes/mage_cast.gd").new()
	add_child(hexes)
	hexes.setup(g,self)
	rifts=preload("res://scenes/siege_rifts.gd").new()
	add_child(rifts)
	rifts.setup(self,g)
	archers=preload("res://scenes/orc_archers.gd").new()
	add_child(archers)
	archers.setup(g,self)
	add_child(ranged)
	ranged.battle = self
	heavy_attacks=preload("res://scenes/enemy_heavy_attacks.gd").new()
	add_child(heavy_attacks)
	heavy_attacks.setup(g,self)
	var stash: Node3D=load("res://assets/enemy-cast.glb").instantiate()
	add_child(stash)
	stash.hide()
	if DisplayServer.get_name()!="headless":
		preload("res://scenes/frontier_finish.gd").apply(stash)
	for node in stash.find_children("Foe_*","Node3D",true,false):
		var key:=String(node.name).trim_prefix("Foe_")
		LegacyGaze.mount_glow(node,key)
		if key==SkeletonRig.KEY: SkeletonRig.prepare(node)
		else: EnemyMelee.fit_grip(node,key)
		cast[key]=node
	if not ClassDB.class_exists("EmberCrowd") and FileAccess.file_exists(HORDE_EXTENSION):
		GDExtensionManager.load_extension(HORDE_EXTENSION)
	if ClassDB.class_exists("EmberCrowd") and not OS.get_cmdline_user_args().has("--script-horde"):
		horde_kernel=ClassDB.instantiate("EmberCrowd")
		# Older local DLLs do not know the per-model spacing contract.
		if not ClassDB.class_exists("EmberMotion"): horde_kernel=null
	if horde_kernel:
		motion=ClassDB.instantiate("EmberMotion")
		horde_terrain=PackedFloat64Array(g.data.ground)
		if DisplayServer.get_name()!="headless" and not Engine.is_editor_hint() and not OS.get_cmdline_user_args().has("--default-cpu"):
			horde_kernel.prefer_game_cores()
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--individual-meshes"):
		horde_render=preload("res://scenes/horde_render.gd").new()
		horde_render.accelerated=horde_kernel!=null
		add_child(horde_render)
		for key: String in cast:
			if key.begins_with("_runner_orc_") or key in ["_champion_orc__","_brute_spider__","_flyer_bat__","forest_skeleton_orc___"]:
				horde_render.prepare(cast[key],stash,_motion_parts(cast[key]))

	if DisplayServer.get_name()!="headless":
		formations=preload("res://scenes/formation_visuals.gd").new()
		add_child(formations)
		formations.setup(self)

# Combine the perimeter ratio (/400) and threat percentage before rounding.
# Keep rates until the last projectile or poison tick from a dead caster.
func incoming_damage(source: String, victim: String, amount: int, exposed := false) -> int:
	if not damage_rates.has(source) or amount<=0: return amount
	var rates := damage_rates[source]
	var ratio := rates.y if victim.begins_with("building:") else rates.x
	if exposed: ratio=ratio*400/PANEL_RATE
	var units:=int(damage_remainders.get(victim,0))+amount*ratio
	damage_remainders[victim]=units%DAMAGE_UNITS
	return units/DAMAGE_UNITS

func _exit_tree() -> void:
	# Consume ResourceLoader tickets even if the player leaves mid-spawn.
	if horde_render: BestiaryActor.finish_pending()

func assault_time() -> float:
	return elapsed-held_spawns

func begin() -> bool:
	if phase!="prep": return false
	# Guarded treasure and other static props are registered after Siege.setup.
	if horde_kernel: horde_kernel.index_world(g.buckets)
	phase="wave"
	archers.reset()
	ranged.reset()
	heavy_attacks.reset()
	traps.reset()
	roller.prepare()
	throwers.reset()
	hexes.reset()
	elapsed=(wave-1)*g.arcade_horde.PRESSURE.STAGE_SECONDS
	g.arcade_horde.reset_forecast()
	held_spawns=0.0
	departure_delay=0.0
	spawn_index=0
	kills=0
	active_portals.clear()
	rank_cells.clear()
	damage_rates.clear()
	damage_remainders.clear()
	rifts.reset()
	latest_breach.clear()
	opening_contacts=0
	opening=g.arcade_horde.plan(wave)
	if opening.has("packets") and DisplayServer.get_name()!="headless":
		tide_fx=preload("res://scenes/orc_tide_fx.gd").new()
		add_child(tide_fx)
		tide_fx.setup()
	for row in g.build.records.values():
		row.erase("last_shot")
		row.erase("eclipse_until")
		row.erase("boss_reload_lag")
		row.erase("boss_reload_shot")
		row.erase("aim_again")
		row.erase("heavy_tracking")
		row.erase("bolt_tracking")
		row.erase("forge_probe")
	for portal in opening.routes: _open_portal(portal)
	rifts.tick()
	g.events.append({"kind":"waveOpen","wave":wave})
	g._say(LANG.t("Орки выходят из леса"))
	return true

func _open_portal(index: int) -> void:
	if active_portals.has(index): return
	active_portals[index]=true
	g.events.append({"kind":"portalOpen","portal":String(g.data.meta.portals[index].id),"wave":wave})

func _clear_raid_fx() -> void:
	if is_instance_valid(g.melee_fx): g.melee_fx.swings.clear()
	ranged.reset()
	archers.reset()
	heavy_attacks.reset()
	if g.battle_forge: g.battle_forge.combat.reset()
	arcade_volley.reset()
	if not is_instance_valid(tide_fx): return
	tide_fx.hide()
	tide_fx.queue_free()
	tide_fx=null

func _cleared() -> void:
	# A lab-only rehearsal may be interrupted by a kill or "clear test actors".
	# Its empty queue is not an earned wave and must not grant rewards.
	if is_instance_valid(g.engineering) and g.engineering.breach:
		g.engineering.breach.intercept_empty_wave()

func _point(row: Dictionary) -> Vector2:
	return Vector2(row.x,row.z)

func _yaw(forward: Vector2) -> float:
	return -atan2(forward.x,-forward.y)

func _world(at: Vector2, height: float) -> Vector3:
	return Vector3(at.x,g.ground(at)+height,at.y)

func _static_at(at: Vector2, pad: float) -> bool:
	var key := Vector2i(floori(at.x/5.0),floori(at.y/5.0))
	for shape: Array in g.buckets.get(key,[]):
		if absf(at.x-float(shape[0]))>float(shape[4])+pad and shape[0]==shape[2]: continue
		if absf(at.y-float(shape[1]))>float(shape[4])+pad and shape[1]==shape[3]: continue
		var id: String = "" if shape[6]==null else str(shape[6])
		if id!="" and int(g.resources[id].hp)<=0: continue
		if g._gap(at,shape)<float(shape[4])+pad: return true
	return false

func _make_navigation() -> void:
	if nav_ready: return
	nav_ready=true
	var half := ceili(float(g.data.meta.limit)/1.4)
	paths.region=Rect2i(-half,-half,half*2+1,half*2+1)
	paths.cell_size=Vector2.ONE*1.4
	paths.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	paths.update()
	if horde_kernel and phase=="wave":
		var candidates: PackedVector2Array=horde_kernel.nav_candidates(half,1.4,.48)
		for tile in candidates:
			if _static_at(tile*1.4,.48): paths.set_point_solid(Vector2i(tile),true)
		return
	for y in range(-half,half+1):
		for x in range(-half,half+1):
			var cell := Vector2i(x,y)
			if _static_at(Vector2(cell)*1.4,.48): paths.set_point_solid(cell,true)

func _free_cell(at: Vector2) -> Vector2i:
	var cell := Vector2i((at/1.4).round())
	var best := INF
	var choice := cell
	for y in range(-3,4):
		for x in range(-3,4):
			var check := cell+Vector2i(x,y)
			if not paths.region.has_point(check) or paths.is_point_solid(check): continue
			var distance := (Vector2(check)*1.4).distance_squared_to(at)
			if distance<best:
				best=distance
				choice=check
	return choice

func _route(from: Vector2, goal: Vector2) -> PackedVector2Array:
	_make_navigation()
	var a := _free_cell(from)
	var b := _free_cell(goal)
	if not paths.region.has_point(a) or not paths.region.has_point(b): return PackedVector2Array()
	return paths.get_point_path(a,b)

# The shared grid is sized for ordinary orcs. Widen only the local probe
# area for a heavy actor, including the first waypoint where it can be
# touching a tree. Restore the exact previous grid before any actor moves.
func _march_route(foe: Dictionary) -> PackedVector2Array:
	var radius := float(foe.stats.radius)
	if radius<=.48: return _route(foe.at,foe.goal)
	_make_navigation()
	var start: Vector2=foe.at
	var center := Vector2i((start/paths.cell_size).round())
	var changed: Array[Vector2i]=[]
	for y in range(-4,5):
		for x in range(-4,5):
			var cell := center+Vector2i(x,y)
			if not paths.region.has_point(cell) or paths.is_point_solid(cell): continue
			var point := Vector2(cell)*paths.cell_size
			if _static_at(point,radius+.10):
				paths.set_point_solid(cell,true)
				changed.append(cell)
	var route := _route(start,foe.goal)
	for cell in changed: paths.set_point_solid(cell,false)
	return route

func _motion_parts(model: Node3D) -> Dictionary:
	var parts := {}
	for name in MOTION_PARTS:
		var part: Node3D=model.find_child(name+"*",true,false)
		if part: parts[name]=[part,part.position,part.rotation]
	if parts.has_all(["BodyPivot","HeadPivot"]):
		for name in ["EyeL","EyeR"]:
			var eye: Node3D=parts.HeadPivot[0].find_child(name+"*",true,false)
			if eye: parts[name]=[eye,eye.position,eye.rotation]
	for side in ["left","right"]:
		var membrane: Node3D=model.find_child("Bat "+side+" membrane and fingers*",true,false)
		if membrane:
			var pivot: Node3D=membrane.get_parent().get_parent()
			if pivot==model or not pivot.get_parent() is Node3D: continue
			var mount: Node3D=pivot.get_parent()
			mount.position.y=0.0
			parts["WingL" if side=="left" else "WingR"]=[pivot,pivot.position,pivot.rotation]
	var leg_index := 0
	for leg in model.find_children("Floating lower spider leg*","Node3D",true,false):
		var joint: Node3D=leg.get_parent().get_parent()
		if joint==model: continue
		parts["Leg%d"%leg_index]=[joint,joint.position,joint.rotation]
		leg_index+=1
	LegacyGaze.bind(parts,model)
	if model.has_meta(&"articulated_skeleton"): SkeletonRig.render_joints(model,parts)
	return parts

# Return false only for a temporarily occupied entrance. Keep that
# dispatch queued rather than pushing a new body into the front rank.
func _spawn(entry: Dictionary) -> bool:
	# Long approaches can outlast a wave. Never duplicate a living named boss.
	if String(entry.get("bestiary", "")).begins_with("B"):
		for active in enemies:
			if active.hp > 0 and active.get("bestiary", "") == entry.bestiary:
				entry = ThreatRoster.reinforcement(entry)
				break
	var portal := int(entry.portal)
	var p: Dictionary=g.data.meta.portals[portal]
	var origin := _point(p)
	var to_center := origin.normalized()
	var across := Vector2(-to_center.y,to_center.x)
	var rank := int(entry.get("rank",spawn_index))
	var spread := float((spawn_index%5)-2)*.68
	var depth := 0.0
	if entry.get("march",false):
		spread=float(rank%7-3)*.84+sin(float(rank)*1.72)*.18
		depth=float(floori(float(rank)/7.0)%3)*.80+cos(float(rank)*1.3)*.17
	var spawn := origin+across*spread+to_center*depth
	if entry.has("x"): spawn=Vector2(entry.x,entry.z)
	var goal := to_center*1.65+across*spread*.52
	var forest: Dictionary={}
	if entry.has("raid_pack"):
		spread=float(entry.raid_lane)
		spawn=origin+across*spread+to_center*float(entry.raid_depth)
		for tries in range(8):
			if not _static_at(spawn,.47): break
			spawn-=to_center*.42
		if is_instance_valid(g.raid_forest):
			forest=g.raid_forest.departure(entry)
			if forest.is_empty() and entry.has("gate"): return true
			if not forest.is_empty():
				if forest.has("gate"): entry.gate=forest.gate
				spawn=forest.start
				# Start packs in loose shoulders, not a row along one nav point.
				var bias:=clampf(float(entry.raid_lane),-2.2,2.2)*.61
				var end: Vector2=forest.neck
				var inward:=spawn.direction_to(end)
				var shoulder:=spawn+Vector2(-inward.y,inward.x)*bias
				if g.raid_forest._link(shoulder,end,.52): spawn=shoulder
				to_center=spawn.normalized()
				across=Vector2(-to_center.y,to_center.x)
		goal=to_center*2.9+across*(spread*.94+float(entry.raid_hook))
		if wave==1: goal=to_center*3.1+across*spread*.30
		elif entry.get("threat",0)==6 or entry.get("warlord",false): goal=to_center*2.9
	var skin := String(entry.get("bestiary", ""))
	var family := String(entry.type)
	var palettes := ["Moss","Crest","Slate","Ash","RedAsh","CreamCrest"]
	var model_key: String = "_runner_orc__"+palettes[rank%palettes.size()]
	match family:
		"brute": model_key="_brute_spider__"
		"champion": model_key="_champion_orc__"
		"flyer": model_key="_flyer_bat__"
	if entry.get("bone",false):
		model_key=SkeletonRig.KEY
		family="bone"
	elif entry.get("mage",false):
		model_key="_runner_orc_mage_Slate" if entry.get("palette","")=="Slate" else "_runner_orc_mage_CreamCrest"
		family="mage"
	var stats: Dictionary
	if not skin.is_empty():
		stats = ThreatRoster.UNITS[skin].duplicate()
		stats.speed*=MOVE_SPEED_SCALE
		family = stats.type
		# Keep the collision core within the widest passable lane, even for
		# large wings, multi-headed enemies and siege machines.
		if not skin.begins_with("B"):
			stats.radius=clampf(float(stats.radius)*float(stats.scale),.29,.82)
	else:
		stats=db.stats.get(family,db.stats.runner).duplicate()
	if entry.get("palette") is String and family in ["orc","runner"]:
		var match_skin: String="_runner_orc__"+entry.palette
		if cast.has(match_skin): model_key=match_skin
	if entry.get("thrower",false):
		var thrower_skin: String="_runner_orc_thrower_"+str(entry.palette)
		model_key=thrower_skin if cast.has(thrower_skin) else "_runner_orc_thrower_CreamCrest"
	if entry.get("archer",false): model_key="_runner_orc__Crest"
	var guardian := family=="guardian"
	var warlord: bool=entry.get("warlord",false)
	if warlord:
		if entry.get("arcade_elite",false): stats.radius*=BestiaryActor.BOSS_SCALE
		stats.damage=42 if entry.get("arcade_elite",false) else 25
		stats.interval=1.8
	var src: Node3D=cast.get(model_key)
	if skin.is_empty() and not guardian and not is_instance_valid(src):
		push_error("Missing native siege model: "+model_key)
		return true
	var parts := {}
	var model: Node3D
	if not skin.is_empty(): model=BestiaryActor.new(skin,spawn_index)
	elif guardian: model=RunicGuardian.new()
	else: model=horde_render.spawn(src,parts) if horde_render else src.duplicate(0)
	if skin.is_empty(): model.scale*=ThreatRoster.FIELD_SCALE
	add_child(model)
	model.position=_world(spawn,0)
	model.rotation.y=_yaw(spawn.direction_to(forest.get("neck",goal)))
	if skin.is_empty() and parts.is_empty() and not guardian: parts=_motion_parts(model)
	if guardian: LegacyGaze.bind(parts,model,true)
	var foe := {"id":"w%d-foe-%d"%[wave,spawn_index+1],"at":spawn,"goal":goal,
		"hp":int(entry.hp) if entry.has("hp") else ThreatRoster.health(entry),
		"type":family if not skin.is_empty() else entry.type,"threat":ThreatRoster.level(entry),
		"family":family,"warlord":warlord,"carries_bow":skin.is_empty() and not guardian and model_key.ends_with("__Crest"),"thrower":entry.get("thrower",false),"shard":entry.get("shard",false),"stats":stats,"node":model,"parts":parts,"strike":-1.0,"next":0.0,
		"march_id":spawn_index,"stride":float(spawn_index)*.173,"lift":2.5 if family=="flyer" else 0.0,"dive":-9.0,
		"hex_end":-1.0,"hex_next":0.0,"hex_target":{},
		"route":PackedVector2Array(),"point":0,"stuck":0.0,"replan":0.0,"stun":0.0,"push":Vector2.ZERO}
	if family=="bone" and parts.has("Chest"): foe.skeleton_rig=SkeletonRig.new(model,parts)
	if not skin.is_empty():
		foe.bestiary = skin
		foe.hit_height=model.hit_height
		# Skinned actors use their own animation player, but the same ground
		# steering as the old orcs. Keep casters, bosses and skills scripted.
		if horde_kernel and family in ["orc","runner","champion"] and not model.skill and not foe.thrower:
			foe.native_march=true
	elif family=="flyer":
		# The bat mesh is centred on its root. Its lift already includes
		# the height of the body, unlike ground rigs pivoted at their feet.
		foe.hit_height=0.0
	elif foe.carries_bow:
		foe.threat = 3
		# An unstyled manual spawn may inherit the archer model from its slot.
		if not entry.has("hp"): foe.hp=ThreatRoster.health({"type":"runner","archer":true})
	stats.hp=foe.hp
	if entry.get("haste",false):
		foe.stats.speed*=g.arcade_horde.PRESSURE.EVENTS.HASTE
	if entry.get("archer",false): foe.archer = true
	if entry.get("arcade_elite",false):
		foe.id="warlord-boss"
		foe.arcade_elite=true
		foe.max_hp=foe.hp
	if entry.has("lab_tag"):
		foe.lab=true
		foe.id="lab-%d"%int(entry.lab_tag)
		foe.march_id=1000000+int(entry.lab_tag)
		foe.stride=fposmod(int(entry.lab_tag)*2.399963,TAU)
	if skin.is_empty() and model_key in ["_runner_orc__Slate","_runner_orc__RedAsh"]:
		foe.short_blade=true
	if model_key=="_runner_orc_thrower_CreamCrest": foe.shoulder_throw=true
	if model_key=="_runner_orc_mage_Slate": foe.sweep_staff=true
	if entry.has("raid_pack"):
		foe.raid=entry.duplicate()
		if entry.has("reward") and not foe.get("arcade_elite",false): foe.reward=entry.reward
		foe.raid_base_pace=entry.raid_pace
		if entry.has("approach_seconds") and not warlord:
			# Bring each front together just outside the firing line. The
			# longer diagonal roads need a faster march than the axes do.
			var road:=spawn.distance_to(forest.neck)+Vector2(forest.neck).length()-17.0 if not forest.is_empty() else spawn.length()-17.0
			# The approach overrides walking speed. Scale its target and cap
			# too, or a longer route would cancel the slower walk.
			var speed:=road/float(entry.approach_seconds)*MOVE_SPEED_SCALE
			# March in formation outside the fort. Haste comes into play
			# as normal movement resumes, like other combat speed bonuses.
			if wave>=3: foe.approach_pace=minf(speed,5.4*MOVE_SPEED_SCALE)/float(stats.speed)
			else: foe.approach_pace=clampf(speed/float(stats.speed),.95,2.85)
		foe.raid_link=family!="flyer"
		foe.raid_axis=to_center
		if not forest.is_empty() and family!="flyer":
			foe.route=forest.path
			foe.forest_edge=(forest.leave as Vector2).dot(to_center)
		foe.stride=fposmod(float(spawn_index)*2.399963,TAU)
		if skin.is_empty() and family in ["orc","runner"] and not foe.thrower:
			var scale_step := .9+.18*(.5+.5*sin(float(entry.raid_slot)*1.71+float(entry.raid_pack)))
			model.scale*=Vector3(scale_step,scale_step,scale_step)
	foe.body_radius=maxf(.34 if not skin.is_empty() else .44,float(stats.radius)+.045)
	if warlord:
		var elite: bool=foe.get("arcade_elite",false)
		if elite:
			model.scale*=1.38*BestiaryActor.BOSS_SCALE
			foe.hit_height=model.scale.y*.96
		else:
			model.scale*=1.18
			foe.body_radius=maxf(.82,foe.body_radius)
		if DisplayServer.get_name()!="headless":
			var title:=Label3D.new()
			title.text=LANG.t("Вождь Орды") if elite else LANG.t("Вождь подкрепления")
			title.font_size=42
			title.outline_size=8
			title.pixel_size=.0096 if elite else .007
			title.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			title.modulate=Color("#ffd17a")
			model.add_child(title)
			title.position=Vector3.UP*(2.84 if elite else 2.52)
	stats.radius*=ThreatRoster.FIELD_SCALE
	foe.body_radius*=ThreatRoster.FIELD_SCALE
	Reach.bind(foe)
	foe.silhouette_radius=_silhouette_radius(foe)
	foe.crowd_radius=foe.silhouette_radius*Infantry.MARCH_SPACING
	if entry.has("raid_pack") or entry.get("lab_scatter",false):
		spawn=CrowdSpawn.place(g,foe,forest)
		if not spawn.is_finite():
			model.free()
			return false
	foe.march_axis=spawn.direction_to(goal)
	foe.probe_at=elapsed+.013*(spawn_index%17)
	var slot:=int(entry.get("raid_slot",rank%5))
	var variation:=fposmod((spawn_index+1)*.61803398875,1.0)-.5
	foe.march_lane=clampf((2-slot)*1.48+variation*1.35,-3.6,3.6)
	if foe.threat==6 or warlord: foe.march_lane=0.0
	if skin.is_empty() and horde_kernel and family in ["runner","orc","champion","bone","brute"] and not foe.thrower:
		var gait: RefCounted=ClassDB.instantiate("EmberGait")
		var tag:=OrcPerformance.role(foe)
		var habit: Vector4=OrcPerformance.HABITS[posmod(int(foe.march_id)*29,OrcPerformance.HABITS.size())]
		if gait.setup(LegacyGaze.gait_view(foe),horde_terrain,int(g.data.meta.limit),OrcPerformance.PROFILES[tag],OrcPerformance.WEIGHT[tag],habit):
			foe.native_gait=gait
	if entry.get("units",1)>1:
		foe.squad=Infantry.new()
		foe.squad.deploy(self,foe,entry.units)
	foe.max_hp = foe.hp
	if entry.has("plate"):
		g.arcade_horde.PRESSURE.EVENTS.equip(foe,entry.plate*entry.get("units",1),DamageType.crown(foe))
	var perimeter := entry.has("gate") and is_instance_valid(g.raid_forest)
	var rates := Vector2i(112,PANEL_RATE) if perimeter else Vector2i(400,400)
	damage_rates[foe.id] = rates * int(ThreatRoster.DAMAGE_PERCENT[foe.threat - 1])
	if foe.has("squad"): foe.full_rates=damage_rates[foe.id]
	enemies.append(foe)
	if foe.get("lab",false): return true
	_open_portal(portal)
	var gate:=int(forest.get("gate",entry.get("gate",portal)))
	if perimeter and gate%4!=portal: gate=portal
	rifts.first_arrival(gate,elapsed,spawn)
	g.events.append({"kind":"spawn","portal":p.id,"id":foe.id,"type":foe.type,"family":family,"hp":foe.hp,"wave":wave,"at":spawn,
		"bestiary":skin,"threat":foe.threat,"units":foe.get("units",1),
		"gate":gate,"packet":entry.get("raid_pack",-1),"formation":entry.get("raid_style",""),"time":elapsed,
		"forest":not forest.is_empty()})
	if not forest.is_empty() and int(entry.raid_slot)==0:
		g.events.append({"kind":"forestPacket","route":p.id,"start":spawn,"exit":forest.leave,
			"packet":entry.raid_pack,"time":elapsed})
		if is_instance_valid(tide_fx):
			var color:=Color.from_string(str(p.color),Color("#cba87c")).lerp(Color("#e1b478"),.62)
			tide_fx.pulse(_world(spawn,.18),color,.74,false)
	return true

const NO_PANEL := {}

func _near_panel(foe: Dictionary, toward: Vector2) -> Dictionary:
	var at: Vector2=foe.at
	if g.build.records.is_empty(): return NO_PANEL
	var span: float=foe.panel_span
	var nearby: Array
	if span+1.4<=g.build.QUERY_PAD:
		nearby=g.build.nearby(at)
	else:
		nearby=g.build.along(at,at+toward*(span+Reach.STEP))
	if nearby.is_empty(): return NO_PANEL
	var next:=at+toward*(span+Reach.STEP)
	var limit:=(span+1.4)*(span+1.4)
	var best := INF
	var panel := {}
	for row: Dictionary in nearby:
		if int(row.hp)<=0 or _point(row).distance_squared_to(at)>limit: continue
		if g.build.is_passable(row) or row.type=="parapet" or row.has("mount") or (g.build.storeys.KITS.has(row.type) and row.bottom>g.ground(at)+.6): continue
		var shape: Array=g.build.shape(row)
		var a := Vector2(shape[0],shape[1])
		var b := Vector2(shape[2],shape[3])
		var face:=Reach.foot(shape,at)
		var radius:=float(shape[4])
		var gap:=at.distance_to(face)-radius
		if gap>Reach.edge(foe,shape)+Reach.STEP: continue
		if (face-at).dot(toward)<0.: continue
		if g.build._gap_line(at,next,a,b)>radius+float(foe.stats.radius)+.05: continue
		# Prefer the near face. A wide swing across two wall sections
		# must not select the tower standing behind them.
		var score:=gap+.12*absf((face-at).cross(toward))
		if score>=best: continue
		best=score
		panel=row
	return panel

func _collapse_model(row: Dictionary) -> void:
	var model: Node3D=row.node
	if g.arcade_horde.defense.collapse(row): return
	if DisplayServer.get_name()=="headless":
		model.hide()
		return
	var fall := create_tween().set_parallel(true)
	fall.tween_property(model,"position:y",model.position.y-.75,.31).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(model,"rotation:z",model.rotation.z+.36,.30)
	fall.chain().tween_callback(model.hide)

func _structure_hit(row: Dictionary, foe: Dictionary, spell := 0) -> void:
	if row.hp<=0: return
	var raw:=spell if spell>0 else int(foe.stats.damage)
	if foe.get("threat",0)==6:
		if not boss_combat.disrupted(foe,elapsed): raw=roundi(raw*boss_combat.SIEGE)
	elif spell<=0 and foe.has("bestiary"):
		raw=roundi(raw*float(foe.stats.get("siege",1.0)))
	if spell<=0 and elapsed<float(foe.get("embers_until",0.0)): raw=roundi(raw*1.30)
	# An exposed gun takes the full melee blow. Stone panels retain
	# their siege resistance. Ranged chips and boss spells are unchanged.
	var exposed: bool=spell<=0 and foe.has("raid") and foe.raid.has("gate") and g.arcade_horde.ARTILLERY.has(row.type)
	# Contact renews the reservation even if the gun is now silent.
	if spell<=0 and foe.has("raid") and foe.get("siege_target","")==row.id:
		g.arcade_horde.targets.fired(foe,row.id)
	row.hp=maxi(0,int(row.hp)-incoming_damage(foe.id,"building:"+str(row.id),raw,exposed))
	if g.battle_forge: g.battle_forge.combat.resonance.structure_hits += 1
	g.events.append({"kind":"raidHit","target":row.id,"source":foe.id,"hp":row.hp,"type":row.type,"at":_point(row)})
	if row.hp==0:
		var breach: String=g.arcade_horde.record.breach(row,g.now)
		g.events.append({"kind":"breach","target":row.id,"type":row.type,"at":_point(row)})
		g.arcade_horde.defense.breach(row,g.now)
		_destroy_structure(row)
		g._say(breach)
	else:
		g.arcade_horde.defense.sync_stones(row,true)
		if row.type in g.arcade_horde.ARTILLERY:
			g.arcade_horde.defense.struck(row.id)
		g._chips(_point(row),"stone")

func dismantle(row: Dictionary) -> bool:
	if g.hp<=0 or phase not in ["prep","wave"] or get_tree().paused: return false
	if not is_same(g.build.records.get(row.get("id","")),row): return false
	if row.hp<=0 or not g.arcade_horde.STRUCTURES.has(row.type): return false
	var recover: bool = g.build.is_barrier(row.type) and row.get("spent_section",false)
	row.hp=0
	if recover: g.arcade_horde.grant_sections(1)
	g.events.append({"kind":"dismantled","target":row.id,"sections":int(recover),"at":_point(row)})
	_destroy_structure(row)
	g._say(LANG.t("Секция возвращена в запас") if recover else LANG.t("Разобрано · %s") % g.battle_forge._rig_name(row))
	return true

func _destroy_structure(row: Dictionary) -> void:
	if row.node.is_in_group(&"emberwatch_towers"): row.node.remove_from_group(&"emberwatch_towers")
	_collapse_model(row)
	g.arcade_horde.retire(row.id)
	g.build.last_grid=""
	if is_instance_valid(tide_fx):
		tide_fx.pulse(_world(_point(row),.56),Color("#ffb76d"),1.2,true)
		tide_fx.pulse(_world(_point(row),.12),Color("#e79a57"),.84,true)
	if g.build.storeys.KITS.has(row.type):
		g.build.storeys.collapse()
		for rail in g.build.records.values():
			if not rail.has("rail_deck") or rail.hp<=0: continue
			if g.build.records[rail.rail_deck].hp<=0:
				rail.hp=0
				_collapse_model(rail)
	if g.build.is_panel(row.type):
		latest_breach={"id":row.id,"at":_point(row),"time":g.now,"yaw":row.yaw}
		# Retire pre-breach detours only at this front; the usual collision
		# check still guards surviving panels and any newly placed walls.
		for nearby in enemies:
			if nearby.family=="flyer" or nearby.at.distance_squared_to(latest_breach.at)>28.0: continue
			if nearby.has("siege_target"): g.arcade_horde.targets.release(nearby)
			nearby.erase("arcade_detour")
			nearby.erase("wall_probe")
			nearby.probe_at=0.0
			if nearby.has("attackers"): nearby.choose_at=g.now+.75
			nearby.route=PackedVector2Array()
			nearby.point=0
			nearby.stuck=0.0
			nearby.replan=elapsed+.24
	g._chips(_point(row),"stone")

func _move(foe: Dictionary, want: Vector2) -> bool:
	var at: Vector2=foe.at
	var radius: float=foe.stats.radius
	if not g._blocked(at,want,0.0,radius):
		foe.at=want
		return true
	var x := Vector2(want.x,at.y)
	var z := Vector2(at.x,want.y)
	if x.distance_squared_to(at)>.00001 and not g._blocked(at,x,0.0,radius):
		foe.at=x
		return true
	if z.distance_squared_to(at)>.00001 and not g._blocked(at,z,0.0,radius):
		foe.at=z
		return true
	return false

# A hunting bat telegraphs on the spot, dives at a committed courtyard point,
# and pulls away before returning to the hearth route.
const BAT_TELEGRAPH := .55
const BAT_SWEEP := .36
const BAT_CLIMB := .64

func _start_bat_hunt(foe: Dictionary) -> bool:
	if g.hp<=0 or g.now<g.recover_at or g.air>.48 or elapsed<float(foe.next): return false
	var from: Vector2=foe.at
	var mark: Vector2=g.position_xz
	var distance:=from.distance_to(mark)
	if distance<1.6 or distance>5.0 or float(foe.lift)<1.9: return false
	if not projectile_clear(_world(from,float(foe.lift)),_world(mark,g.MAIN.HERO_TORSO),""): return false
	for other in enemies:
		if other.hp>0 and other.has("bat_hunt") and not other.bat_hunt.done: return false
	var aim:=from.direction_to(mark)
	foe.bat_hunt={"start":elapsed,"contact":elapsed+BAT_TELEGRAPH+BAT_SWEEP,
		"from":from,"aim":aim,"mark":mark,"height":float(foe.lift),"done":false}
	_trace_swing(foe,foe.bat_hunt,"bat_hunt")
	foe.next=elapsed+float(foe.stats.interval)+1.2
	g.events.append({"kind":"batHuntWindup","source":foe.id,"at":mark,"origin":from})
	return true

func _finish_bat_hunt(foe: Dictionary, order: Dictionary, blocked: bool) -> void:
	var here: Vector2=foe.at
	var host: Vector2=g.position_xz
	var struck:=false
	var reach:=float(foe.melee_reach)+.05
	if not blocked and order.mark.distance_squared_to(host)<.86*.86 and here.distance_squared_to(host)<reach*reach and g.air<.86:
		var head:=_world(host,float(g.air)+.56*g.MAIN.ACTOR_SCALE)
		if projectile_clear(_world(here,float(foe.lift)),head,""):
			struck=g.hurt_hero(int(foe.stats.damage),String(foe.id))
	order.done=true
	order.blocked=blocked
	order.climb=elapsed
	order.exit=here
	order.exit_lift=foe.lift
	g.events.append({"kind":"batHuntEnd","source":foe.id,"hit":struck,"blocked":blocked})

func _bat_hunt_pose(foe: Dictionary, dt: float) -> void:
	var order: Dictionary=foe.bat_hunt
	var from: Vector2=foe.at
	var aim: Vector2=order.aim
	var beat:=elapsed-float(order.start)
	if order.done:
		var u:=clampf((elapsed-float(order.climb))/BAT_CLIMB,0.0,1.0)
		var away:=Vector2(-aim.y,aim.x)
		# Pull straight up and back before banking. Turning immediately
		# would sweep the inside wing through the hero after a clean bite.
		var bank:=smoothstep(.34,.89,u)
		var want: Vector2=order.exit+away*.85*bank-aim*.71*smoothstep(.0,.49,u)
		var height:=lerpf(float(order.exit_lift),2.45,smoothstep(0.0,.78,u))
		if projectile_clear(_world(from,float(foe.lift)),_world(want,height),""):
			foe.at=want
		foe.lift=height
		_pose(foe,aim.rotated(bank*PI*.5),from.distance_to(foe.at),dt)
		if u>=1.0: foe.erase("bat_hunt")
		return
	if beat<BAT_TELEGRAPH:
		foe.lift=float(order.height)+.35*sin(beat/BAT_TELEGRAPH*PI*.72)
	else:
		var u:=clampf((beat-BAT_TELEGRAPH)/BAT_SWEEP,0.0,1.0)
		var ease:=u*u*(2.0-u)
		var origin: Vector2=order.from
		var mark: Vector2=order.mark
		var want:=origin.lerp(mark-aim*float(foe.melee_reach),ease)
		var height:=lerpf(float(order.height)+.27,1.35*g.MAIN.ACTOR_SCALE,ease)
		if not projectile_clear(_world(from,float(foe.lift)),_world(want,height),""):
			_finish_bat_hunt(foe,order,true)
		else:
			foe.at=want
			foe.lift=height
			if u>=1.0: _finish_bat_hunt(foe,order,false)
	_pose(foe,aim,from.distance_to(foe.at),dt)

# Frost scales voluntary movement only. Repeated hits extend the timer.
func _ice_speed(foe: Dictionary) -> float:
	if float(foe.get("forge_ice",0.0))<=elapsed: return 1.0
	return 1.0-.01*FORGE_BALANCE.strongest(foe,&"chills",elapsed)

func _bat(foe: Dictionary, dt: float) -> void:
	if foe.stun>0 and foe.has("bat_hunt"): foe.erase("bat_hunt")
	if foe.stun<=0 and (foe.has("bat_hunt") or _start_bat_hunt(foe)):
		_bat_hunt_pose(foe,dt)
		return
	var from: Vector2=foe.at
	var gap := from.length()
	var direction := from.direction_to(_lane_target(foe,Vector2.ZERO))
	if foe.stun>0:
		foe.stun-=dt
		foe.at=from+foe.push*dt
	else:
		var reach: float=foe.hearth_reach
		var speed:=float(foe.stats.speed)*_ice_speed(foe)
		var body:=float(foe.stats.radius)
		if gap<minf(5.3,reach+speed*.89) and elapsed>=foe.next:
			var seat:=from.normalized()*reach
			if g.build.blocking(seat,seat,.31,body,false):
				# Bank around an occupied landing spot before descending.
				direction=(direction.orthogonal()+direction*clampf(gap-reach-.42,-.5,.75)).normalized()
			elif not g.build.blocking(from,from,.31,body,false):
				foe.dive=elapsed
				g.siege_audio.actors.enemy("attack",foe)
				foe.next=elapsed+float(foe.stats.interval)+.75
				foe.hit_on_dive=false
		var stage := elapsed-float(foe.dive)
		if stage<.35:
			foe.lift=lerpf(2.45,.42,clampf(stage/.35,0,1))
		elif stage<.80:
			foe.lift=.42
			if gap<=reach+Reach.STEP and not foe.get("hit_on_dive",false) and _at_hearth(foe) and not g.build.blocking(from,from,.31,body,false):
				foe.hit_on_dive=true
				_trace_swing(foe,{"contact":elapsed})
				fire=maxi(0,fire-incoming_damage(foe.id,"hearth",int(foe.stats.damage)))
				g.events.append({"kind":"hearthHit","source":foe.id,"hp":fire,"flyer":true})
		elif stage<1.38:
			foe.lift=lerpf(.42,2.45,(stage-.80)/.58)
			direction=-direction
		else:
			foe.lift=2.45+sin(elapsed*6.4+float(foe.stride)*.3)*.16
		if gap>reach or direction.dot(from)>0:
			var stride:=speed*(1.32 if stage<.8 else .92)*dt
			if direction.dot(from)<0: stride=minf(stride,gap-reach)
			var want:=from+direction*stride
			if stage<1.38 and g.build.blocking(from,want,maxf(0.,foe.lift-.17),body,true):
				# Newly raised cover can still interrupt the descent. Continue
				# from this height on the rising part of the same curve.
				if stage<.80: foe.dive=elapsed-.8-.58*inverse_lerp(.42,2.45,foe.lift)
			else:
				foe.at=want
	_pose(foe,direction,from.distance_to(foe.at),dt)

func interrupt_hex(foe: Dictionary) -> void:
	if foe.hex_end<0: return
	hexes.clear_order(foe)
	foe.hex_next=elapsed+3.4
	g.events.append({"kind":"hexInterrupted","id":foe.id,"wave":wave})

func _cancel_hero_swing(foe: Dictionary) -> void:
	if not foe.has("hero_swing"): return
	foe.erase("hero_swing")
	foe.next=maxf(float(foe.next),elapsed+.24)
	g.events.append({"kind":"enemySwingInterrupted","source":foe.id})

func _trace_swing(foe: Dictionary, order: Dictionary, key := "") -> void:
	if is_instance_valid(g.melee_fx):
		g.melee_fx.swings.track(foe,order,key,g.position_xz)

func _swing_cue(foe: Dictionary,start: float,contact: float,finish: float) -> void:
	# All ground swings, including those without a separate windup event.
	g.siege_audio.actors.enemy("attack",foe)
	var armed:=EnemyMelee.uses_weapon(foe)
	if not armed and not OrcPerformance.orc(foe):
		if foe.has("hero_swing"): _trace_swing(foe,foe.hero_swing,"hero_swing")
		elif foe.has("wall_order"): _trace_swing(foe,foe.wall_order,"wall_order")
		return
	var previous: int=int(foe.get("attack_serial",0))
	var style:=EnemyMelee.next_style(foe,previous) if armed else posmod(int(foe.march_id)+previous,3)
	foe.attack_serial=previous+1
	foe.actor_attack={"start":start,"contact":contact,"end":finish,"style":style,"armed":armed}
	_trace_swing(foe,foe.actor_attack,"actor_attack")

func _skip_melee(foe: Dictionary) -> bool:
	if not foe.has("forge_skip"): return false
	var pending := float(foe.forge_skip)>elapsed
	foe.erase("forge_skip")
	if pending:
		g.events.append({"kind":"forgeMiss","source":foe.id})
	return pending

func _slow_attack(foe: Dictionary,dt: float) -> void:
	# Stretch only time spent inside the clock field. No permanent changes to
	# shared stats and no residual slowdown when the orc leaves the circle.
	if float(foe.forge_time)<=elapsed:
		foe.erase("forge_time")
		return
	var lag := dt*.56
	if foe.next>elapsed-dt: foe.next+=lag
	for key in ["hero_swing","wall_order","actor_attack","ranged_order","bow_order","heavy_order","hex_order","throw_order"]:
		if not foe.has(key): continue
		var order: Dictionary=foe[key]
		if order.has("start"): order.start+=lag
		order.contact+=lag
		if order.has("end"): order.end+=lag
		if key=="hex_order": foe.hex_end=order.contact

func _stone_contact(foe: Dictionary,forward: Vector2,dt: float) -> bool:
	if foe.family=="flyer" or foe.stun>0 or foe.has("gust") or foe.has("wall_order") or foe.has("hero_swing"): return false
	# A stone raised during a draw must not replace the original order or
	# suspend it past the projectile's release frame.
	if foe.has("heavy_order") or foe.has("ranged_order") or foe.has("hex_order") or foe.has("bow_order") or foe.has("throw_order"): return false
	if elapsed<foe.get("heavy_recover",0.) or elapsed<foe.get("wall_recover",0.) or elapsed<foe.get("hero_follow_until",0.): return false
	var at: Vector2=foe.at
	var radius:=float(foe.stats.radius)
	var stone: Dictionary=g.battle_forge.combat.blocking_stone(at+forward*.35,maxf(radius,foe.tower_reach-.32))
	if not stone.is_empty() and at.distance_to(stone.at)>stone.radius+foe.tower_reach+Reach.STEP: return false
	if stone.is_empty(): return false
	var toward := at.direction_to(stone.at)
	if toward.dot(forward)<.3: return false
	# Slide around the nearer side when a glancing approach has room.
	var side:=toward.orthogonal()
	if side.dot(forward)<0: side=-side
	var travel:=float(foe.stats.speed)*dt
	travel*=minf(.44,_ice_speed(foe)) if float(foe.get("slow_until",0))>elapsed else _ice_speed(foe)
	if absf(side.dot(forward))>.32 and _move(foe,at+side*travel):
		_pose(foe,side,at.distance_to(foe.at),dt)
		return true
	Strike.stone(self,foe,stone)
	_pose(foe,toward,0,dt)
	return true

func _flee_as_sheep(foe: Dictionary,dt: float) -> bool:
	if elapsed>=float(foe.forge_sheep):
		foe.erase("forge_sheep")
		foe.route=PackedVector2Array()
		foe.point=0
		foe.replan=elapsed
		return false
	if foe.has("gust"): return false
	archers.interrupt(foe)
	heavy_attacks.interrupt(foe,true)
	_interrupt_orc(foe)
	if foe.has("throw_order"): throwers.abort(foe,"displaced")
	var at: Vector2=foe.at
	var away:=Vector2.ZERO.direction_to(at)
	if away.is_zero_approx(): away=Vector2.UP
	var stride:=dt*clampf(float(foe.stats.speed)*1.24,2.1*MOVE_SPEED_SCALE,3.8*MOVE_SPEED_SCALE)*_ice_speed(foe)
	if not _move(foe,at+away*stride):
		_move(foe,at+away.orthogonal()*stride*(1 if int(foe.march_id)%2 else -1))
	foe.next=maxf(foe.next,elapsed+.15)
	_pose(foe,away,at.distance_to(foe.at),dt)
	return true

func _wall_begin(foe: Dictionary,row: Dictionary,look: Vector2) -> void:
	Strike.panel(self,foe,row,look)

func _wall_resolve(foe: Dictionary) -> Vector2:
	return Strike.resolve(self,foe)

func _interrupt_orc(foe: Dictionary) -> void:
	ranged.interrupt(foe)
	var had := foe.has("wall_order") or foe.has("hero_swing")
	if foe.has("wall_order"):
		var order: Dictionary=foe.wall_order
		foe.erase("wall_order")
		g.events.append({"kind":"orcWallInterrupted","source":foe.id,"target":order.target})
	_cancel_hero_swing(foe)
	if had: foe.erase("actor_attack")

func _hero_attack(foe: Dictionary, forward := Vector2.ZERO) -> bool:
	var at: Vector2=foe.at
	var reach:=float(foe.melee_reach)+Reach.STEP
	if foe.has("hero_swing"):
		var order: Dictionary=foe.hero_swing
		if elapsed+.000001<float(order.contact): return true
		foe.erase("hero_swing")
		foe.strike=elapsed
		if foe.has("actor_attack"): foe.actor_attack.contact=elapsed
		foe.hero_follow_until=elapsed+.22
		foe.next=elapsed+float(foe.stats.interval)
		var guest: bool=order.get("guest",false)
		var target_at: Vector2=g.crew.at if guest else g.position_xz
		var delta: Vector2=target_at-at
		var in_arc: bool=delta.length_squared()<.04 or (delta.normalized().dot(order.aim)>=.53
			and absf(delta.cross(order.aim))<=.52+.32*float(foe.stats.radius))
		var struck:=false
		if not _skip_melee(foe) and in_arc:
			if guest:
				if order.seat==g.crew.seat_revision and g.crew.melee_reachable(at,reach):
					struck=g.crew.hurt(int(foe.stats.damage),String(foe.id))
			elif g.hero_melee_reachable(at,reach):
				struck=g.hurt_hero(int(foe.stats.damage),String(foe.id),at,order.get("style",&"body"))
		if not struck:
			g.events.append({"kind":"enemySwingMiss","source":foe.id,"guest":guest})
		if order.has("style"):
			g.events.append({"kind":"enemyMeleeContact","source":foe.id,"style":order.style,"hit":struck,"at":elapsed,"planned":order.contact})
		return true
	if elapsed<float(foe.get("hero_follow_until",-1.0)): return true
	if at.distance_squared_to(g.position_xz)>reach*reach and not g.crew.local_player: return false
	# Don't push past a blocking hero between blows. Release the lane as
	# soon as the hero moves aside, jumps, falls or takes cover.
	if elapsed<float(foe.next):
		var offset: Vector2 = g.position_xz - at
		if offset.dot(forward)<=0.0 or absf(offset.cross(forward))>float(foe.body_radius)+Reach.HERO: return false
		if g.now<g.recover_at or not g.hero_melee_reachable(at,reach): return false
		foe.hero_aim = offset.normalized()
		return true
	var host_open: bool=g.now>=g.recover_at and g.hero_melee_reachable(at,reach)
	var guest_open: bool=g.crew.melee_reachable(at,reach)
	if not host_open and not guest_open: return false
	var guest: bool=guest_open and (not host_open or at.distance_squared_to(g.crew.at)<at.distance_squared_to(g.position_xz))
	var target_at: Vector2=g.crew.at if guest else g.position_xz
	var gap:=at.distance_to(target_at)
	var duration:=Reach.wind_time(foe,gap,foe.melee_reach)
	var start:=elapsed+Reach.preparation(foe,gap,foe.melee_reach,duration)
	var contact:=elapsed+duration
	var direction: Vector2=at.direction_to(target_at)
	if direction.is_zero_approx(): direction=Vector2.UP.rotated(-float(foe.node.rotation.y))
	foe.hero_aim=direction
	var site:=Reach.side_plant(self,foe,target_at,direction)
	if site.is_finite():
		direction=site.direction_to(target_at)
		start=elapsed+at.distance_to(site)/Reach.BACKSTEP
		contact=maxf(contact,start+duration*.85)
	foe.hero_swing={"start":start,"contact":contact,"aim":direction,"guest":guest,"seat":g.crew.seat_revision}
	if site.is_finite():
		foe.hero_swing.plant=site
		foe.hero_swing.mark=target_at
	_swing_cue(foe,start,contact,contact+(.34 if foe.family=="champion" else .25))
	var cue: Dictionary=foe.get("actor_attack",{})
	if cue.get("armed",false): foe.hero_swing.style=EnemyMelee.NAMES[int(cue.style)]
	g.events.append({"kind":"enemySwingWindup","source":foe.id,"family":foe.family,"guest":guest,
		"style":foe.hero_swing.get("style",&""),"at":elapsed,"planned":contact})
	return true

# Keep room for the body and limbs independent of the extra gap between
# marching enemies. The rigid cast uses measured spans across shared meshes.
func _silhouette_radius(foe: Dictionary) -> float:
	var model: Node3D=foe.node
	var span:=.59
	if foe.has("bestiary"):
		span=model.crowd_radius
	else:
		match foe.family:
			"bone": span=.74
			"brute": span=.84
			"guardian": span=.98
			"flyer": span=.76
		span*=absf(model.scale.x)
	return maxf(foe.body_radius,span)+.06*ThreatRoster.FIELD_SCALE

func _crowd_cell(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x/CROWD_CELL),floori(at.y/CROWD_CELL))

func _sample_crowd() -> void:
	crowd.clear()
	raid_leads.clear()
	if horde_kernel: horde_kernel.begin_tick(CROWD_CELL)
	for foe in enemies:
		if foe.hp<=0 or foe.family=="flyer" or float(foe.lift)>.6: continue
		if horde_kernel:
			horde_kernel.sample(foe.march_id,foe.at,foe.crowd_radius)
		else:
			var cell := _crowd_cell(foe.at)
			if not crowd.has(cell): crowd[cell]=[]
			crowd[cell].append([foe.march_id,foe.at,float(foe.crowd_radius)])
		if foe.get("raid_link",false) and _raid_can_follow(foe):
			var key: int=foe.raid.raid_pack
			var priority:=absf(float(foe.raid.raid_lane)) + (2.5 if foe.family not in ["runner","orc"] or foe.thrower else 0.0)
			if not raid_leads.has(key) or priority<float(raid_leads[key][0]):
				raid_leads[key]=[priority,foe.march_id,foe.at,foe.raid.raid_lane]

func _raid_can_follow(foe: Dictionary) -> bool:
	return float(foe.stun)<=0.0 and foe.point>=foe.route.size() and not foe.has("hero_swing") and not foe.has("gust") and not foe.has("hex_order") and not foe.has("throw_order") and not foe.has("wall_order")

func _raid_march(foe: Dictionary,forward: Vector2,left: Vector2,sway: float,pressure: float) -> Vector2:
	var raw: Dictionary=foe.raid
	var at: Vector2=foe.at
	var formation := 0.0
	var pace := 1.0
	if foe.raid_link and at.length_squared()>117.0 and _raid_can_follow(foe):
		var lead: Array=raid_leads.get(raw.raid_pack,NO_PEERS)
		if not lead.is_empty() and int(lead[1])!=int(foe.march_id):
			var offset: Vector2=at-(lead[2] as Vector2)
			var along:=offset.dot(forward)
			if offset.length_squared()<46.0 and absf(along)<3.05:
				var lane_delta:=float(raw.raid_lane)-float(lead[3])
				formation=clampf((-lane_delta-offset.dot(left))*.16,-.26,.26)
				pace+=clampf(-along*.066,-.12,.13)
	var side:=lerpf(float(foe.get("raid_side",0.0)),clampf(sway*.84+formation,-.76,.76),.22)
	foe.raid_side=side
	return (forward+left*side).normalized()*pace*(1.0-.33*pressure)

func _march(foe: Dictionary, forward: Vector2) -> Vector2:
	if forward.is_zero_approx(): return forward
	var at: Vector2=foe.at
	var left := Vector2(-forward.y,forward.x)
	var sway := 0.0
	var pressure := 0.0
	if horde_kernel:
		var steering: PackedFloat64Array=horde_kernel.steering(foe.march_id,at,foe.crowd_radius,forward)
		sway=steering[0]
		pressure=steering[1]
	else:
		var cell := _crowd_cell(at)
		var self_id: int=foe.march_id
		var radius: float=foe.crowd_radius
		for z in range(cell.y-1,cell.y+2):
			for x in range(cell.x-1,cell.x+2):
				for peer: Array in crowd.get(Vector2i(x,z),NO_PEERS):
					if peer[0]==self_id: continue
					var offset: Vector2=peer[1]-at
					var ahead := offset.dot(forward)
					if ahead<-.26: continue
					var side := offset.dot(left)
					var width := minf(2.0,radius+float(peer[2]))
					var reach := width+.40
					if ahead>=reach or absf(side)>=width: continue
					var influence := (1.0-absf(side)/width)*(1.0-maxf(ahead,0.0)/reach)
					var sign_side := -signf(side) if absf(side)>.055 else (-1.0 if self_id<peer[0] else 1.0)
					sway+=influence*sign_side
					if ahead>=-.05: pressure=maxf(pressure,influence)
	# Anticipate contacts here. The position solver enforces the final clearance.
	if foe.has("raid"):
		return _raid_march(foe,forward,left,sway,pressure)
	return (forward+left*clampf(sway,-.82,.82)).normalized()*(1.0-.36*pressure)

# Static posts narrower than a nav cell can intersect an otherwise valid path.
# Test real capsule clearance, then commit to the clear shoulder briefly. The
# final movement still goes through _move; this never teleports through scenery.
func _tide_bypass(foe: Dictionary, forward: Vector2) -> void:
	var from: Vector2=foe.at
	var preferred := -1.0 if int(foe.march_id)%2 else 1.0
	for angle in [.55,.92,1.35,1.75,2.18]:
		for side in [preferred,-preferred]:
			var way := forward.rotated(float(angle)*float(side))
			var prev := from
			var clear := true
			for i in range(1,8):
				var here := from+way*float(i)*.22
				if g._blocked(prev,here,0,float(foe.stats.radius)):
					clear=false
					break
				prev=here
			if clear:
				foe.bypass_heading=way
				foe.bypass_until=elapsed+.53
				foe.route=PackedVector2Array()
				foe.point=0
				return

# Probe staggered across actors, so a packed front doesn't replan all at once.
func _clear_span(start: Vector2, dest: Vector2, radius: float) -> bool:
	var steps:=maxi(1,ceili(start.distance_to(dest)/.42))
	for i in range(1,steps+1):
		if _static_at(start.lerp(dest,float(i)/steps),radius): return false
	return true

# An attack is a last resort after probing and detouring. A formation
# slowdown alone, a wall or a nearby tree off the path cannot trigger it.
func _clear_blocker(foe: Dictionary, forward: Vector2) -> bool:
	var radius := float(foe.stats.radius)
	if radius<=.48 or foe.stuck<2.0 or elapsed<foe.next or foe.has("wall_order") or forward.is_zero_approx(): return false
	var at: Vector2=foe.at
	var next := at+forward*.12
	if g.build.blocking(at,next,0.0,radius,true): return false
	for shape: Array in g.buckets.get(Vector2i((next/5.0).floor()),[]):
		if shape[6]==null: continue
		var row: Dictionary=g.resources.get(shape[6],{})
		if row.get("hp",0)<=0 or not row.has("hit_height") or row.type not in ["tree","rock"]: continue
		var gap: float=g._gap(next,shape)
		if gap>=float(shape[4])+radius or gap>=g._gap(at,shape): continue
		Strike.scenery(self,foe,row,shape,forward)
		return true
	return false

# A clipped step can be shorter than the collision-free route requested
# by the actor. Sample the result, not its intended speed, to detect a
# blocked group at a narrow turn. Walk around it with normal collisions.
# Only apply this outside the fort, never to combat, wall or attack orders.
func _turn_in_queue(foe: Dictionary, at: Vector2) -> bool:
	if not foe.get("raid_link",false) or at.length_squared()<225.0: return false
	if elapsed<float(foe.get("queue_check",0.0)): return false
	var last: Vector2=foe.get("queue_origin",Vector2.INF)
	foe.queue_origin=at
	foe.queue_check=elapsed+1.85
	if at.distance_squared_to(last)>.36: return false
	var side: float=-1.0 if int(foe.march_id)%2 else 1.0
	var turn: int=foe.get("queue_turn",0)
	foe.queue_turn=turn+1
	if turn%2: side=-side
	var ahead := at.direction_to(foe.goal)
	for angle in [1.25,1.70,2.2,2.62,.77,0.0]:
		for direction in [side,-side]:
			var way := ahead.rotated(float(angle)*float(direction))
			var to := at+way*1.65
			if not _clear_span(at,to,float(foe.stats.radius)): continue
			foe.bypass_heading=way
			foe.bypass_until=elapsed+1.15
			foe.route=PackedVector2Array()
			foe.point=0
			return true
	return false

func _guide(foe: Dictionary) -> void:
	if foe.family=="flyer" or foe.has("forest_edge") or foe.stun>0: return
	g.arcade_horde.targets.survey(foe)
	if foe.has("attackers") and g.arcade_horde.targets.guide(foe): return
	if g.arcade_horde.detour(foe): return
	if elapsed<float(foe.probe_at): return
	foe.probe_at=elapsed+.24
	var at: Vector2=foe.at
	if _turn_in_queue(foe,at): return
	var goal: Vector2=foe.goal
	var radius:=float(foe.stats.radius)+.03
	var path: PackedVector2Array=foe.route
	var on_path: bool=foe.point<path.size()
	if at.distance_squared_to(goal)<9.0 and not on_path: return
	var target:=_lane_target(foe,goal,true)
	var end:=at.move_toward(target,4.2)
	if _clear_span(at,end,radius):
		# A wide actor may first need to move away from the camp. Do not
		# cancel that detour as soon as the near side of a grove clears.
		var shortcut := 12.0 if float(foe.stats.radius)>.48 else 4.2
		if on_path and _clear_span(at,at.move_toward(goal,shortcut),radius):
			foe.route=PackedVector2Array()
			foe.point=0
		return
	if not on_path and elapsed>=foe.replan and raid_path_budget>0:
		raid_path_budget-=1
		path=_march_route(foe)
		foe.route=path
		foe.point=0
		foe.replan=elapsed+.7
	# A push can carry an actor past a waypoint. Never turn around for it
	# if a later point is reachable without cutting the corner.
	for i in range(mini(foe.point+5,path.size()-1),foe.point,-1):
		if at.distance_squared_to(path[i])<=18.0 and _clear_span(at,path[i],radius):
			foe.point=i
			break

# A fixed offset from the spawn-to-target line, not a random heading each tick.
# Existing A* and forest waypoints own narrow passages. Regain the lane on exit.
func _lane_target(foe: Dictionary, goal: Vector2, probe:=false) -> Vector2:
	var at: Vector2=foe.at
	if foe.has("siege_target"): return goal
	if (not probe and foe.point<foe.route.size()) or at.distance_squared_to(goal)<16.0 or foe.stuck>.08: return goal
	var axis: Vector2=foe.march_axis
	var along: float=(goal-at).dot(axis)
	if along<=4.0: return goal
	var lateral:=Vector2(-axis.y,axis.x)
	var spread: float=foe.march_lane*smoothstep(4.0,12.0,along)
	var offset: float=(goal-at).dot(lateral)+spread
	var seek:=at+axis*4.5+lateral*clampf(offset,-2.8,2.8)
	return seek

func _at_rig(foe: Dictionary) -> bool:
	var rig: Dictionary=g.build.records.get(foe.siege_target,{})
	if rig.is_empty(): return false
	var look:=Vector2(foe.at).direction_to(_point(rig))
	return is_same(_near_panel(foe,look),rig)

func _at_hearth(foe: Dictionary) -> bool:
	var at: Vector2=foe.at
	if at.length_squared()>foe.hearth_limit2: return false
	if g.build.records.is_empty(): return true
	return projectile_clear(_world(at,.68),_world(at.normalized()*(Reach.HEARTH+.08),.68),"")

func _enemy(foe: Dictionary, dt: float) -> void:
	if foe.has("gust") and foe.has("axe_recoil"):
		foe.erase("axe_recoil")
		foe.erase("walk")
	if traps.flight(foe,dt):
		archers.interrupt(foe)
		heavy_attacks.interrupt(foe,true)
		var hurt: OrcHitActing=foe.get("hurt_acting")
		if hurt and hurt.active: hurt.sample(elapsed)
		interrupt_hex(foe)
		_interrupt_orc(foe)
		foe.erase("bat_hunt")
		if foe.has("throw_order"): throwers.abort(foe,"displaced")
		return
	if foe.family=="flyer":
		_bat(foe,dt)
		return
	var at: Vector2=foe.at
	var mode:=StepMode.FREE
	if foe.has("forest_edge") and at.dot(foe.raid_axis)<=float(foe.forest_edge)+.24:
		foe.erase("forest_edge")
		g.events.append({"kind":"forestExit","id":foe.id,"portal":foe.raid.portal,"at":at,"time":elapsed})
	if foe.get("raid_link",false) and (at.dot(foe.raid_axis)<1.9 or at.distance_squared_to(foe.goal)<2.25):
		foe.raid_link=false
		foe.goal=Vector2.ZERO
		foe.route=PackedVector2Array()
		foe.point=0
	var route: PackedVector2Array=foe.route
	var seek: Vector2=foe.goal
	if foe.point<route.size():
		while foe.point<route.size() and at.distance_to(route[foe.point])<.56: foe.point+=1
		if foe.point<route.size(): seek=route[foe.point]
	var forward := at.direction_to(_lane_target(foe,seek))
	if g.battle_forge and not g.battle_forge.combat.stones.is_empty() and _stone_contact(foe,forward,dt): return
	if foe.stun>0:
		# Keep the mode through touchdown. The impulse expires before
		# crowd contacts are resolved, but that last step is still forced.
		mode=StepMode.RECOIL
		_interrupt_orc(foe)
		if foe.has("throw_order"): throwers.abort(foe,"displaced")
		var impulse: Dictionary=foe.get("axe_recoil",{})
		if impulse.is_empty():
			_move(foe,at+foe.push*dt)
			foe.push=foe.push.move_toward(Vector2.ZERO,11.0*dt)
			foe.stun-=dt
		else:
			var away: Vector2=impulse.away
			# Analytic distance makes a recoil travel just as far at low FPS.
			var duration: float=impulse.duration
			var from_t:=clampf((elapsed-dt-float(impulse.time))/duration,0.0,1.0)
			var to_t:=clampf((elapsed-float(impulse.time))/duration,0.0,1.0)
			var distance:=float(impulse.speed)*duration*(to_t-from_t)*(1.0-.62*(from_t+to_t)*.5)
			var edge:=float(g.data.meta.limit)-float(foe.stats.radius)
			if distance>.00001:
				var target: Vector2=(at+away*distance).clamp(Vector2.ONE*-edge,Vector2.ONE*edge)
				_move(foe,target)
			# Do not spin toward the point to which the foe was knocked back.
			forward=Vector2.UP.rotated(-float(foe.node.rotation.y))
			foe.stun=maxf(0.0,float(impulse.time)+duration-elapsed)
		if not impulse.is_empty() and foe.stun<=.00001:
			foe.stun=0.0
			foe.push=Vector2.ZERO
			foe.erase("axe_recoil")
			foe.erase("walk")
			g.events.append({"kind":"enemyRecoilLand","id":foe.id,"style":impulse.style,
				"at":foe.at,"family":foe.family,"bestiary":foe.get("bestiary","")})
	elif foe.has("wall_order"):
		forward=_wall_resolve(foe)
	elif elapsed<float(foe.get("wall_recover",-1.0)):
		forward=foe.wall_aim
	elif (foe.has("hero_swing") or elapsed<float(foe.get("hero_follow_until",-1.0))) and _hero_attack(foe):
		forward=foe.hero_aim
	elif foe.has("bestiary") and ranged.update(foe):
		forward=foe.ranged_aim
	elif foe.carries_bow and archers.update(foe):
		forward=archers.aim(foe)
	elif foe.family in ["brute","guardian"] and heavy_attacks.update(foe,forward):
		forward=foe.heavy_aim
	elif foe.thrower and throwers.update(foe):
		forward=throwers.aim(foe,forward)
	elif not foe.has("hex_order") and _hero_attack(foe,forward):
		forward=foe.hero_aim
	elif foe.family=="mage" and hexes.update(foe):
		forward=foe.hex_aim
	elif foe.has("siege_target") and at.distance_squared_to(foe.goal)<.04 and _at_rig(foe):
		var rig:Dictionary=g.build.records[foe.siege_target]
		forward=at.direction_to(_point(rig))
		if foe.family not in ["guardian","brute"]: _wall_begin(foe,rig,forward)
	elif not foe.has("siege_target") and _at_hearth(foe):
		forward=at.direction_to(Vector2.ZERO)
		if foe.family not in ["guardian","brute"]: Strike.hearth(self,foe)
	else:
		var panel := _near_panel(foe,forward)
		if (foe.has("arcade_detour") or foe.has("siege_target")) and foe.point<foe.route.size() and not panel.is_empty() and panel.type=="wall":
			# The scripted path remains collision-checked by _move, so a
			# newly added wall cannot be walked through during the turn.
			if g.arcade_horde._wall_leg(at,foe.route[foe.point],float(foe.stats.radius)): panel=NO_PANEL
		if not panel.is_empty() and g.arcade_horde.ARTILLERY.has(panel.type) and g.arcade_horde.targets.can_divert(foe):
			# Do not attack a different rig in passing or steal another slot.
			if panel.id!=foe.get("siege_target",""):
				if elapsed>=float(foe.get("bypass_until",-1.0)):
					_tide_bypass(foe,forward)
				panel=NO_PANEL
			elif foe.point<foe.route.size()-1:
				panel=NO_PANEL
		if panel.is_empty():
			var following_path: bool=foe.point<foe.route.size()
			var slow := 1.0-(.17 if following_path else 0.0)
			var ice_speed := _ice_speed(foe)
			if float(foe.get("slow_until",0))>elapsed and ice_speed>.44:
				slow*=.44
				ice_speed=1.0 # Only the stronger movement penalty applies.
			if elapsed<float(foe.get("charge_until",0.0)): slow*=1.3
			var step := _march(foe,forward)
			if elapsed<float(foe.get("bypass_until",-1.0)): step=foe.bypass_heading
			var velocity:=step*float(foe.stats.speed)*slow
			if foe.has("raid"):
				var pace: float=foe.raid.raid_pace if foe.raid_link else 1.0
				if foe.has("forest_edge"): pace*=1.13
				var previous: Vector2=foe.get("tide_velocity",Vector2.ZERO)
				velocity=previous.lerp(velocity*pace,1.0-exp(-(13.5 if previous.dot(velocity)>=0.0 else 21.0)*dt))
				mode=StepMode.MARCH
			# Keep the raid acceleration independent of frost, including the
			# first and last steps of a slow on an already moving formation.
			_move(foe,at+velocity*dt*ice_speed)
			if mode==StepMode.MARCH:
				# On a wall or tree slide, retain the speed that actually got through.
				var actual: Vector2=(foe.at-at)/maxf(dt*ice_speed,.001)
				foe.tide_velocity=velocity.lerp(actual,.55)
			var moved: Vector2=foe.at-at
			if moved.length_squared()>.00001: forward=moved.normalized()
			if at.distance_squared_to(foe.at)<pow(float(foe.stats.speed)*dt*ice_speed*.42,2):
				foe.stuck+=dt
				if foe.stuck>=2.0 and _clear_blocker(foe,step):
					mode=StepMode.FREE
				elif foe.stuck>.20 and elapsed>=foe.replan and (not foe.has("raid") or raid_path_budget>0):
					if foe.has("raid"): raid_path_budget-=1
					foe.route=_march_route(foe)
					foe.point=0
					foe.replan=elapsed+1.4
					if foe.has("raid") and foe.stuck>.45:
						_tide_bypass(foe,forward)
			else:
				foe.stuck=maxf(0.0,foe.stuck-dt*1.5)
		else:
			forward=at.direction_to(Reach.foot(g.build.shape(panel),at))
			if foe.family not in ["guardian","brute"]: _wall_begin(foe,panel,forward)
	if foe.has("hero_swing") or foe.has("wall_order") or foe.has("heavy_order"):
		mode=StepMode.BRACE
		Reach.brace(self,foe,dt)
	if foe.has("raid") and mode!=StepMode.MARCH:
		var old: Vector2=foe.get("tide_velocity",Vector2.ZERO)
		foe.tide_velocity=old.move_toward(Vector2.ZERO,dt*19.0)
	_pose(foe,forward,at.distance_to(foe.at),dt,mode)

func _woodland_pose(foe: Dictionary, passage: WoodlandMotion, dist: float, dt: float, banner: bool, relaxed: bool) -> void:
	var at: Vector2=foe.at
	var near: bool=at.distance_squared_to(g.position_xz)<WoodlandMotion.FAR
	var normal_stride: bool=(near and relaxed and float(foe.lift)<.025 and float(foe.stun)<=0.0 and
		not foe.has("gust") and not foe.has("throw_order") and not foe.has("hex_order") and not foe.has("wall_order") and
		not foe.has("hero_swing") and not foe.has("actor_attack"))
	if not is_instance_valid(passage) and normal_stride and dist>.0001 and g.woodland.near(at):
		passage=WoodlandMotion.new()
		passage.setup(foe.node,foe.parts,int(foe.march_id),not banner and not foe.get("carries_bow",false))
		foe.woodland=passage
	if is_instance_valid(passage): passage.apply(g,at,dt,elapsed,normal_stride)

func _step_fx(foe: Dictionary, stamp: Vector3, forward: Vector2) -> void:
	var stride_fx:=int(foe.march_id)%5==0 if foe.has("raid") else int(foe.march_id)%4==0
	var near: bool=g.position_xz.distance_squared_to(Vector2(stamp.x,stamp.z))<484.0
	if is_instance_valid(tide_fx) and (stride_fx or foe.family=="champion") and near:
		stamp.y=g.ground(Vector2(stamp.x,stamp.z))+.045
		tide_fx.step(stamp,forward,foe.family=="champion" or foe.thrower)

func _native_pose(foe: Dictionary, forward: Vector2, dist: float, dt: float, passage: WoodlandMotion, bounce: Vector4, recoil: bool, stance: OrcStance, range2: float) -> void:
	var pose: Dictionary
	var armed:=false
	var order: Dictionary
	if foe.has("actor_attack") and not recoil:
		order=foe.actor_attack
		armed=order.get("armed",false)
		if armed: pose=EnemyMelee.sample(foe,order,elapsed)
	var overlay:=not pose.is_empty()
	var contact: Vector4=foe.native_gait.pose(foe,forward,dist,dt,elapsed,bounce,overlay)
	if not order.is_empty(): foe.node.rotation.x=EnemyMelee.LEAN*EnemyMelee.brace_weight(order,elapsed)
	if armed and elapsed>=float(order.end): foe.erase("actor_attack")
	if overlay:
		for key in foe.parts: EnemyMelee.apply(key,foe.parts[key],pose,false)
	if not OrcPerformance.orc(foe): return
	if stance: stance.sample(foe,dist,dt,elapsed,range2)
	if foe.has("raid") and is_finite(contact.x):
		_step_fx(foe,Vector3(contact.x,contact.y,contact.z),forward)
	var swing := sin(PI*clampf((elapsed-float(foe.strike))/.31,0.0,1.0))
	_woodland_pose(foe,passage,dist,dt,false,not recoil and not overlay and swing<.04 and contact.w<.035)

# Use the same padded orthographic bounds for both types of rig. The
# margin lets the animation catch up before the first limb enters view.
func _in_view(position_world: Vector3) -> bool:
	if _detail_edge.x<=0.0:
		return g.cam and g.cam.is_position_in_frustum(position_world)
	var centre:=_view_space*position_world
	return absf(centre.x)<=_detail_edge.x and absf(centre.y)<=_detail_edge.y

func _pose(foe: Dictionary, forward: Vector2, dist: float, dt: float, mode:=StepMode.FREE) -> void:
	if planning_steps and foe.has("walk_origin"):
		var origin: Vector2=foe.walk_origin
		var step: Vector2=foe.at-origin
		if dist>0.0 and mode!=StepMode.BRACE and foe.stun<=0 and not foe.has("axe_recoil") and not foe.has("bat_hunt"):
			var wish:=step
			step=motion.plan(foe,origin,wish,dt)
			if not step.is_equal_approx(wish):
				if foe.family!="flyer" and g._blocked(origin,origin+step,0.0,foe.stats.radius):
					step=motion.straight(wish)
				foe.at=origin+step
				if mode==StepMode.FREE and step.length_squared()>.00001:
					forward=step.normalized()
		# A wall can consume the whole step. Keep easing the marching
		# heading on that tick too, without filtering strike or recoil aim.
		if mode==StepMode.MARCH:
			forward=CrowdMotion.facing(foe,forward,step,dt)
		dist=origin.distance_to(foe.at)
		foe.walk_velocity=(foe.at-origin)/maxf(dt,.001)
	if foe.has("squad"): foe.squad.advance(foe,dt)
	var node: Node3D=foe.node
	if foe.has("bestiary"):
		node.position=_world(foe.at,float(foe.lift))
		node.pose(foe,forward,dist,dt,elapsed,_in_view(node.global_position+Vector3.UP*foe.hit_height))
		if foe.strike==elapsed and foe.bestiary==BestiaryActor.Mammoth.ID and foe.get("stamped",-1.)!=elapsed:
			foe.stamped=elapsed
			enemy_fx.glacier(self,node,false)
		return
	var hurt: OrcHitActing=foe.get("hurt_acting")
	if hurt and hurt.active: hurt.unapply()
	LegacyGaze.pose(foe,forward,elapsed,dt,g)
	if foe.family=="guardian":
		node.position=_world(foe.at,float(foe.lift))
		if forward.length_squared()>.001:
			node.rotation.y=lerp_angle(node.rotation.y,_yaw(forward)+PI,1.0-exp(-14.0*dt))
		node.raid_pose(foe,elapsed,dist,dt)
		return
	var recoil: Dictionary=foe.get("axe_recoil",{})
	var bounce:=EnemyMelee.recoil_pose(recoil,elapsed) if not recoil.is_empty() else Vector4.ZERO
	var passage: WoodlandMotion=foe.get("woodland")
	if is_instance_valid(passage): passage.unapply_position()
	var stance: OrcStance=foe.get("orc_stance")
	var range2: float=g.position_xz.distance_squared_to(foe.at)
	if g.crew.local_player: range2=minf(range2,g.crew.at.distance_squared_to(foe.at))
	var nearest2:=range2
	if planning_steps and foe.family in ["runner","orc"] and not foe.carries_bow and not foe.thrower:
		range2*=_detail_scale2
	if stance:
		stance.restore()
		if range2>=OrcStance.FAR2: stance=null
	# Only skip the extra hand and shoulder accents, outside the overhead
	# view plus a weapon-length margin. Gait and combat keep ticking.
	if range2<OrcStance.FAR2 and planning_steps and _detail_edge.x>0.0:
		if not _in_view(node.global_position+Vector3.UP):
			stance=null
			range2=INF
	if not stance and range2<OrcStance.FAR2 and OrcPerformance.orc(foe) and foe.parts.has_all(OrcStance.JOINTS):
		stance=OrcStance.new(foe)
		foe.orc_stance=stance
	if stance:
		forward=stance.steer(foe,forward,dist,dt,elapsed,sqrt(nearest2))
	if foe.has("native_gait"):
		_native_pose(foe,forward,dist,dt,passage,bounce,not recoil.is_empty(),stance,range2)
		if foe.has("actor_attack"): EnemyMelee.close_quarters(foe,elapsed)
		if foe.carries_bow: archers.pose(foe)
		elif foe.thrower: throwers.pose(foe)
		elif foe.family=="mage": hexes.pose(foe)
		if foe.family=="brute": heavy_attacks.spider_pose(foe,dist,dt)
		elif foe.family=="flyer": heavy_attacks.bat_pose(foe,dist,dt)
		if foe.has("skeleton_rig"): foe.skeleton_rig.pose(foe,g,elapsed,dist,dt)
		if hurt and hurt.active: hurt.sample(elapsed)
		return
	node.position=_world(foe.at,float(foe.lift)+bounce.x)
	if not foe.has("gust"): node.rotation.z=bounce.z
	var true_orc:=OrcPerformance.orc(foe)
	if forward.length_squared()>.001:
		var steer:=14.0
		if true_orc:
			steer=10.5 if foe.family=="champion" else 15.4
			if foe.stun>0.0: steer*=.42
		node.rotation.y=lerp_angle(node.rotation.y,_yaw(forward),1.0-exp(-steer*dt))
	foe.stride+=dist*5.25
	var run := minf(1.0,dist/maxf(.001,dt)/2.5)
	var swing := sin(PI*clampf((elapsed-float(foe.strike))/.31,0.0,1.0))
	var melee_wind := 0.0
	if foe.has("actor_attack") and recoil.is_empty():
		melee_wind=EnemyMelee.brace_weight(foe.actor_attack,elapsed)
		node.rotation.x=EnemyMelee.LEAN*melee_wind
	else:
		node.rotation.x=bounce.y if not recoil.is_empty() else lerpf(node.rotation.x,0.,1.0-exp(-10.0*dt))
	var grounding := {}
	# The orc rigs share two authored boots. Other creatures have their own gait.
	if foe.family in ["runner","orc","champion","mage"] and float(foe.lift)<.1 and recoil.is_empty():
		grounding=TideLocomotion.apply(foe,g,dt,elapsed)
		if foe.has("raid") and not grounding.is_empty():
			run=float(grounding.load)
			var stamp: Vector3=grounding.contact
			if stamp.is_finite() and float(grounding.speed)>.95: _step_fx(foe,stamp,forward)
	var wind := 0.0
	if foe.has("throw_order"):
		wind=smoothstep(0,.70,(elapsed-float(foe.throw_order.start))/float(throwers.cfg.setup))
	var spell_wind := 0.0
	if foe.has("hex_order"):
		spell_wind=smoothstep(0,.74,inverse_lerp(float(foe.hex_order.start),float(foe.hex_end),elapsed))
	var released:=1.0-smoothstep(0,float(throwers.cfg.recovery),elapsed-float(foe.get("throw_released",-5.0)))
	var beats:=OrcPerformance.state(foe,dt,elapsed,grounding,node,float(throwers.cfg.recovery)) if true_orc else {}
	var order: Dictionary=foe.get("actor_attack",{})
	var attack_pose: Dictionary={}
	if order.get("armed",false) and not foe.has("throw_order") and not foe.has("hex_order") and recoil.is_empty():
		attack_pose=EnemyMelee.sample(foe,order,elapsed)
		# Don't leave today's finished pose in a bone rig or stack an old
		# gait-driven swing over the new contact curve on an orc rig.
		if elapsed>=float(order.end): foe.erase("actor_attack")
		if not attack_pose.is_empty():
			if true_orc:
				beats.wind=0.0
				beats.cut=0.0
			else:
				swing=0.0
				melee_wind=0.0
	for name in foe.parts:
		# The bat and spider solvers own their joints in both render paths.
		if name.begins_with("Eye") or name.contains("Wing") or name.begins_with("Leg"): continue
		var base: Array=foe.parts[name]
		if true_orc and (String(name).begins_with("Hand") or name in ["BodyPivot","HeadPivot"]):
			OrcPerformance.pose(name,base,beats,false,dt)
			if not attack_pose.is_empty(): EnemyMelee.apply(name,base,attack_pose,false)
			continue
		var part: Node3D=base[0]
		var phase_offset: float = 0.0 if name.ends_with("L") else PI
		var pulse := float(foe.stride)+phase_offset
		var desired: Vector3=base[1]
		var rot: Vector3=base[2]
		if name.begins_with("Foot"):
			if not grounding.is_empty(): continue
			if not recoil.is_empty():
				var back:=1.0 if name.ends_with("R") else -1.0
				desired.z+=bounce.w*back
				rot.x-=bounce.y*(.65 if back>0 else .42)
			else:
				desired.y+=maxf(0.0,sin(pulse))*.21*run
				desired.z+=cos(pulse)*.27*run
		elif name.begins_with("Hand"):
			rot.x+=-1.42*wind+1.10*released
			desired.y+=.36*wind
			desired.z-=cos(pulse)*.20*run
			if name.ends_with("R"):
				desired.z+=swing*.52-melee_wind*.43
				desired.y+=melee_wind*.23
				rot.x-=1.23*spell_wind
				desired.y+=.32*spell_wind
				rot.x+=swing*1.05-melee_wind*(.78 if foe.family=="bone" else 1.14)
		elif name=="BodyPivot":
			rot.z+=sin(float(foe.stride))*.075*run
			desired.y+=absf(sin(float(foe.stride)))*.07*run
		else:
			rot.x-=swing*.17
		part.position=part.position.lerp(desired,1.0-exp(-26.0*dt))
		part.rotation=rot
		if not attack_pose.is_empty(): EnemyMelee.apply(name,base,attack_pose,false)

	if true_orc:
		if stance: stance.sample(foe,dist,dt,elapsed,range2)
		var relaxed: bool=(recoil.is_empty() and attack_pose.is_empty() and swing<.04 and melee_wind<.04 and
			float(beats.get("impact",0.0))<.035 and released<.02 and float(beats.get("cast",0.0))<.02)
		_woodland_pose(foe,passage,dist,dt,false,relaxed)

	if true_orc and foe.has("actor_attack"): EnemyMelee.close_quarters(foe,elapsed)
	if foe.carries_bow: archers.pose(foe)
	elif foe.thrower: throwers.pose(foe)
	elif foe.family=="mage": hexes.pose(foe)
	if foe.family=="brute": heavy_attacks.spider_pose(foe,dist,dt)
	elif foe.family=="flyer": heavy_attacks.bat_pose(foe,dist,dt)
	if foe.has("skeleton_rig"): foe.skeleton_rig.pose(foe,g,elapsed,dist,dt)
	if hurt and hurt.active: hurt.sample(elapsed)

func _line_clear(from: Vector2,to: Vector2, ignore: String, height: float, tower_aim := false) -> bool:
	if not g.build.storeys.slots.is_empty(): return projectile_clear(_world(from,height),_world(to,height),ignore,"",0.0,tower_aim)
	var steps := ceili(from.distance_to(to)/.32)
	for i in range(1,steps):
		var at := from.lerp(to,float(i)/steps)
		var key := Vector2i(floori(at.x/5.0),floori(at.y/5.0))
		for s in g.buckets.get(key,[]):
			if height>=float(s[5]): continue
			var id: String="" if s[6]==null else str(s[6])
			if id!="" and (int(g.resources[id].hp)<=0 or (tower_aim and g.resources[id].has("hit_height"))): continue
			if g._gap(at,s)<float(s[4])+.04: return false
	for row in g.build.along(from,to):
		if g.build.is_passable(row) or row.hp<=0 or row.id==ignore or row.has("mount") or g.build.storeys.KITS.has(row.type): continue
		var s: Array=g.build.shape(row)
		if height>=float(s[5]): continue
		if g.build._gap_line(from,to,Vector2(s[0],s[1]),Vector2(s[2],s[3]))<float(s[4])+.04: return false
	return true

# Aim queries may see an enemy behind destructible cover. Only the flight
# resolver may spend a point of durability. All other sight checks stay pure.
func tower_blocked(start: Vector3,finish: Vector3,source: String,mount: String,shot: Dictionary) -> bool:
	var hit := {}
	if tower_clear(start,finish,source,mount,0.0,false,hit): return false
	if not hit.is_empty():
		shot.stopped_at = hit.point
		g.scenery.hit(hit.row,source)
	return true

# Only tower fire passes through the hearth. The ignored ID alone cannot
# identify it: hostile projectiles also ignore the tower they are targeting.
func tower_clear(start: Vector3,finish: Vector3,ignore: String,own_deck := "",arc := 0.0,tower_aim := false,contact: Variant = null) -> bool:
	return projectile_clear(start,finish,ignore,own_deck,arc,tower_aim,contact,true)

func projectile_clear(start: Vector3,finish: Vector3,ignore: String,own_deck := "",arc := 0.0,tower_aim := false,contact: Variant = null,tower_shot := false) -> bool:
	var steps:=maxi(2,ceili(start.distance_to(finish)/.24))
	var from:=Vector2(start.x,start.z)
	var to:=Vector2(finish.x,finish.z)
	var candidates: Array=[]
	for row in g.build.along(from,to):
		if g.build.is_passable(row) or row.hp<=0 or row.id==ignore or row.id==own_deck: continue
		var center:=_point(row)
		if g.build._point_gap(center,from,to)>=1.9: continue
		var shape: Array=g.build.shape(row)
		var bottom: float=row.bottom if row.has("bottom") else g.build.mounts.datum(row)
		var top: float=row.get("top",bottom+(PLATFORM.BLOCK_HEIGHT if row.has("mount") or g.build.mounts.RIGS.has(row.type) else float(shape[5])))
		if row.type=="deck": bottom=top-.17
		var radius:=PLATFORM.MOUNT_RADIUS+.03 if row.has("mount") else float(shape[4])+.04
		var a:=Vector2(shape[0],shape[1])
		var b:=Vector2(shape[2],shape[3])
		candidates.append([row, bottom-.03, top+.03, radius, a, b])
	for i in range(1,steps+int(contact!=null)):
		var u:=float(i)/steps
		var point:=start.lerp(finish,u)
		if arc!=0.0: point.y+=(4.0*u*(1.0-u) if contact!=null else sin(u*PI))*arc
		var at:=Vector2(point.x,point.z)
		var tile:=Vector2i(floori(at.x/5),floori(at.y/5))
		for s in g.buckets.get(tile,[]):
			if tower_shot and s.size()>7 and s[7]=="campfire": continue
			var obstacle: Variant = g.resources[s[6]] if s[6]!=null else null
			if obstacle!=null and (obstacle.hp<=0 or (tower_aim and obstacle.has("hit_height"))): continue
			if g._gap(at,s)>=float(s[4])+.04: continue
			var height: float = obstacle.get("hit_height",s[5]) if obstacle!=null and contact!=null else s[5]
			if point.y>=g.ground(at)+height: continue
			if contact!=null and obstacle!=null and obstacle.has("hit_height"):
				contact.row = obstacle
				contact.point = point
			return false
		for hit in candidates:
			if point.y<hit[1] or point.y>hit[2]: continue
			var row: Dictionary=hit[0]
			if row.type=="frame":
				var p:=_point(row)
				for x in [-.78,.78]:
					for z in [-.78,.78]:
						if at.distance_to(p+Vector2(x,z))<.20: return false
			elif row.type=="stairs":
				var surface: float=g.build.storeys.surface(row,at)
				if point.y<=surface+.07 and point.y>surface-.27: return false
			elif row.type=="deck":
				if g.build.storeys.surface(row,at)>-INF: return false
			elif g.build._point_gap(at,hit[4],hit[5])<float(hit[3]): return false
	return true

func _muzzle(row: Dictionary,y: float) -> Vector3:
	return Vector3(row.x,g.build.mounts.datum(row)+y,row.z)

func _can_shoot(row: Dictionary,at: Vector2,foe: Dictionary) -> bool:
	# A raised ballista can clear a nearby wall while the descending bolt
	# still hits an identical wall closer to its target.
	var source := ForgeMotion.muzzle(row,at.direction_to(foe.at))
	var goal: Vector3 = arcade_volley.aim_point(foe)
	return tower_clear(source,goal,row.id,row.get("mount",""),arcade_volley.bolt_arc(source,goal),true)

func _target(row: Dictionary) -> Dictionary:
	var cycle: Dictionary=g.build.upgrades.profile("turret",row.get("branch",""))
	var reach: float=g.build.upgrades.bolt_range(row,cycle)
	if elapsed<float(row.get("eclipse_until",0.0)): reach*=.75
	var nearest := INF
	var target := {}
	var at := _point(row)
	if g.battle_forge:
		var marked: Dictionary=g.battle_forge.combat.marked_target(row,reach)
		if not marked.is_empty() and not arcade_volley.covered(marked) and _can_shoot(row,at,marked):
			return marked
	if horde_kernel:
		var ranked: PackedInt32Array=horde_kernel.ranked_enemies(enemies,at,reach,cycle.flying)
		for i in ranked:
			if arcade_volley.covered(enemies[i]): continue
			if _can_shoot(row,at,enemies[i]): return enemies[i]
		return {}
	for foe in enemies:
		var flying: bool=float(foe.lift)>.67
		if foe.hp<=0 or flying and not cycle.flying: continue
		var distance := at.distance_to(foe.at)
		var score:=distance-(20.0 if flying else 0.0)
		if distance>=reach or score>=nearest: continue
		if arcade_volley.covered(foe): continue
		if _can_shoot(row,at,foe):
			nearest=score
			target=foe
	return target

func _bolt_cycle(row: Dictionary, cycle: Dictionary) -> float:
	var interval:=float(cycle.interval)*(1.0-.09*String(row.get("forge_spares","")).count("B"))
	return g.build.upgrades.firing_interval(row,interval)

func _shot(row: Dictionary, target: Dictionary, _manual: bool) -> void:
	var from := _point(row)
	var to: Vector2=target.at
	var cycle: Dictionary=g.build.upgrades.profile("turret",row.get("branch",""))
	var muzzle := ForgeMotion.fire(row,to-from,elapsed,_bolt_cycle(row,cycle))
	if not muzzle.is_finite(): return
	row.last_shot=elapsed
	row.erase("bolt_tracking")
	if g.battle_forge: g.battle_forge.combat.consume_mark(row,target)
	var extra: String=row.get("forge_spares","")
	var base: int = g.build.upgrades.starter_impact(target,cycle.damage)
	var damage:=roundi((base+7*extra.count("P"))*g.build.upgrades.damage_multiplier(row))
	g.arcade_horde.targets.fired(target,row.id)
	arcade_volley.launch(row,target,muzzle,damage)

func _turrets(dt: float) -> void:
	for row in g.build.records.values():
		if row.type!="turret" or row.hp<=0 or int(row.get("forge_id",0))>3: continue
		ForgeMotion.tick(row,elapsed)
		if row.ammo<=0: continue
		var cycle: Dictionary=g.build.upgrades.profile("turret",row.get("branch",""))
		var at:=_point(row)
		# Keep the selected foe while turning. Twins trading places in a
		# dense crowd shouldn't send the bow back and forth every frame.
		var target: Dictionary=row.get("bolt_tracking",{})
		if not target.is_empty() and g.battle_forge and not g.battle_forge.combat.aim_rules.marks.is_empty():
			# Signal orders override the normal lock, subject to range and cover.
			target=_target(row)
			row.bolt_tracking=target
		if not target.is_empty():
			var reach: float=g.build.upgrades.bolt_range(row,cycle)
			if elapsed<float(row.get("eclipse_until",0.0)): reach*=.75
			if target.hp<=0 or not is_instance_valid(target.node) or at.distance_squared_to(target.at)>=reach*reach \
					or arcade_volley.covered(target) or not _can_shoot(row,at,target):
				target={}
		if target.is_empty():
			target=_target(row)
			row.bolt_tracking=target
		if target.is_empty():
			ForgeMotion.idle(row)
			continue
		if not ForgeMotion.track(row,target.at-at,dt): continue
		if not boss_combat.ready(row, elapsed, _bolt_cycle(row,cycle)): continue
		_shot(row,target,false)

# Seconds without an axe hit before the next stagger and fraction of the
# original push, indexed by threat - 1. The siege clock freezes on pause.
const AXE_RESET := [0.0, 1.1, 1.7, 2.4, 3.2, INF]
const AXE_IMPULSE := [1.0, .60, .40, .25, .15, 0.0]

func _axe_impulse(foe: Dictionary) -> float:
	var threat: int=foe.threat
	var reset: float=AXE_RESET[threat-1]
	var force: float=AXE_IMPULSE[threat-1]
	if reset==0.0 or force==0.0: return force
	# Refresh on every hit so even a slow attacker gets to finish its swing.
	var braced: bool=elapsed<float(foe.get("axe_guard_until",-1.0))
	foe.axe_guard_until=elapsed+reset
	if braced: return 0.0
	# Heavy fighters commit to their wind-up even on the first hit.
	if threat>=4 and (foe.has("hero_swing") or foe.has("actor_attack") or foe.has("heavy_order") or foe.has("wall_order")):
		return 0.0
	return force

# The actor outlives its combat record. Read the actual landing point after the flight.
func _body_landed(node: Node3D, family: String, species: String) -> void:
	if species==BestiaryActor.Mammoth.ID: enemy_fx.glacier(self,node,true)
	g.siege_audio.actors.enemy("land",{"at":Vector2(node.position.x,node.position.z),
		"family":family,"bestiary":species})

# A formation has one AI and shared attack cadence. Every fallen member
# awards its own orb; only the last one releases the route and attack slot.
func casualty(foe: Dictionary, at: Vector2, reward: int) -> void:
	kills+=1
	g.arcade_horde.total_kills+=1
	if g.experience:
		var height:=float(foe.get("hit_height",.93*ThreatRoster.FIELD_SCALE))+float(foe.lift)
		g.experience.orbs.launch(_world(at,height),reward)
	if formations: formations.casualties(foe,at)

# Bosses still fight alone. Keep their time under fire and the value of
# interrupting them in melee. Retain fractions across weak hits / poison.
func tower_impact(foe: Dictionary, amount: int, commit:=false) -> int:
	if foe.get("threat",0)!=6 and not foe.get("warlord",false): return amount
	var points:=amount+int(foe.get("volley_carry",0))
	var size: int=g.arcade_horde.PRESSURE.FORMATION_SIZE
	if commit: foe.volley_carry=points%size
	return points/size

func tower_hit(foe: Dictionary, amount: int, from: Vector2, shove:=true, style:=&"", part:=0, kind:=DamageType.SUPPORT, direct:=true, poison:=false) -> int:
	return _damage(foe,tower_impact(foe,amount,true),from,shove,style,part,kind,direct,poison,false,true)

# Return the impact actually absorbed by plate and health before a possible
# resurrection. Hits on armour count for feedback, hero charge and records.
func _damage(foe: Dictionary, amount: int, from: Vector2, shove := true, axe_style := &"", axe_part := 0, number_kind := DamageType.SUPPORT, direct := true, poison_tick := false, hero_axe := false, artillery := false, slot:=Infantry.AREA) -> int:
	if foe.hp<=0 or amount<=0: return 0
	if direct and foe.has("forge_shell"):
		foe.erase("forge_shell")
	# A landed hero strike opens the boss to allied fire for a short window.
	if foe.get("threat",0)==6:
		if hero_axe: boss_combat.disrupt(self,foe)
		if boss_combat.disrupted(foe,elapsed): amount=roundi(amount*boss_combat.VULNERABLE)
	# Apply vulnerability once at the common damage entry, before shields.
	if foe.get("forge_burn",0.0)>elapsed:
		amount+=FORGE_BALANCE.fire_bonus(foe,amount,direct,elapsed)
	amount=RALLY.absorb(foe,amount,elapsed)
	if amount<=0: return 0
	var contact: Vector2=foe.at
	var before:=int(foe.hp)+int(foe.get("plate",0))
	if slot!=Infantry.AREA and foe.has("squad"):
		if slot>=0: contact=foe.formation[slot]
		amount=mini(amount,foe.squad.body_hp(foe,slot)+int(foe.get("plate",0)))
	var injury: int=g.arcade_horde.PRESSURE.EVENTS.absorb(foe,amount) if foe.has("plate") else amount
	var hp_before:=int(foe.hp)
	foe.hp=maxi(0,hp_before-injury)
	var dealt:=mini(before,amount)
	RALLY.revive(foe,elapsed)
	if foe.has("squad") and injury>0:
		foe.squad.hit(self,foe,hp_before-int(foe.hp),from if slot==Infantry.AREA else contact,slot)
		# Reinforcements keep the front line striking until it thins out.
		if foe.units>0 and foe.units<4:
			damage_rates[foe.id]=foe.full_rates*int(2+foe.units)/6
	if g.battle_forge: g.battle_forge.combat.resonance.received(foe,before,amount)
	if foe.hp>0 and direct: g.siege_audio.actors.enemy("hurt",foe)
	if foe.get("arcade_elite",false):
		g.arcade_horde.warlord.check_fury(g)
		g.arcade_horde.updated=-10.0
	var promoted: bool=slot==Infantry.POINT and contact!=foe.at
	if is_instance_valid(g.damage_type):
		if not poison_tick and slot<0 and not promoted: g.hit_flash.strike(foe,g.now)
		var lift: float=foe.lift
		var height:=DamageType.crown(foe)
		var kind:=number_kind if axe_style==&"" else DamageType.HEAVY if axe_style==&"overhead" and axe_part==0 else DamageType.STRIKE
		# Two contacts in the same squad should show two numbers.
		var target:=StringName("%s/%d"%[foe.id,slot]) if slot>=0 else StringName(foe.id)
		g.show_damage(target,_world(contact,lift+height),dealt,kind)
	# A hit on a follower must not throw or interrupt the squad leader.
	if slot>=0: return dealt
	if promoted: shove=false
	# Frequent venom ticks must not repeatedly cancel attacks or replay a hit.
	# Lethal ticks still follow the normal death, rewards and cleanup path.
	if poison_tick and foe.hp>0: return dealt
	# Faster volleys must not pin a boss outside its casting range, or
	# refresh the same interrupted wind-up on every bolt of a rapid burst.
	if artillery and foe.hp>0:
		if foe.threat==6 or foe.warlord or elapsed<float(foe.get("brace_until",0.)): return dealt
		if shove: foe.brace_until=elapsed+.40
	# Artillery also uses axe recoil profiles. Only the hero's own combo
	# grants poise. Keep damage feedback, but leave the current attack and
	# any existing control effect untouched, including the animation.
	var impulse:=_axe_impulse(foe) if hero_axe and foe.hp>0 else 1.0
	if impulse==0.0: return dealt
	if g.engineering: impulse*=g.engineering.lab.impact(foe)
	var axe_recoil: Dictionary={}
	if axe_style!=&"" and shove and EnemyMelee.biped(foe) and not foe.has("gust") and float(foe.lift)<.15:
		var direction:=from.direction_to(foe.at)
		if direction.is_zero_approx(): direction=Vector2.DOWN.rotated(-float(foe.node.rotation.y))
		axe_recoil=EnemyMelee.recoil(foe,axe_style,direction,axe_part,elapsed)
		axe_recoil.speed*=impulse
		axe_recoil.height*=sqrt(impulse)
		foe.erase("walk")
	if OrcPerformance.orc(foe):
		var facing:=Vector2.UP.rotated(-float(foe.node.rotation.y))
		var direction:=from.direction_to(foe.at)
		foe.impact_cue=Vector3(elapsed,clampf(amount/46.0,.22,1.0)*(1.0 if shove else .7),clampf(direction.dot(Vector2(-facing.y,facing.x)),-1.0,1.0))
		var close: bool=g.position_xz.distance_squared_to(foe.at)<400.0
		if direct and foe.parts.has_all(["HeadPivot","BodyPivot"]) and (close or (is_instance_valid(g.cam) and g.cam.is_position_in_frustum(foe.node.global_position))):
			var acting: OrcHitActing=foe.get("hurt_acting")
			if not acting:
				acting=OrcHitActing.new()
				acting.bind(foe)
				foe.hurt_acting=acting
			acting.begin(elapsed,foe.impact_cue.y,foe.impact_cue.z,axe_style==&"overhead" or number_kind==DamageType.HEAVY,close)
			acting.sample(elapsed)
	if foe.has("raid") and is_instance_valid(tide_fx):
		var near: bool=g.position_xz.distance_squared_to(foe.at)<529.0
		if near:
			var heavy_hit:=shove and amount>=38
			var tone:=Color("#fff1a4") if heavy_hit else Color("#e9ad67")
			tide_fx.pulse(arcade_volley.aim_point(foe,1.04),tone,1.18 if heavy_hit else .91 if foe.hp<=0 else .59,heavy_hit)
	var heavy_hit: bool=foe.hp==0 or axe_style==&"overhead" or (shove and direct)
	archers.interrupt(foe)
	heavy_attacks.interrupt(foe,heavy_hit)
	if foe.family=="guardian": foe.node.react(elapsed,foe.hp==0,heavy_hit)
	_interrupt_orc(foe)
	if foe.has("bat_hunt") and not foe.bat_hunt.done:
		foe.erase("bat_hunt")
		g.events.append({"kind":"batHuntInterrupted","source":foe.id})
	if foe.has("throw_order"): throwers.abort(foe,"hit")
	interrupt_hex(foe)
	if foe.has("bestiary") and foe.hp>0:
		var strength := clampf(amount/42.0,.32,1.0)*(1.0 if shove else .72)
		foe.node.hurt(elapsed,from.direction_to(foe.at),strength)
	if foe.hp==0:
		if foe.has("siege_target"): g.arcade_horde.targets.release(foe)
		if g.battle_forge: g.battle_forge.combat.foe_down(foe)
		if not foe.get("lab",false):
			kills+=1
			var reward: int=foe.squad.reward_left if foe.has("squad") else foe.get("reward",0)
			if g.experience: g.experience.launch(arcade_volley.aim_point(foe),foe.threat,reward)
			g.arcade_horde.award(foe)
		g.events.append({"kind":"foeDown","id":foe.id,"threat":foe.threat,"at":foe.at,"family":foe.family,"bestiary":foe.get("bestiary","")})
		var node: Node3D=foe.node
		var fall: EnemyFall
		if DisplayServer.get_name()!="headless" and foe.family!="guardian":
			var energy:=clampf(amount/95.0,.37,1.45)*(1.0 if shove else .58 if direct else .0)
			fall=EnemyFall.new(g,foe,from.direction_to(foe.at),energy,axe_recoil,elapsed)
		if foe.has("bestiary"):
			node.die(_body_landed.bind(node,foe.family,foe.bestiary),fall)
			return dealt
		if DisplayServer.get_name()=="headless":
			node.queue_free()
			return dealt
		var landed := _body_landed.bind(node,foe.family,"")
		node.set_meta("trial_effect",true)
		for title in node.find_children("*","Label3D",true,false): title.hide()
		var collapse := node.create_tween()
		if foe.family=="guardian":
			collapse.tween_interval(node.player.current_animation_length+.10)
			# BodyPivot reaches the ground on frame 27 of Collapse, before it settles.
			collapse.parallel().tween_callback(landed).set_delay(27.0/30.0)
		else:
			collapse.tween_method(fall.sample,0.0,1.0,fall.landing)
			collapse.parallel().tween_callback(landed).set_delay(fall.contact*fall.landing)
			collapse.tween_interval(.12)
		Departure.finish(collapse,node,1.65 if foe.family=="guardian" else foe.silhouette_radius*1.58)
	else:
		if not axe_recoil.is_empty():
			foe.erase("actor_attack")
			foe.axe_recoil=axe_recoil
			foe.stun=axe_recoil.duration
			foe.push=Vector2.ZERO
			g.events.append({"kind":"enemyRecoil","id":foe.id,"style":axe_style,"at":foe.at,
				"duration":axe_recoil.duration,"height":axe_recoil.height})
		elif shove and not foe.has("axe_recoil"):
			foe.stun=.205
			foe.push=from.direction_to(foe.at)*(3.9*impulse)
		if not foe.has("raid"): g._chips(foe.at,"stone")
	return dealt

# Test each body against the actual swing, including obstruction and height.
# The target limit is shared by all ranks and squads in this swing.
func melee_contacts(from: Vector2, dir: Vector2, move: Dictionary, air: float) -> Array[Dictionary]:
	const Forms = preload("res://scenes/hero/techniques.gd")
	var center:=from+dir*float(move.get("center",0.))
	var hits: Array[Dictionary]=[]
	for foe in enemies:
		if foe.hp<=0: continue
		var flying: bool=foe.family=="flyer"
		if not flying and (air>.55 or float(foe.lift)>air+.67): continue
		var followers: int=foe.formation.size() if foe.has("squad") else 0
		for slot in range(Infantry.POINT,followers):
			var at: Vector2=foe.at if slot==Infantry.POINT else foe.formation[slot]
			if not Forms.contains(move,at-from,dir): continue
			if flying:
				var hand:=_world(from,air+1.05*g.MAIN.ACTOR_SCALE)
				var body:=_world(at,foe.lift+foe.hit_height)
				if hand.distance_squared_to(body)>float(move.reach)*float(move.reach) or not projectile_clear(hand,body,""): continue
			elif not _line_clear(from,at,"",.78): continue
			hits.append({"foe":foe,"slot":slot,"at":at,"distance":center.distance_squared_to(at)})
	hits.sort_custom(func(a,b): return a.distance<b.distance)
	return hits

func melee_hit(hit: Dictionary, amount: int, from: Vector2, kind: StringName, style:=&"", part:=0) -> int:
	return _damage(hit.foe,amount,from,true,style,part,kind,true,false,style!=&"",false,hit.slot)

func axe(heading: float, style:=&"", move:Dictionary={}) -> int:
	const Forms = preload("res://scenes/hero/techniques.gd")
	last_axe_impacts.clear()
	if phase!="wave": return 0
	if style==&"" and "strike_style" in g.hero_motion:
		style=StringName(g.hero_motion.strike_style)
	if not EnemyMelee.NAMES.has(style): style=&"side"
	if move.is_empty(): move=Forms.STEPS[Forms.AXE][-1 if style==&"overhead" else 0]
	var from: Vector2=g.position_xz
	var hits:=melee_contacts(from,Vector2.UP.rotated(-heading),move,g.air)
	var count:=mini(move.damage.size(),hits.size())
	hits.resize(count)
	# Rank damage by proximity, then resolve high indices first. Death
	# removes a slot, and a fallen leader can promote any remaining rank.
	for i in count: hits[i].part=i
	hits.sort_custom(func(a,b): return a.slot>b.slot)
	last_axe_impacts.resize(count)
	var power:=float(move.get("power",1.))
	for hit in hits:
		var i: int=hit.part
		var foe: Dictionary=hit.foe
		var before:=int(foe.hp)
		var amount:=roundi(float(move.damage[i])*power)
		var at: Vector2=hit.at
		var height: float=foe.lift+float(foe.get("hit_height",.83*ThreatRoster.FIELD_SCALE))
		var dealt:=melee_hit(hit,amount,from,DamageType.SUPPORT,style,i)
		last_axe_impacts[i]={"at":at,"family":foe.family,"remaining_hp":foe.hp,"id":foe.id,"height":height,"actual_damage":dealt}
		g.events.append({"kind":"axeHit","weapon":move.get("weapon",Forms.AXE),"target":foe.id,"hp_before":before,"hp":foe.hp,"damage":amount,"style":style,"at":at})
	return count

func _special_attack_near(foe: Dictionary) -> bool:
	# The native kernel is for marching only. Hand the final step to the
	# same contact solver on every platform, including long-reach actors.
	var at: Vector2=foe.at
	var radius:=float(foe.melee_reach)+.20
	if at.distance_squared_to(g.position_xz)<radius*radius or at.length_squared()<(foe.hearth_reach+.20)*(foe.hearth_reach+.20): return true
	if not g.build.records.is_empty():
		if foe.wall_reach+1.4>g.build.QUERY_PAD or not g.build.nearby(at).is_empty(): return true
	if foe.has("native_march"):
		if foe.has("ranged_order") or foe.has("hex_order") or elapsed<float(foe.get("charge_until",0.0)): return true
		if ranged.PROFILES.has(foe.bestiary) and elapsed>=maxf(foe.next,foe.get("ranged_ready",0.0)): return true
	if foe.carries_bow:
		return foe.has("bow_order") or Vector2(foe.at).distance_squared_to(g.position_xz)<archers.RANGE*archers.RANGE
	if foe.family=="brute":
		return foe.has("heavy_order") or elapsed<float(foe.get("heavy_recover",0.0)) or Vector2(foe.at).distance_squared_to(g.position_xz)<9.0
	return false

func tick(dt: float) -> void:
	if phase!="wave": return
	elapsed+=dt
	boss_combat.begin_tick()
	if not g.arcade_horde.auto_spawn: held_spawns+=dt
	g.arcade_horde.refresh_pressure()
	if phase=="victory": return
	if is_instance_valid(tide_fx): tide_fx.tick(dt)
	var cap := int(opening.cap)
	if horde_render:
		if wave!=_prepared_wave:
			_prepared_wave=wave
			_prepared_count=0
		_prepared_count=BestiaryActor.prepare(opening.queue,maxi(spawn_index,_prepared_count),elapsed-departure_delay+4.0)
	var remaining_burst: int=opening.get("maxBurst",1000)
	if not g.arcade_horde.auto_spawn:
		# Preserve time to the next dispatch, without a backlog when resuming.
		departure_delay+=dt
		remaining_burst=0
	elif g.arcade_horde.break_left>0:
		# The live cap may have delayed a pack. Do not let it leak into
		# the break when a death frees a slot. The next wave has a new queue.
		remaining_burst=0
	enemies=enemies.filter(func(e): return e.hp>0)
	while remaining_burst>0 and spawn_index<opening.queue.size() and elapsed+.000001>=float(opening.queue[spawn_index].startAt)+departure_delay:
		# A full field pauses only the front of the queue. Leave later
		# departures on time and drain the backlog at most maxBurst per tick.
		if enemies.size()>=cap: break
		var entry: Dictionary=opening.queue[spawn_index]
		if not _spawn(entry):
			# A packed gate must not block every other front for the rest
			# of the wave. Retry on the same side without losing the actor.
			if entry.has("gate") and is_instance_valid(g.raid_forest):
				entry.gate=g.raid_forest.next_gate(entry.gate)
			departure_delay+=.15
			break
		spawn_index+=1
		remaining_burst-=1
	_sample_crowd()
	Infantry.spread(self,rank_cells)
	motion.begin(enemies)
	planning_steps=true
	# In a packed wave concentrate the common infantry's secondary motion
	# around each player (full to 8 m, fade by 11 m). Keep ranged cues.
	_detail_scale2=lerpf(1.0,7.5,smoothstep(55,145,enemies.size()))
	_detail_edge=Vector2.ZERO
	var camera: Camera3D=g.cam
	if camera and camera.projection==Camera3D.PROJECTION_ORTHOGONAL:
		var screen:=camera.get_viewport().get_visible_rect().size
		var extent:=screen.y if camera.keep_aspect==Camera3D.KEEP_HEIGHT else screen.x
		_view_space=camera.get_camera_transform().affine_inverse()
		_detail_edge=screen*(camera.size*.5/maxf(extent,1.0))+Vector2(1.7,1.7)
	raid_path_budget=3
	if horde_kernel:
		horde_kernel.obstacles(g.build.records,g.position_xz,not g.crew.local_player and g.build.storeys.slots.is_empty())
	var has_rocks: bool=g.battle_forge and not g.battle_forge.combat.stones.is_empty()
	for foe in enemies:
		if foe.hp<=0 or fire<=0: continue
		if foe.has("bestiary") and boss_combat.step(self, foe, dt): continue
		RALLY.maintain(foe,elapsed)
		if foe.has("forge_ice") and foe.forge_ice<=elapsed: foe.erase("forge_ice")
		if foe.has("forge_time"): _slow_attack(foe,dt)
		if foe.has("forge_sheep") and _flee_as_sheep(foe,dt): continue
		if foe.get("raid_link",false):
			# Keep the approach brisk across Frontier, easing back to combat
			# speed before the formation reaches the player's defenses.
			var distance: float=foe.at.length()
			var approach:=1.0+.65*smoothstep(23.0,70.0,distance)
			if foe.raid.has("opening_rush"):
				approach+=foe.raid.opening_rush*smoothstep(14.0,33.0,distance)
			var pace: float=foe.raid_base_pace*approach
			if foe.has("approach_pace"):
				pace=lerpf(foe.raid_base_pace,foe.approach_pace,smoothstep(13.,20.,distance))
			foe.raid.raid_pace=pace
		_guide(foe)
		if horde_kernel and not foe.has("forge_ice") and (foe.has("native_gait") or foe.has("native_march")) and not foe.has("siege_target") and not foe.has("arcade_detour") and not _special_attack_near(foe) and (not has_rocks or g.battle_forge.combat.blocking_stone(foe.at,foe.tower_reach+.2).is_empty()):
			var target: Vector2=foe.goal
			foe.goal=_lane_target(foe,target)
			var step: Vector3=horde_kernel.advance(foe,dt,raid_leads)
			foe.goal=target
			if step.z>=0:
				var mode:=StepMode.MARCH if foe.has("raid") and foe.family!="flyer" else StepMode.FREE
				_pose(foe,Vector2(step.x,step.y),step.z,dt,mode)
				continue
		_enemy(foe,dt)
	planning_steps=false
	if fire<=0:
		phase="lose"
		g.arcade_horde.targets.reset()
		g.experience.orbs.clear_flights()
		_clear_raid_fx()
		rifts.reset()
		heavy.reset()
		roller.prepare()
		throwers.reset()
		hexes.reset()
		traps.reset()
		g._say(LANG.t("Костёр погас. Esc — пауза"))
		return
	boss_combat.apply(g.build.records, dt)
	traps.tick()
	roller.tick()
	throwers.tick()
	hexes.tick()
	archers.tick()
	ranged.tick()
	arcade_volley.tick(dt)
	_turrets(dt)
	heavy.tick(dt)
	g.arcade_horde.targets.artillery()
	if g.battle_forge:
		g.battle_forge.combat.tick()
	enemies=enemies.filter(func(e): return e.hp>0)
	rifts.tick()
	if spawn_index==opening.queue.size() and enemies.is_empty() and throwers.shots.is_empty() and hexes.shots.is_empty() and archers.shots.is_empty() and ranged.shots.is_empty() and ranged.poison.is_empty():
		_cleared()
