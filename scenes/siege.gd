extends Node3D
## Live Normal siege. Authored routes seed the native horde director.
const HordeDirector = preload("res://scenes/horde_director.gd")
const Tide = preload("res://scenes/orc_tide.gd")
const TideArt = preload("res://scenes/orc_tide_art.gd")
const TideLocomotion = preload("res://scenes/orc_tide_locomotion.gd")
const OrcPerformance = preload("res://scenes/orc_performance.gd")
const EnemyMelee = preload("res://scenes/enemy_melee.gd")
const DamageType = preload("res://scenes/damage_type.gd")
const ForgeMotion = preload("res://scenes/forge_motion.gd")
const RunicGuardian = preload("res://scenes/runic_guardian.gd")
const OrcHitActing = preload("res://scenes/orc_hit_acting.gd")
const WoodlandMotion = preload("res://scenes/woodland_motion.gd")
var tide_fx: Node3D
var arcade_volley: Node3D
const REFERENCE := "res://data/normal-campaign.json"
const LIMIT := 18.0
const CYCLE := 1.05
const BOLT_DAMAGE := 36
const VOLLEY_WINDOW := 2.65
const SERVICE_RANGE := 3.5
const BOLT_LIFT := 1.49
const MOTION_PARTS := ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]
var g: Node3D
var db: Dictionary
var campaign: Dictionary
var opening: Dictionary
var wave := 1
var departure_delay := 0.0
var active_portals := {}
var perimeter_sources := {}
var damage_remainders := {}
var last_clear := {}
const REWARD_READOUT_SECONDS := 8.0
var latest_breach := {}
var breach_marker: Label3D
var flank_order := {}
var warning := ""
var warning_until := 0.0
var cast := {}
var horde_render: Node3D
var horde_kernel: RefCounted
var horde_terrain: PackedFloat64Array
const HORDE_EXTENSION := "res://native/bin/ember_horde.gdextension"
var phase := "prep"
var elapsed := 0.0
var fire := 300
var spawn_index := 0
var first_rig := ""
var first_shot := false
var first_window_end := -1.0
var kills := 0
var enemies: Array = []
var last_axe_impacts: Array[Dictionary] = []
var paths := AStarGrid2D.new()
var nav_ready := false
const CROWD_CELL := 1.8
var crowd := {}
var tide_leads := {}
var raid_leads := {}
var raid_path_budget := 3
var heavy: Node3D
var traps: Node
var roller: Node3D
var throwers: Node3D
var hexes: Node3D
var rifts: Node3D
var archers: Node3D
var heavy_attacks: Node3D

func setup(live: Node3D) -> void:
	g=live
	if g.arcade_horde:
		arcade_volley=preload("res://scenes/arcade_volley.gd").new()
		add_child(arcade_volley)
		arcade_volley.setup(g,self)
	db=JSON.parse_string(FileAccess.get_file_as_string(REFERENCE))
	# db belongs to this session. Native and script motion read the same speed.
	for stats: Dictionary in db.stats.values(): stats.speed*=.5
	db.stats.guardian=db.stats.champion.duplicate()
	db.stats.guardian.merge({"hp":RunicGuardian.HP,"damage":14,"radius":.60,"speed":RunicGuardian.SPEED,"interval":1.95,"reach":.84},true)
	campaign=db.maps[g.map_id]
	opening=_wave_plan(wave)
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
	heavy_attacks=preload("res://scenes/enemy_heavy_attacks.gd").new()
	add_child(heavy_attacks)
	heavy_attacks.setup(g,self)
	fire=int(campaign.fire)
	var stash: Node3D=load("res://assets/enemy-cast.glb").instantiate()
	add_child(stash)
	stash.hide()
	for node in stash.find_children("Foe_*","Node3D",true,false):
		cast[String(node.name).trim_prefix("Foe_")]=node
	if not ClassDB.class_exists("EmberCrowd") and FileAccess.file_exists(HORDE_EXTENSION):
		GDExtensionManager.load_extension(HORDE_EXTENSION)
	if ClassDB.class_exists("EmberCrowd") and not OS.get_cmdline_user_args().has("--script-horde"):
		horde_kernel=ClassDB.instantiate("EmberCrowd")
		horde_terrain=PackedFloat64Array(g.data.ground)
		if DisplayServer.get_name()!="headless" and not Engine.is_editor_hint() and not OS.get_cmdline_user_args().has("--default-cpu"):
			horde_kernel.prefer_game_cores()
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--individual-meshes"):
		horde_render=preload("res://scenes/horde_render.gd").new()
		horde_render.accelerated=horde_kernel!=null
		add_child(horde_render)
		for key: String in cast:
			if key.begins_with("_runner_orc__") or key in ["_champion_orc__","_brute_spider__","_flyer_bat__","forest_skeleton_orc___"]:
				horde_render.prepare(cast[key],stash,_motion_parts(cast[key]))

func _wave_plan(number: int) -> Dictionary:
	var slot := number-1
	if slot>=campaign.waves.size():
		var origin := int(db.cycle.start)
		slot=origin-1+posmod(number-origin,int(db.cycle.length))
	return HordeDirector.plan(campaign.waves[slot],number)

# Integer units of 1/400 HP per target. An in-flight spell keeps its
# original damage scale after its caster has left the enemy list.
func incoming_damage(source: String, victim: String, amount: int) -> int:
	if not perimeter_sources.has(source) or amount<=0: return amount
	var ratio: int=(245 if victim.begins_with("building:") else 112) if g.arcade_horde else HordeDirector.baseline(wave)
	var units:=int(damage_remainders.get(victim,0))+amount*ratio
	damage_remainders[victim]=units%HordeDirector.TOTAL
	return units/HordeDirector.TOTAL

func front_label() -> String:
	if is_instance_valid(g.raid_forest): return "Со всех сторон"
	return _portal_name(int(opening.queue[0].portal)) if not opening.queue.is_empty() else "—"

func _portal_name(index: int) -> String:
	match String(g.data.meta.portals[index].id):
		"north": return "Север"
		"south": return "Юг"
		"west": return "Запад"
		"east": return "Восток"
	return "Портал"

func begin() -> bool:
	if phase!="prep": return false
	# Guarded treasure and other static props are registered after Siege.setup.
	if horde_kernel: horde_kernel.index_world(g.buckets)
	if is_instance_valid(g.day_cycle): g.day_cycle.enter_night()
	if g.creator: g.creator.start()
	phase="wave"
	archers.reset()
	heavy_attacks.reset()
	traps.reset()
	roller.prepare()
	throwers.reset()
	hexes.reset()
	elapsed=0.0
	departure_delay=0.0
	spawn_index=0
	kills=0
	active_portals.clear()
	perimeter_sources.clear()
	damage_remainders.clear()
	rifts.reset()
	latest_breach.clear()
	flank_order.clear()
	first_rig=""
	first_shot=false
	first_window_end=-1.0
	warning=""
	warning_until=0.0
	opening=g.arcade_horde.plan(wave) if g.arcade_horde else g.creator.plan() if g.creator else g.fort_test.scenario.opening if g.fort_test else _wave_plan(wave)
	if g.arcade_horde: elapsed=float(opening.started_at)
	if (opening.has("packets") or g.fort_test and g.fort_test.orc_tide) and DisplayServer.get_name()!="headless":
		tide_fx=preload("res://scenes/orc_tide_fx.gd").new()
		add_child(tide_fx)
		tide_fx.setup()
	for row in g.build.records.values():
		row.erase("last_shot")
		row.erase("aim_again")
		row.erase("forge_probe")
		if not g.arcade_horde and not g.creator and wave==1 and first_rig=="" and row.type=="turret" and int(row.get("forge_id",0))<=3 and row.hp>0 and row.ammo>0:
			first_rig=row.id
	if g.arcade_horde:
		for portal in opening.routes: _open_portal(portal)
	else:
		_open_portal(int(opening.queue[0].portal))
	rifts.tick()
	g.events.append({"kind":"waveOpen","wave":wave})
	g._say("Орки выходят из леса" if g.arcade_horde else "Осада с четырёх сторон" if g.tactical_siege() else "Волна %d · %s"%[wave,front_label()])
	return true

func _open_portal(index: int) -> void:
	if active_portals.has(index): return
	active_portals[index]=true
	g.events.append({"kind":"portalOpen","portal":String(g.data.meta.portals[index].id),"wave":wave})

func _supplies(number: int) -> Dictionary:
	if number<=campaign.supplies.size(): return campaign.supplies[number-1]
	var n := mini(5,floori(float(number-3)/2.0))
	return {"wood":7+n,"stone":6+n,"shard":2 if number%3==0 else 1}

func _clear_raid_fx() -> void:
	archers.reset()
	heavy_attacks.reset()
	if g.battle_forge: g.battle_forge.combat.reset()
	if arcade_volley: arcade_volley.reset()
	if not is_instance_valid(tide_fx): return
	tide_fx.hide()
	tide_fx.queue_free()
	tide_fx=null

func _cleared() -> void:
	# A lab-only rehearsal may be interrupted by a kill or "clear test actors".
	# Its empty queue is not an earned wave and must not grant rewards.
	if is_instance_valid(g.engineering) and g.engineering.breach and g.engineering.breach.intercept_empty_wave(): return
	if g.arcade_horde: return
	_clear_raid_fx()
	var reward := _supplies(wave)
	var before := fire
	for key in ["wood","stone","shard"]: g.stock[key]+=int(reward[key])
	fire=mini(int(campaign.maxFire),fire+50)
	last_clear={"wave":wave,"kills":kills,"reward":reward,"fire_before":before,"fire_after":fire,"at":g.now}
	g.events.append({"kind":"waveCleared","wave":wave,"reward":reward,"fire":fire})
	wave+=1
	if g.field_stones: g.field_stones.renew()
	roller.prepare()
	opening=_wave_plan(wave)
	phase="prep"
	if is_instance_valid(g.day_cycle): g.day_cycle.wave_cleared()
	rifts.reset()
	heavy.reset()
	nav_ready=false


func _point(row: Dictionary) -> Vector2:
	return Vector2(row.x,row.z)

func _yaw(forward: Vector2) -> float:
	return -atan2(forward.x,-forward.y)

func _world(at: Vector2, height: float) -> Vector3:
	return Vector3(at.x,g.ground(at)+height,at.y)

func _static_at(at: Vector2, pad: float) -> bool:
	var key := Vector2i(floori(at.x/5.0),floori(at.y/5.0))
	for shape in g.buckets.get(key,[]):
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
	return parts

func _spawn(entry: Dictionary) -> void:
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
			if not forest.is_empty():
				spawn=forest.start
				if g.arcade_horde:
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
	if entry.has("tide_lane"):
		to_center=Tide.DIRECTIONS[portal]
		across=Vector2(-to_center.y,to_center.x)
		spawn=Tide.emergence(entry)
		# Authored scenery can intersect the outer rows. Shift a blocked
		# entrant forwards before placement instead of spawning inside a tree.
		for tries in range(10):
			if not _static_at(spawn,.45): break
			spawn-=to_center*.52
		goal=Tide.wall_target(entry)
	var family := String(entry.type)
	var palettes := ["Moss","Crest","Slate","Ash","RedAsh","CreamCrest"]
	var model_key: String = "_runner_orc__"+palettes[rank%palettes.size()]
	match family:
		"brute": model_key="_brute_spider__"
		"champion": model_key="_champion_orc__"
		"flyer": model_key="_flyer_bat__"
	if entry.get("bone",false):
		model_key="forest_skeleton_orc___"
		family="bone"
	elif entry.get("mage",false):
		model_key="_runner_orc_mage_CreamCrest"
		family="mage"
	var stats: Dictionary=db.stats.get(family,db.stats.runner)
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
		stats=stats.duplicate()
		stats.damage=42 if entry.get("arcade_elite",false) else 25
		stats.interval=1.8
	var src: Node3D=cast.get(model_key)
	if not guardian and not is_instance_valid(src):
		push_error("Missing native siege model: "+model_key)
		return
	var parts := {}
	var model: Node3D
	if guardian: model=RunicGuardian.new()
	else: model=horde_render.spawn(src,parts) if horde_render else src.duplicate(0)
	add_child(model)
	model.position=_world(spawn,0)
	model.rotation.y=_yaw(spawn.direction_to(forest.get("neck",goal)))
	if parts.is_empty() and not guardian: parts=_motion_parts(model)
	var foe := {"id":"w%d-foe-%d"%[wave,spawn_index+1],"at":spawn,"goal":goal,
		"hp":int(entry.get("hp",db.mage.hp if family=="mage" else stats.hp)),"type":entry.type,
		"family":family,"warlord":warlord,"arcade_elite":entry.get("arcade_elite",false),"max_hp":int(entry.get("hp",db.mage.hp if family=="mage" else stats.hp)),"carries_bow":not guardian and model_key.ends_with("__Crest"),"thrower":entry.get("thrower",false),"shard":entry.get("shard",false),"stats":stats,"node":model,"parts":parts,"strike":-1.0,"next":0.0,
		"march_id":spawn_index,"stride":float(spawn_index)*.173,"lift":2.5 if family=="flyer" else 0.0,"dive":-9.0,
		"hex_end":-1.0,"hex_next":0.0,"hex_target":{},
		"route":PackedVector2Array(),"point":0,"stuck":0.0,"replan":0.0,"stun":0.0,"push":Vector2.ZERO}
	if entry.has("lab_tag"):
		foe.lab=true
		foe.id="lab-%d"%int(entry.lab_tag)
		foe.march_id=1000000+int(entry.lab_tag)
		foe.stride=fposmod(int(entry.lab_tag)*2.399963,TAU)
	if entry.has("raid_pack"):
		foe.raid=entry
		foe.raid_link=family!="flyer"
		foe.raid_axis=to_center
		if not forest.is_empty() and family!="flyer":
			foe.route=forest.path
			foe.forest_edge=(forest.leave as Vector2).dot(to_center)
		foe.stride=fposmod(float(spawn_index)*2.399963,TAU)
		if family in ["orc","runner"] and not foe.thrower:
			var scale_step := .9+.18*(.5+.5*sin(float(entry.raid_slot)*1.71+float(entry.raid_pack)))
			model.scale*=Vector3(scale_step,scale_step,scale_step)
	if entry.has("tide_lane"):
		foe.tide=true
		foe.profile=entry
		foe.stride=float(entry.step_phase)
		foe.next=.12+.31*float(entry.tempo)
		var bulk: float=entry.bulk
		if family=="champion": model.scale*=Vector3(1.19,1.18,1.13)
		elif family=="mage": model.scale*=Vector3(.92,1.10,.92)
		elif foe.thrower: model.scale*=Vector3(1.11,1.025,1.10)
		else: model.scale*=Vector3(lerpf(.88,1.105,bulk),lerpf(.88,1.095,bulk),lerpf(.92,1.10,bulk))
		if is_instance_valid(tide_fx):
			if entry.standard and parts.has("HandL"):
				var flag:=TideArt.standard(parts.HandL[0],rank)
				foe.flag=flag.get_child(flag.get_child_count()-1)
			if rank%9==0:
				tide_fx.pulse(_world(spawn,.08),Color("#8aeaf4"),.8,rank==0)
	foe.body_radius=maxf(.44,float(stats.radius)+.045)
	if warlord:
		model.scale*=1.38 if entry.get("arcade_elite",false) else 1.18
		foe.body_radius=maxf(.82,foe.body_radius)
		if DisplayServer.get_name()!="headless":
			var title:=Label3D.new()
			title.text="Вождь Орды"
			title.font_size=42
			title.outline_size=8
			title.pixel_size=.007
			title.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			title.modulate=Color("#ffd17a")
			model.add_child(title)
			title.position=Vector3.UP*2.52
	foe.march_axis=spawn.direction_to(goal)
	foe.probe_at=elapsed+.013*(spawn_index%17)
	var slot:=int(entry.get("raid_slot",rank%5))
	var variation:=fposmod((spawn_index+1)*.61803398875,1.0)-.5
	foe.march_lane=clampf((2-slot)*1.48+variation*1.35,-3.6,3.6)
	if horde_kernel and family in ["runner","orc","champion","bone","brute"] and not foe.thrower and not foe.has("profile"):
		var gait: RefCounted=ClassDB.instantiate("EmberGait")
		var tag:=OrcPerformance.role(foe)
		var habit: Vector4=OrcPerformance.HABITS[posmod(int(foe.march_id)*29,OrcPerformance.HABITS.size())]
		if gait.setup(foe,horde_terrain,int(g.data.meta.limit),OrcPerformance.PROFILES[tag],OrcPerformance.WEIGHT[tag],habit):
			foe.native_gait=gait
	enemies.append(foe)
	if foe.get("lab",false): return
	if foe.arcade_elite: g.events.append({"kind":"arcadeBoss","id":foe.id,"wave":wave})
	_open_portal(portal)
	var gate:=int(entry.get("gate",portal))
	if entry.has("gate") and is_instance_valid(g.raid_forest):
		perimeter_sources[foe.id]=true
		if gate%4!=portal: gate=portal
	rifts.first_arrival(gate,elapsed,spawn)
	g.events.append({"kind":"spawn","portal":p.id,"id":foe.id,"type":foe.type,"family":family,"hp":foe.hp,"wave":wave,"at":spawn,
		"gate":gate,"packet":entry.get("raid_pack",-1),"formation":entry.get("raid_style",""),"time":elapsed,
		"forest":not forest.is_empty()})
	if not forest.is_empty() and int(entry.raid_slot)==0:
		g.events.append({"kind":"forestPacket","route":p.id,"start":spawn,"exit":forest.leave,
			"packet":entry.raid_pack,"time":elapsed})
		if is_instance_valid(tide_fx):
			var color:=Color.from_string(str(p.color),Color("#cba87c")).lerp(Color("#e1b478"),.62)
			tide_fx.pulse(_world(spawn,.18),color,.74,false)

const NO_PANEL := {}

func _near_panel(foe: Dictionary, toward: Vector2) -> Dictionary:
	var at: Vector2=foe.at
	var nearby: Array=g.build.nearby(at)
	if nearby.is_empty(): return NO_PANEL
	var next := at+toward*(float(foe.stats.radius)+.54)
	var best := INF
	var panel := {}
	for row in nearby:
		if g.build.is_passable(row) or row.type=="parapet" or int(row.hp)<=0 or row.has("mount") or (g.build.storeys.KITS.has(row.type) and row.bottom>g.ground(at)+.6) or _point(row).distance_squared_to(at)>9.0: continue
		var shape: Array=g.build.shape(row)
		var a := Vector2(shape[0],shape[1])
		var b := Vector2(shape[2],shape[3])
		var gap: float=g.build._point_gap(at,a,b)
		if gap>=best or gap>float(shape[4])+float(foe.stats.reach): continue
		if g.build._gap_line(at,next,a,b)>float(shape[4])+float(foe.stats.radius)+.05: continue
		if g.build._point_gap(next,a,b)>gap+.08: continue
		best=gap
		panel=row
	return panel

func _collapse_model(row: Dictionary) -> void:
	var model: Node3D=row.node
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
	row.hp=maxi(0,int(row.hp)-incoming_damage(foe.id,"building:"+str(row.id),raw))
	g.events.append({"kind":"raidHit","target":row.id,"source":foe.id,"hp":row.hp})
	if row.hp==0:
		_collapse_model(row)
		g.events.append({"kind":"breach","target":row.id})
		if g.arcade_horde:
			g.arcade_horde.retire(row.id)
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
				if g.arcade_horde:
					nearby.erase("arcade_detour")
					nearby.erase("fence_probe")
					nearby.probe_at=0.0
					if nearby.has("attackers"): nearby.choose_at=0.0
				nearby.route=PackedVector2Array()
				nearby.point=0
				nearby.stuck=0.0
				nearby.replan=elapsed+.24
		g._say("Пролом! Орки идут к костру")
		g._chips(_point(row),"wood" if row.type=="fence" else "stone")
	else:
		g._chips(_point(row),"wood" if row.type=="fence" else "stone")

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
	if g.creator or g.hp<=0 or g.now<g.recover_at or g.air>.48 or elapsed<float(foe.next): return false
	var from: Vector2=foe.at
	var mark: Vector2=g.position_xz
	var distance:=from.distance_to(mark)
	if distance<1.6 or distance>5.0 or float(foe.lift)<1.9: return false
	if not projectile_clear(_world(from,float(foe.lift)),_world(mark,.63),""): return false
	for other in enemies:
		if other.hp>0 and other.has("bat_hunt") and not other.bat_hunt.done: return false
	var aim:=from.direction_to(mark)
	foe.bat_hunt={"start":elapsed,"from":from,"aim":aim,"mark":mark,"height":float(foe.lift),"done":false}
	foe.next=elapsed+float(foe.stats.interval)+1.2
	g.events.append({"kind":"batHuntWindup","source":foe.id,"at":mark})
	return true

func _finish_bat_hunt(foe: Dictionary, order: Dictionary, blocked: bool) -> void:
	var here: Vector2=foe.at
	var host: Vector2=g.position_xz
	var struck:=false
	if not blocked and here.distance_squared_to(host)<.86*.86 and g.air<.86:
		var head:=_world(host,float(g.air)+.56)
		if projectile_clear(_world(here,float(foe.lift)),head,""):
			struck=g.hurt_hero(int(foe.stats.damage),String(foe.id))
	order.done=true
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
		var want: Vector2=order.exit+away*.85*u
		var height:=lerpf(float(order.exit_lift),2.45,smoothstep(0.0,1.0,u))
		if projectile_clear(_world(from,float(foe.lift)),_world(want,height),""):
			foe.at=want
		foe.lift=height
		_pose(foe,away,from.distance_to(foe.at),dt)
		if u>=1.0: foe.erase("bat_hunt")
		return
	if beat<BAT_TELEGRAPH:
		foe.lift=float(order.height)+.35*sin(beat/BAT_TELEGRAPH*PI*.72)
	else:
		var u:=clampf((beat-BAT_TELEGRAPH)/BAT_SWEEP,0.0,1.0)
		var ease:=u*u*(2.0-u)
		var origin: Vector2=order.from
		var mark: Vector2=order.mark
		var want:=origin.lerp(mark,ease)
		var height:=lerpf(float(order.height)+.27,.63,ease)
		if not projectile_clear(_world(from,float(foe.lift)),_world(want,height),""):
			_finish_bat_hunt(foe,order,true)
		else:
			foe.at=want
			foe.lift=height
			if u>=1.0: _finish_bat_hunt(foe,order,false)
	_pose(foe,aim,from.distance_to(foe.at),dt)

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
		if gap<5.3 and elapsed>=foe.next:
			foe.dive=elapsed
			foe.next=elapsed+float(foe.stats.interval)+.75
			foe.hit_on_dive=false
		var stage := elapsed-float(foe.dive)
		if stage<.35:
			foe.lift=lerpf(2.45,.42,clampf(stage/.35,0,1))
		elif stage<.80:
			foe.lift=.42
			if gap<2.1 and not foe.get("hit_on_dive",false):
				foe.hit_on_dive=true
				fire=maxi(0,fire-incoming_damage(foe.id,"hearth",int(foe.stats.damage)))
				g.events.append({"kind":"hearthHit","source":foe.id,"hp":fire,"flyer":true})
		elif stage<1.38:
			foe.lift=lerpf(.42,2.45,(stage-.80)/.58)
			direction=-direction
		else:
			foe.lift=2.45+sin(elapsed*6.4+float(foe.stride)*.3)*.16
		if gap>.89 or direction.dot(from)>0:
			foe.at=from+direction*float(foe.stats.speed)*(1.32 if stage<.8 else .92)*dt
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

func _swing_cue(foe: Dictionary,start: float,contact: float,finish: float) -> void:
	var armed:=EnemyMelee.uses_weapon(foe)
	if not armed and not OrcPerformance.orc(foe): return
	var previous: int=int(foe.get("attack_serial",0))
	var style:=EnemyMelee.next_style(foe,previous) if armed else posmod(int(foe.march_id)+previous,3)
	foe.attack_serial=previous+1
	foe.actor_attack={"start":start,"contact":contact,"end":finish,"style":style,"armed":armed}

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
	for key in ["hero_swing","wall_order","actor_attack","bow_order","heavy_order"]:
		if not foe.has(key): continue
		var order: Dictionary=foe[key]
		if order.has("start"): order.start+=lag
		order.contact+=lag
		if order.has("end"): order.end+=lag

func _stone_contact(foe: Dictionary,forward: Vector2,dt: float) -> bool:
	if foe.family=="flyer" or foe.stun>0 or foe.has("gust") or foe.has("wall_order") or foe.has("hero_swing"): return false
	var at: Vector2=foe.at
	var radius:=float(foe.stats.radius)
	var stone: Dictionary=g.battle_forge.combat.blocking_stone(at+forward*.42,radius)
	if stone.is_empty(): return false
	var toward := at.direction_to(stone.at)
	if toward.dot(forward)<.3: return false
	# Slide around the nearer side when a glancing approach has room.
	var side:=toward.orthogonal()
	if side.dot(forward)<0: side=-side
	var travel:=float(foe.stats.speed)*dt
	if float(foe.get("slow_until",0))>elapsed: travel*=.44
	if absf(side.dot(forward))>.32 and _move(foe,at+side*travel):
		_pose(foe,side,at.distance_to(foe.at),dt)
		return true
	if elapsed>=foe.next:
		foe.next=elapsed+float(foe.stats.interval)
		foe.strike=elapsed
		_swing_cue(foe,elapsed-.10,elapsed,elapsed+.25)
		if not _skip_melee(foe):
			stone.hp=maxi(0,int(stone.hp)-int(foe.stats.damage))
			g.events.append({"kind":"forgeStoneHit","source":foe.id,"at":stone.at,"hp":stone.hp})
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
	var stride:=dt*clampf(float(foe.stats.speed)*1.24,2.1,3.8)
	if not _move(foe,at+away*stride):
		_move(foe,at+away.orthogonal()*stride*(1 if int(foe.march_id)%2 else -1))
	foe.next=maxf(foe.next,elapsed+.15)
	_pose(foe,away,at.distance_to(foe.at),dt)
	return true

func _wall_begin(foe: Dictionary,row: Dictionary,look: Vector2) -> void:
	var duration:=OrcPerformance.wind_time(foe)
	var end:=elapsed+duration
	foe.wall_order={"row":row,"look":look,"start":elapsed,"contact":end}
	foe.next=elapsed+float(foe.stats.interval)
	_swing_cue(foe,elapsed,end,end+(.34 if foe.family=="champion" else .23))
	g.events.append({"kind":"orcWallWindup","source":foe.id,"target":row.id,"at":elapsed,"contact":end})

func _wall_resolve(foe: Dictionary) -> Vector2:
	var wind: Dictionary=foe.wall_order
	var row: Dictionary=wind.row
	var towards: Vector2=wind.look
	if row.hp<=0 or g.build.is_passable(row):
		foe.erase("wall_order")
		foe.erase("actor_attack")
		return towards
	if elapsed+.000001<float(wind.contact): return towards
	foe.erase("wall_order")
	var found:=_near_panel(foe,towards)
	if not found.is_empty() and str(found.id)==str(row.id):
		foe.strike=elapsed
		if _skip_melee(foe): return towards
		_structure_hit(row,foe)
		var cue: Dictionary=foe.actor_attack
		g.events.append({"kind":"orcWallContact","source":foe.id,"target":row.id,"at":elapsed,"planned":wind.contact,
			"style":cue.style,"wind":float(wind.contact)-float(wind.start)})
		foe.wall_recover=elapsed+(.19 if foe.family=="champion" else .12)
		foe.wall_aim=towards
	else:
		foe.erase("actor_attack")
	return towards

func _interrupt_orc(foe: Dictionary) -> void:
	var had := foe.has("wall_order") or foe.has("hero_swing")
	if foe.has("wall_order"):
		var order: Dictionary=foe.wall_order
		foe.erase("wall_order")
		g.events.append({"kind":"orcWallInterrupted","source":foe.id,"target":order.row.id})
	_cancel_hero_swing(foe)
	if had: foe.erase("actor_attack")

func _hero_attack(foe: Dictionary) -> bool:
	var at: Vector2=foe.at
	var reach:=1.32+float(foe.stats.radius)*.30
	if foe.has("hero_swing"):
		var order: Dictionary=foe.hero_swing
		if elapsed<float(order.contact): return true
		foe.erase("hero_swing")
		foe.strike=elapsed
		foe.hero_follow_until=elapsed+.22
		foe.next=elapsed+float(foe.stats.interval)
		var guest: bool=order.get("guest",false)
		var target_at: Vector2=g.crew.at if guest else g.position_xz
		var delta: Vector2=target_at-at
		var in_arc: bool=delta.length_squared()<.04 or delta.normalized().dot(order.aim)>=.53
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
	if elapsed<float(foe.next): return false
	if at.distance_squared_to(g.position_xz)>reach*reach and not g.crew.local_player: return false
	var host_open: bool=g.now>=g.recover_at and g.hero_melee_reachable(at,reach)
	var guest_open: bool=g.crew.melee_reachable(at,reach)
	if not host_open and not guest_open: return false
	var guest: bool=guest_open and (not host_open or at.distance_squared_to(g.crew.at)<at.distance_squared_to(g.position_xz))
	var target_at: Vector2=g.crew.at if guest else g.position_xz
	var duration: float={"bone":.29,"brute":.35,"champion":.48,"mage":.34}.get(foe.family,.37)
	var direction: Vector2=at.direction_to(target_at)
	if direction.is_zero_approx(): direction=Vector2.UP.rotated(-float(foe.node.rotation.y))
	foe.hero_aim=direction
	foe.hero_swing={"start":elapsed,"contact":elapsed+duration,"aim":direction,"guest":guest,"seat":g.crew.seat_revision}
	_swing_cue(foe,elapsed,elapsed+duration,elapsed+duration+(.34 if foe.family=="champion" else .25))
	var cue: Dictionary=foe.get("actor_attack",{})
	if cue.get("armed",false): foe.hero_swing.style=EnemyMelee.NAMES[int(cue.style)]
	g.events.append({"kind":"enemySwingWindup","source":foe.id,"family":foe.family,"guest":guest,
		"style":foe.hero_swing.get("style",&""),"at":elapsed,"planned":elapsed+duration})
	return true

func _crowd_cell(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x/CROWD_CELL),floori(at.y/CROWD_CELL))

func _sample_crowd() -> void:
	crowd.clear()
	tide_leads.clear()
	raid_leads.clear()
	if horde_kernel: horde_kernel.begin_tick(CROWD_CELL)
	for foe in enemies:
		if foe.hp<=0 or foe.family=="flyer" or float(foe.lift)>.6: continue
		if horde_kernel:
			horde_kernel.sample(foe.march_id,foe.at,foe.stats.radius)
		else:
			var cell := _crowd_cell(foe.at)
			if not crowd.has(cell): crowd[cell]=[]
			crowd[cell].append([foe.march_id,foe.at,float(foe.stats.radius)])
		if foe.get("raid_link",false) and _raid_can_follow(foe):
			var key: int=foe.raid.raid_pack
			var priority:=absf(float(foe.raid.raid_lane)) + (2.5 if foe.family not in ["runner","orc"] or foe.thrower else 0.0)
			if not raid_leads.has(key) or priority<float(raid_leads[key][0]):
				raid_leads[key]=[priority,foe.march_id,foe.at,foe.raid.raid_lane]
		# Web raid-pack: local links of five with a leader, not five parallel scripts.
		# Never follow an incapacitated raider or one already fighting a target.
		if foe.get("tide",false) and foe.stun<=0.0 and not foe.has("hero_swing") and not foe.has("gust") and not foe.has("hex_order") and not foe.has("throw_order") and foe.point>=foe.route.size():
			var pack: int=foe.profile.tide_pack
			var score:=float(foe.profile.tide_slot)+(.0 if foe.family=="orc" else 2.5)
			if not tide_leads.has(pack) or score<float(tide_leads[pack][0]):
				tide_leads[pack]=[score,foe]

func _raid_can_follow(foe: Dictionary) -> bool:
	return float(foe.stun)<=0.0 and foe.point>=foe.route.size() and not foe.has("hero_swing") and not foe.has("gust") and not foe.has("hex_order") and not foe.has("throw_order") and not foe.has("wall_order")

func _raid_march(foe: Dictionary,forward: Vector2,left: Vector2,sway: float,pressure: float) -> Vector2:
	var raw: Dictionary=foe.raid
	var at: Vector2=foe.at
	var formation := 0.0
	var pace := 1.0
	if foe.raid_link and at.length_squared()>117.0 and _raid_can_follow(foe):
		var lead: Array=raid_leads.get(raw.raid_pack,[])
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
		var steering: PackedFloat64Array=horde_kernel.steering(foe.march_id,at,foe.stats.radius,forward)
		sway=steering[0]
		pressure=steering[1]
	else:
		var cell := _crowd_cell(at)
		for z in range(-1,2):
			for x in range(-1,2):
				for peer: Array in crowd.get(cell+Vector2i(x,z),[]):
					if peer[0]==foe.march_id: continue
					var offset: Vector2=peer[1]-at
					var side := offset.dot(left)
					var ahead := offset.dot(forward)
					var width := float(foe.stats.radius)+float(peer[2])+.23
					if ahead<-.26 or ahead>1.3 or absf(side)>=width: continue
					var influence := (1.0-absf(side)/width)*(1.0-maxf(ahead,0.0)/1.3)
					var sign_side := -signf(side) if absf(side)>.055 else (-1.0 if foe.march_id<peer[0] else 1.0)
					sway+=influence*sign_side
					if ahead>=-.05: pressure=maxf(pressure,influence)
	# Anticipate contacts here. The position solver enforces the final clearance.
	if foe.has("raid"):
		return _raid_march(foe,forward,left,sway,pressure)
	if not foe.get("tide",false):
		return (forward+left*clampf(sway,-.82,.82)).normalized()*(1.0-.36*pressure)
	var slot_force := 0.0
	var rhythm := 1.0
	# Near obstacles/attacks, break formation. Each actor keeps its own path.
	if at.length()>8.9 and foe.point>=foe.route.size():
		var pair: Array=tide_leads.get(foe.profile.tide_pack,[])
		if not pair.is_empty() and not is_same(pair[1],foe):
			var lead: Dictionary=pair[1]
			var relative: Vector2=at-lead.at
			if relative.length_squared()<42.0 and absf(relative.dot(forward))<2.8:
				var lane_delta: float=foe.profile.tide_lane-lead.profile.tide_lane
				slot_force=clampf((-lane_delta-relative.dot(left))*.16,-.31,.31)
				rhythm+=clampf(-relative.dot(forward)*.092,-.14,.14)
	var old_side: float=foe.get("tide_side",0.0)
	# Hysteresis prevents mid-frame shuffling between mirror-image avoidance directions.
	var side := lerpf(old_side,clampf(sway*.78+slot_force,-.68,.68),.16)
	foe.tide_side=side
	return (forward+left*side).normalized()*rhythm*(1.0-.35*pressure)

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

func _guide(foe: Dictionary) -> void:
	if foe.family=="flyer" or foe.has("forest_edge") or foe.stun>0: return
	if foe.has("attackers") and g.arcade_horde.targets.guide(foe): return
	if g.arcade_horde and g.arcade_horde.detour(foe): return
	if elapsed<float(foe.probe_at): return
	foe.probe_at=elapsed+.24
	var at: Vector2=foe.at
	var goal: Vector2=foe.goal
	var radius:=float(foe.stats.radius)+.03
	var path: PackedVector2Array=foe.route
	var on_path: bool=foe.point<path.size()
	if at.distance_squared_to(goal)<9.0 and not on_path: return
	var target:=_lane_target(foe,goal,true)
	var end:=at.move_toward(target,4.2)
	if _clear_span(at,end,radius):
		if on_path and _clear_span(at,at.move_toward(goal,4.2),radius):
			foe.route=PackedVector2Array()
			foe.point=0
		return
	if not on_path and elapsed>=foe.replan and raid_path_budget>0:
		raid_path_budget-=1
		path=_route(at,goal)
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
	var locomoting:=false
	if foe.has("forest_edge") and at.dot(foe.raid_axis)<=float(foe.forest_edge)+.24:
		foe.erase("forest_edge")
		g.events.append({"kind":"forestExit","id":foe.id,"portal":foe.raid.portal,"at":at,"time":elapsed})
	if foe.get("raid_link",false) and (at.dot(foe.raid_axis)<1.9 or at.distance_squared_to(foe.goal)<2.25):
		foe.raid_link=false
		foe.goal=Vector2.ZERO
		foe.route=PackedVector2Array()
		foe.point=0
	if foe.get("tide",false) and (at.dot(Tide.DIRECTIONS[int(foe.profile.portal)])<(Tide.ENTRANCES[int(foe.profile.portal)] as Vector2).length()*.73 or at.distance_squared_to(foe.goal)<2.56):
		# Once the rank has reached its individual breach it can converge on
		# the hearth normally. Never pin a unit to a dead wall or lateral slot.
		foe.erase("tide")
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
		_interrupt_orc(foe)
		if foe.has("throw_order"): throwers.abort(foe,"displaced")
		var impulse: Dictionary=foe.get("axe_recoil",{})
		if impulse.is_empty() or impulse.get("opening",false):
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
			g.events.append({"kind":"enemyRecoilLand","id":foe.id,"style":impulse.style,"at":foe.at})
	elif foe.has("wall_order"):
		forward=_wall_resolve(foe)
	elif elapsed<float(foe.get("wall_recover",-1.0)):
		forward=foe.wall_aim
	elif (foe.has("hero_swing") or elapsed<float(foe.get("hero_follow_until",-1.0))) and _hero_attack(foe):
		forward=foe.hero_aim
	elif foe.carries_bow and archers.update(foe):
		forward=archers.aim(foe)
	elif foe.family in ["brute","guardian"] and heavy_attacks.update(foe,forward):
		forward=foe.heavy_aim
	elif foe.thrower and throwers.update(foe):
		forward=throwers.aim(foe,forward)
	elif foe.family=="mage" and hexes.update(foe):
		if not foe.hex_target.is_empty(): forward=at.direction_to(_point(foe.hex_target))
	elif _hero_attack(foe):
		forward=foe.hero_aim
	elif foe.has("siege_target") and at.distance_squared_to(foe.goal)<.04:
		var rig:Dictionary=g.build.records[foe.siege_target]
		forward=at.direction_to(_point(rig))
		if elapsed>=foe.next and _near_panel(foe,forward).get("id","")==rig.id:
			foe.strike=elapsed
			foe.next=elapsed+float(foe.stats.interval)
			_swing_cue(foe,elapsed-.10,elapsed,elapsed+.25)
			if not _skip_melee(foe): _structure_hit(rig,foe)
	elif not foe.has("siege_target") and at.distance_to(Vector2.ZERO)<2.13:
		forward=at.direction_to(Vector2.ZERO)
		if elapsed>=foe.next:
			foe.strike=elapsed
			foe.next=elapsed+float(foe.stats.interval)
			_swing_cue(foe,elapsed-.11,elapsed,elapsed+.25)
			if not _skip_melee(foe):
				fire=maxi(0,fire-incoming_damage(foe.id,"hearth",int(foe.stats.damage)))
				g.events.append({"kind":"hearthHit","source":foe.id,"hp":fire})
	else:
		var panel := _near_panel(foe,forward)
		if (foe.has("arcade_detour") or foe.has("siege_target")) and foe.point<foe.route.size() and not panel.is_empty() and panel.type in ["fence","wall"]:
			# The scripted path remains collision-checked by _move, so a
			# newly added fence cannot be walked through during the turn.
			if g.arcade_horde._fence_leg(at,foe.route[foe.point],float(foe.stats.radius)): panel=NO_PANEL
		if g.arcade_horde and not panel.is_empty() and g.arcade_horde.UPGRADE.has(panel.type) and g.arcade_horde.targets.can_divert(foe):
			# Do not attack a different rig in passing or steal another slot.
			if panel.id!=foe.get("siege_target",""):
				if elapsed>=float(foe.get("bypass_until",-1.0)): _tide_bypass(foe,forward)
				panel=NO_PANEL
			elif foe.point<foe.route.size()-1:
				panel=NO_PANEL
		if panel.is_empty():
			var following_path: bool=foe.point<foe.route.size()
			var slow := 1.0-(.17 if following_path else 0.0)
			if float(foe.get("slow_until",0))>elapsed: slow*=.44
			var step := _march(foe,forward)
			if elapsed<float(foe.get("bypass_until",-1.0)): step=foe.bypass_heading
			var surge := 1.0
			var velocity:=step*float(foe.stats.speed)*slow
			if foe.has("profile"):
				var style: Dictionary=foe.profile
				# Small overlapping surges through the ranks; build/bleed speed,
				# but keep the collision solver authoritative.
				surge=lerpf(.94,1.07,float(style.pace))+.079*sin(elapsed*3.6-float(style.rank)*.21)
				var old: Vector2=foe.get("tide_velocity",Vector2.ZERO)
				var rate := (11.8 if foe.family=="champion" else 15.0) if old.dot(velocity)>=0.0 else 21.0
				velocity=old.lerp(velocity*surge,1.0-exp(-rate*dt))
				locomoting=true
			elif foe.has("raid"):
				var pace: float=foe.raid.raid_pace if foe.raid_link else 1.0
				if foe.has("forest_edge"): pace*=1.13
				var previous: Vector2=foe.get("tide_velocity",Vector2.ZERO)
				velocity=previous.lerp(velocity*pace,1.0-exp(-(13.5 if previous.dot(velocity)>=0.0 else 21.0)*dt))
				locomoting=true
			_move(foe,at+velocity*dt)
			if locomoting:
				# On a wall or tree slide, retain the speed that actually got through.
				var actual: Vector2=(foe.at-at)/maxf(dt,.001)
				foe.tide_velocity=velocity.lerp(actual,.55)
			var moved: Vector2=foe.at-at
			if moved.length_squared()>.00001: forward=moved.normalized()
			if at.distance_squared_to(foe.at)<pow(float(foe.stats.speed)*dt*.42,2):
				foe.stuck+=dt
				if foe.stuck>.20 and elapsed>=foe.replan and (not foe.has("raid") or raid_path_budget>0):
					if foe.has("raid"): raid_path_budget-=1
					foe.route=_route(at,foe.goal)
					foe.point=0
					foe.replan=elapsed+1.4
					if (foe.has("raid") or g.fort_test and g.fort_test.orc_tide) and foe.stuck>.45:
						_tide_bypass(foe,forward)
			else:
				foe.stuck=maxf(0.0,foe.stuck-dt*1.5)
		else:
			if elapsed>=foe.next:
				if foe.has("profile") and OrcPerformance.orc(foe):
					_wall_begin(foe,panel,forward)
				else:
					# Keep the original damage deadline / cadence outside Orc Tide.
					# Later blows create their windup visually before that deadline.
					if (OrcPerformance.orc(foe) or EnemyMelee.uses_weapon(foe)) and not foe.has("actor_attack"):
						_swing_cue(foe,elapsed-.10,elapsed,elapsed+.25)
					foe.strike=elapsed
					foe.next=elapsed+float(foe.stats.interval)
					if not _skip_melee(foe): _structure_hit(panel,foe)
			elif not foe.has("profile") and (OrcPerformance.orc(foe) or EnemyMelee.uses_weapon(foe)) and float(foe.next)-elapsed<=(OrcPerformance.wind_time(foe) if foe.family!="bone" else .24) and not foe.has("actor_attack"):
				_swing_cue(foe,elapsed,float(foe.next),float(foe.next)+(.34 if foe.family=="champion" else .23))
	if (foe.has("profile") or foe.has("raid")) and not locomoting:
		var old: Vector2=foe.get("tide_velocity",Vector2.ZERO)
		foe.tide_velocity=old.move_toward(Vector2.ZERO,dt*19.0)
	_pose(foe,forward,at.distance_to(foe.at),dt)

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
	var near: bool=g.position_xz.distance_squared_to(Vector2(stamp.x,stamp.z))<484.0 if g.arcade_horde else g.cam.global_position.distance_squared_to(stamp)<656.0
	if is_instance_valid(tide_fx) and (stride_fx or foe.family=="champion") and near:
		stamp.y=g.ground(Vector2(stamp.x,stamp.z))+.045
		tide_fx.step(stamp,forward,foe.family=="champion" or foe.thrower)

func _native_pose(foe: Dictionary, forward: Vector2, dist: float, dt: float, passage: WoodlandMotion, bounce: Vector4, recoil: bool) -> void:
	var pose: Dictionary
	var armed:=false
	var order: Dictionary
	if foe.has("actor_attack") and not recoil:
		order=foe.actor_attack
		armed=order.get("armed",false)
		if armed: pose=EnemyMelee.sample(foe,order,elapsed)
	var overlay:=not pose.is_empty()
	var contact: Vector4=foe.native_gait.pose(foe,forward,dist,dt,elapsed,bounce,overlay)
	if armed and elapsed>=float(order.end): foe.erase("actor_attack")
	if overlay:
		for key in foe.parts: EnemyMelee.apply(key,foe.parts[key],pose,false)
	if not OrcPerformance.orc(foe): return
	if foe.has("raid") and is_finite(contact.x):
		_step_fx(foe,Vector3(contact.x,contact.y,contact.z),forward)
	var swing := sin(PI*clampf((elapsed-float(foe.strike))/.31,0.0,1.0))
	_woodland_pose(foe,passage,dist,dt,false,not recoil and not overlay and swing<.04 and contact.w<.035)

func _pose(foe: Dictionary, forward: Vector2, dist: float, dt: float) -> void:
	var node: Node3D=foe.node
	var hurt: OrcHitActing=foe.get("hurt_acting")
	if hurt and hurt.active: hurt.unapply()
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
	if foe.has("native_gait"):
		_native_pose(foe,forward,dist,dt,passage,bounce,not recoil.is_empty())
		if foe.carries_bow: archers.pose(foe)
		if foe.family=="brute": heavy_attacks.spider_pose(foe)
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
	var character: Dictionary=foe.get("profile",{})
	var varied := not character.is_empty()
	var bulk: float=character.get("bulk",.5)
	var tempo: float=character.get("tempo",.5)
	var banner: bool=character.get("standard",false)
	foe.stride+=dist*(lerpf(4.05,6.45,tempo) if varied else 5.25)
	if varied and is_instance_valid(foe.get("flag")):
		foe.flag.material_override.set_shader_parameter("clock_sec",elapsed)
	var run := minf(1.0,dist/maxf(.001,dt)/2.5)
	var swing := sin(PI*clampf((elapsed-float(foe.strike))/.31,0.0,1.0))
	var melee_wind := 0.0
	if foe.has("hero_swing"):
		var order: Dictionary=foe.hero_swing
		melee_wind=smoothstep(0,.75,inverse_lerp(float(order.start),float(order.contact),elapsed))
	var lean := -.15*melee_wind
	var impact := 0.0
	var style_phase := 0.0
	if varied:
		style_phase=elapsed*(2.5+tempo)+float(character.step_phase)
		impact=1.0-smoothstep(0,.29,elapsed-float(foe.get("flinch_at",-9.0)))
		# Keep the root relatively level: weight and flinch belong to the
		# torso, while the actual locomotion controls the boot world anchors.
		lean+=run*-.062+impact*.071
	node.rotation.x=lean+bounce.y if not recoil.is_empty() else lerpf(node.rotation.x,lean,1.0-exp(-10.0*dt))
	var grounding := {}
	# All true orc rigs share these two authored boots; other creatures retain
	# their own locomotion. Does not enable tidal pace/formation in Normal.
	if foe.family in ["runner","orc","champion","mage"] and float(foe.lift)<.1 and recoil.is_empty():
		grounding=TideLocomotion.apply(foe,g,dt,elapsed)
		if (varied or foe.has("raid")) and not grounding.is_empty():
			run=float(grounding.load)
			var stamp: Vector3=grounding.contact
			if stamp.is_finite() and float(grounding.speed)>.95: _step_fx(foe,stamp,forward)
	var support: float=grounding.get("support",0.0)
	var roll: float=grounding.get("roll",0.0)
	var body_turn: float=grounding.get("turn",0.0)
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
		if String(name).begins_with("Eye"): continue
		var base: Array=foe.parts[name]
		if true_orc and (String(name).begins_with("Hand") or name in ["BodyPivot","HeadPivot"]):
			OrcPerformance.pose(name,base,beats,banner,dt)
			if not attack_pose.is_empty(): EnemyMelee.apply(name,base,attack_pose,banner)
			continue
		var part: Node3D=base[0]
		var phase_offset: float = 0.0 if name.ends_with("L") else PI
		var pulse := float(foe.stride)+phase_offset
		var desired: Vector3=base[1]
		var rot: Vector3=base[2]
		if name.contains("Wing"):
			var sign_side:=1.0 if name.ends_with("L") else -1.0
			if foe.has("bat_hunt") and not foe.bat_hunt.done:
				var age:=elapsed-float(foe.bat_hunt.start)
				var stack:=smoothstep(0.0,BAT_TELEGRAPH,age)
				rot.z+=sign_side*(lerpf(.86,.14,stack)+sin(elapsed*16.0)*.20*(1.0-stack))
				rot.x+=.48*stack
			else:
				rot.z+=sin(elapsed*23.0+float(foe.stride)*.23)*.68*sign_side
		elif name.begins_with("Leg"):
			var leg := int(String(name).trim_prefix("Leg"))
			var beat := pulse+float(leg%4)*PI+.54*float(leg/4)
			var sign := -1.0 if desired.x<0 else 1.0
			rot.y+=cos(beat)*.15*run*sign
			rot.z-=maxf(0.0,sin(beat))*.19*run*sign
		elif name.begins_with("Foot"):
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
			if varied:
				var side:=1.0 if name.ends_with("R") else -1.0
				desired.z+=support*side*.108
				rot.x+=support*side*lerpf(.20,.35,tempo)
				rot.z+=side*.096*run
				rot.x+=impact*.15*side
			else:
				desired.z-=cos(pulse)*.20*run
			if varied:
				if name.ends_with("L") and banner:
					rot.x+=.13*run
					rot.z=-.064+sin(style_phase)*.11
				if name.ends_with("R") and foe.family=="champion":
					rot.x-=.37*run
					desired.y+=.20*run
			if name.ends_with("R"):
				desired.z+=swing*.52-melee_wind*.43
				desired.y+=melee_wind*.23
				rot.x-=1.23*spell_wind
				desired.y+=.32*spell_wind
				rot.x+=swing*1.05-melee_wind*(.78 if foe.family=="bone" else 1.14)
				if varied:
					if tempo>.67: rot.z+=swing*1.26-melee_wind*.47
					elif tempo>.32: rot.y-=swing*.82; rot.z+=swing*.48
					else: desired.y+=.46*melee_wind; rot.x-=melee_wind*.51
		elif name=="BodyPivot":
			if varied:
				rot.x-=run*.115
				rot.x+=impact*.23
				rot.y+=support*.19+swing*(.32 if tempo>.55 else -.20)
				rot.z+=roll*.052+body_turn+impact*(.12 if tempo>.48 else -.12)
				desired.y+=.028*absf(roll)-impact*.057+.007*sin(style_phase)
			else:
				rot.z+=sin(float(foe.stride))*.075*run
				desired.y+=absf(sin(float(foe.stride)))*.07*run
		else:
			rot.x-=swing*.17
			if varied:
				rot.y+=support*-.081+sin(style_phase*.53)*(.073 if banner else .104)*(1.0-melee_wind)
				rot.x+=run*.049-impact*.17
				rot.z-=body_turn*.54+impact*.12
		part.position=part.position.lerp(desired,1.0-exp(-26.0*dt))
		part.rotation=rot
		if not attack_pose.is_empty(): EnemyMelee.apply(name,base,attack_pose,banner)

	if true_orc:
		var relaxed: bool=(recoil.is_empty() and attack_pose.is_empty() and swing<.04 and melee_wind<.04 and
			float(beats.get("impact",0.0))<.035 and released<.02 and float(beats.get("cast",0.0))<.02)
		_woodland_pose(foe,passage,dist,dt,banner,relaxed)

	if foe.carries_bow: archers.pose(foe)
	if foe.family=="brute": heavy_attacks.spider_pose(foe)
	if hurt and hurt.active: hurt.sample(elapsed)

	if true_orc and foe.has("throw_order") and is_instance_valid(foe.get("rock_prop")) and foe.parts.has("HandL") and foe.parts.has("HandR"):
		var a: Node3D=foe.parts.HandL[0]
		var b: Node3D=foe.parts.HandR[0]
		var hold:=a.global_position.lerp(b.global_position,.5)
		var ahead:=Vector3(forward.x,0,forward.y)*.17
		foe.rock_prop.global_position=hold+Vector3.UP*.13+ahead

func _line_clear(from: Vector2,to: Vector2, ignore: String, height: float) -> bool:
	if not g.build.storeys.slots.is_empty(): return projectile_clear(_world(from,height),_world(to,height),ignore)
	var steps := ceili(from.distance_to(to)/.32)
	for i in range(1,steps):
		var at := from.lerp(to,float(i)/steps)
		var key := Vector2i(floori(at.x/5.0),floori(at.y/5.0))
		for s in g.buckets.get(key,[]):
			if height>=float(s[5]): continue
			var id: String="" if s[6]==null else str(s[6])
			if id!="" and int(g.resources[id].hp)<=0: continue
			if g._gap(at,s)<float(s[4])+.04: return false
	for row in g.build.along(from,to):
		if g.build.is_passable(row) or row.hp<=0 or row.id==ignore or row.has("mount") or g.build.storeys.KITS.has(row.type): continue
		var s: Array=g.build.shape(row)
		if height>=float(s[5]): continue
		if g.build._gap_line(from,to,Vector2(s[0],s[1]),Vector2(s[2],s[3]))<float(s[4])+.04: return false
	return true

func projectile_clear(start: Vector3,finish: Vector3,ignore: String,own_deck := "",arc := 0.0) -> bool:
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
		var top: float=row.get("top",bottom+(1.45 if row.has("mount") or g.build.mounts.RIGS.has(row.type) else float(shape[5])))
		if row.type=="deck": bottom=top-.17
		var radius:=.61 if row.has("mount") else float(shape[4])+.04
		var a:=Vector2(shape[0],shape[1])
		var b:=Vector2(shape[2],shape[3])
		candidates.append([row, bottom-.03, top+.03, radius, a, b])
	for i in range(1,steps):
		var u:=float(i)/steps
		var point:=start.lerp(finish,u)
		if arc!=0.0: point.y+=sin(u*PI)*arc
		var at:=Vector2(point.x,point.z)
		var tile:=Vector2i(floori(at.x/5),floori(at.y/5))
		for s in g.buckets.get(tile,[]):
			if s[6]!=null and int(g.resources[s[6]].hp)<=0: continue
			if g._gap(at,s)<float(s[4])+.04 and point.y<g.ground(at)+float(s[5]): return false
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
	if float(foe.lift)>.67 or row.has("mount") or not g.build.storeys.slots.is_empty():
		return projectile_clear(_muzzle(row,BOLT_LIFT),_world(foe.at,.85+float(foe.lift)),row.id,row.get("mount",""))
	return _line_clear(at,foe.at,row.id,BOLT_LIFT)

func _target(row: Dictionary) -> Dictionary:
	var cycle: Dictionary=g.build.upgrades.profile("turret",row.get("branch",""))
	var reach: float=g.build.upgrades.bolt_range(cycle)
	var nearest := INF
	var target := {}
	var at := _point(row)
	if g.battle_forge:
		var marked: Dictionary=g.battle_forge.combat.marked_target(row,reach,cycle.flying)
		if not marked.is_empty() and (not arcade_volley or not arcade_volley.covered(marked)) and _can_shoot(row,at,marked):
			return marked
	if horde_kernel:
		var ranked: PackedInt32Array=horde_kernel.ranked_enemies(enemies,at,reach,cycle.flying)
		for i in ranked:
			if arcade_volley and arcade_volley.covered(enemies[i]): continue
			if _can_shoot(row,at,enemies[i]): return enemies[i]
		return {}
	for foe in enemies:
		var flying: bool=float(foe.lift)>.67
		if foe.hp<=0 or flying and not cycle.flying: continue
		var distance := at.distance_to(foe.at)
		var score:=distance-(20.0 if flying else 0.0)
		if distance>=reach or score>=nearest: continue
		if arcade_volley and arcade_volley.covered(foe): continue
		if _can_shoot(row,at,foe):
			nearest=score
			target=foe
	return target

func _bolt_cycle(row: Dictionary, cycle: Dictionary) -> float:
	var rhythm:=1.0
	if arcade_volley: rhythm=.87 if row.get("branch","")=="power" else .80
	var interval:=float(cycle.interval)*rhythm*(1.0-.09*String(row.get("forge_spares","")).count("B"))
	return interval/g.build.upgrades.run_multiplier("turret","rate")

func _shot(row: Dictionary, target: Dictionary, manual: bool) -> void:
	var from := _point(row)
	var to: Vector2=target.at
	var hp: int=target.hp
	row.last_shot=elapsed
	var cycle: Dictionary=g.build.upgrades.profile("turret",row.get("branch",""))
	var muzzle := ForgeMotion.fire(row,to-from,elapsed,_bolt_cycle(row,cycle))
	if g.battle_forge: g.battle_forge.combat.consume_mark(row,target)
	var extra: String=row.get("forge_spares","")
	var damage:=roundi((int(cycle.damage)+7*extra.count("P"))*g.build.upgrades.run_multiplier("turret","damage"))
	if arcade_volley:
		g.arcade_horde.targets.fired(target,row.id)
		arcade_volley.launch(row,target,muzzle,damage)
		return
	row.ammo-=1
	_damage(target,damage,from,true,&"",0,DamageType.STRIKE if manual else DamageType.SUPPORT)
	if not extra.is_empty() and g.battle_forge: g.battle_forge.bolt_contact(extra,target,from,damage)
	g.events.append({"kind":"shoot","source":row.id,"target":target.id,"hp_before":hp,
		"hp_after":target.hp,"branch":row.get("branch",""),"origin_y":_muzzle(row,BOLT_LIFT).y,"firstVolleyBy":"host" if manual else ""})
	if DisplayServer.get_name()!="headless":
		var bolt := MeshInstance3D.new()
		var shape := BoxMesh.new()
		shape.size=Vector3(.07,.07,.63)
		var paint := StandardMaterial3D.new()
		paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color=Color("#9ae8ff") if row.get("branch","")=="control" else Color("#ffad88") if row.get("branch","")=="power" else Color("#ffcc7b")
		shape.material=paint
		bolt.mesh=shape
		bolt.set_meta("trial_effect",true)
		add_child(bolt)
		bolt.position=muzzle
		var end:=_world(to,.85+float(target.lift))
		bolt.look_at(end)
		var tween := create_tween()
		tween.tween_property(bolt,"position",end,clampf(from.distance_to(to)/30.0,.07,.4))
		tween.tween_callback(bolt.queue_free)

func _operator(row: Dictionary) -> bool:
	var pos: Vector2=g.position_xz
	var at := _point(row)
	return pos.distance_to(at)<=SERVICE_RANGE and absf(g.ground(pos)+g.air-g.build.mounts.datum(row))<=.79

func manual() -> bool:
	if phase!="wave" or first_shot or first_rig=="": return false
	var row: Dictionary=g.build.records.get(first_rig,{})
	if row.is_empty() or row.hp<=0 or row.ammo<=0 or int(row.get("forge_id",0))>3: return false
	if not _operator(row): return false
	var target := _target(row)
	if target.is_empty(): return false
	first_shot=true
	_shot(row,target,true)
	g._say("Первый залп!")
	return true

func _turrets(dt: float) -> void:
	for row in g.build.records.values():
		if row.type!="turret" or row.hp<=0 or int(row.get("forge_id",0))>3: continue
		ForgeMotion.tick(row,elapsed)
		if row.ammo<=0: continue
		var target := _target(row)
		if target.is_empty(): continue
		var delta: Vector2=target.at-_point(row)
		ForgeMotion.track(row,delta,dt)
		var cycle: Dictionary=g.build.upgrades.profile("turret",row.get("branch",""))
		if elapsed-float(row.get("last_shot",-10))<_bolt_cycle(row,cycle): continue
		if row.id==first_rig and not first_shot:
			if _operator(row):
				if first_window_end<0: first_window_end=elapsed+VOLLEY_WINDOW
				if elapsed<first_window_end: continue
			first_shot=true
		_shot(row,target,false)

func _damage(foe: Dictionary, amount: int, from: Vector2, shove := true, axe_style := &"", axe_part := 0, number_kind := DamageType.SUPPORT, direct := true) -> void:
	if foe.hp<=0 or amount<=0: return
	if direct and foe.has("forge_shell"):
		if float(foe.forge_shell)>elapsed: amount+=19
		foe.erase("forge_shell")
	var before:=int(foe.hp)
	foe.hp=maxi(0,before-amount)
	if is_instance_valid(g.damage_type):
		var lift: float=foe.lift
		var height:=1.98 if foe.family=="champion" else 1.12 if foe.family=="brute" else .85 if foe.family=="flyer" else 1.63
		var kind:=number_kind if axe_style==&"" else DamageType.HEAVY if axe_style==&"overhead" and axe_part==0 else DamageType.STRIKE
		g.show_damage(StringName(foe.id),_world(foe.at,lift+height),before-int(foe.hp),kind)
	var impulse:float=g.engineering.lab.impact(foe) if g.engineering else 1.0
	var axe_recoil: Dictionary={}
	if axe_style!=&"" and shove and EnemyMelee.biped(foe) and not foe.has("gust") and float(foe.lift)<.15:
		var direction:=from.direction_to(foe.at)
		if direction.is_zero_approx(): direction=Vector2.DOWN.rotated(-float(foe.node.rotation.y))
		axe_recoil=EnemyMelee.recoil(foe,axe_style,direction,axe_part,elapsed)
		axe_recoil.speed*=impulse
		axe_recoil.height*=sqrt(impulse)
		# Preserve the introductory lane's old interruption and displacement
		# so even a new defender can clear the first wave from the usual yard.
		if wave==1 and not g.fort_test and not g.creator and not g.arcade_horde:
			axe_recoil.opening=true
			axe_recoil.duration=.205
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
	if foe.has("profile"):
		foe.flinch_at=elapsed
	if (foe.has("profile") or foe.has("raid")) and is_instance_valid(tide_fx):
		var near: bool=g.position_xz.distance_squared_to(foe.at)<529.0 if g.arcade_horde else g.cam.global_position.distance_squared_to(foe.node.global_position)<1200.0
		if near:
			var heavy_hit:=shove and amount>=(38 if g.arcade_horde else 95)
			var tone:=Color("#fff1a4") if g.arcade_horde and heavy_hit else Color("#e9ad67")
			tide_fx.pulse(_world(foe.at,1.04),tone,1.18 if g.arcade_horde and heavy_hit else .91 if foe.hp<=0 else .59,heavy_hit)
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
	if foe.hp==0:
		if foe.has("siege_target"): g.arcade_horde.targets.release(foe)
		if g.battle_forge: g.battle_forge.combat.foe_down(foe)
		if not foe.get("lab",false):
			kills+=1
			if g.experience: g.experience.award_kill()
			if g.arcade_horde: g.arcade_horde.award(foe)
			else: g.progress.award(foe)
		g.events.append({"kind":"foeDown","id":foe.id})
		if DisplayServer.get_name()!="headless":
			var node: Node3D=foe.node
			node.set_meta("trial_effect",true)
			if foe.family=="guardian":
				var collapse := node.create_tween()
				collapse.tween_interval(node.player.current_animation_length+.10)
				collapse.tween_callback(node.queue_free)
				return
			var away := from.direction_to(foe.at)
			var tween := node.create_tween().set_parallel(true)
			var acting: OrcHitActing=foe.get("hurt_acting")
			if acting and acting.active:
				var span:float=float(axe_recoil.duration)+.13 if not axe_recoil.is_empty() else .44 if foe.has("profile") or g.arcade_horde else .24
				tween.tween_method(acting.sample,elapsed,elapsed+span,span)
			if not axe_recoil.is_empty():
				var start: Vector3=node.position
				var projected: Vector2=foe.at
				var direction: Vector2=axe_recoil.away
				var radius: float=foe.stats.radius
				var distance: float=float(axe_recoil.speed)*float(axe_recoil.duration)*.94
				var edge:=float(g.data.meta.limit)-radius
				for i in range(1,9):
					var mark: Vector2=(foe.at+direction*(distance*float(i)/8.0)).clamp(Vector2.ONE*-edge,Vector2.ONE*edge)
					if g._blocked(projected,mark,0.0,radius): break
					projected=mark
				var end:=_world(projected,.04)
				var h: float=axe_recoil.height
				var vanish:=float(axe_recoil.duration)+.13
				tween.tween_method(func(t:float): node.position=start.lerp(end,1.0-pow(1.0-t,1.32))+Vector3.UP*(4.0*t*(1.0-t))*h,0.0,1.0,vanish)
				tween.tween_property(node,"rotation:x",1.58 if axe_style!=&"overhead" else -1.30,vanish)
				tween.tween_property(node,"rotation:z",float(axe_recoil.bank)*(.68 if axe_style==&"rising" else .41),vanish)
			elif foe.has("profile") or g.arcade_horde:
				var hard:=clampf(amount/95.0,.37,1.45)
				if away.is_zero_approx(): away=Vector2.DOWN
				var start: Vector3=node.position
				var end:=start+Vector3(away.x,0,away.y)*1.65*hard
				end.y=g.ground(Vector2(end.x,end.z))+.045
				tween.tween_method(func(t:float): node.position=start.lerp(end,t)+Vector3.UP*sin(t*PI)*.78*hard,0.0,1.0,.44)
				tween.tween_property(node,"rotation:x",node.rotation.x+(2.2+hard)*(-1 if foe.march_id%2==0 else 1),.43)
				tween.tween_property(node,"rotation:z",node.rotation.z+.72*cos(float(foe.march_id)),.41)
			else:
				tween.tween_property(node,"position",node.position+Vector3(away.x*.75,.16,away.y*.75),.18)
				tween.tween_property(node,"rotation:x",1.3,.24)
			tween.chain().tween_callback(node.queue_free)
		else: foe.node.queue_free()
	else:
		if not axe_recoil.is_empty():
			foe.erase("actor_attack")
			foe.axe_recoil=axe_recoil
			foe.stun=axe_recoil.duration
			foe.push=(from.direction_to(foe.at)*(3.9*impulse)) if axe_recoil.get("opening",false) else Vector2.ZERO
			g.events.append({"kind":"enemyRecoil","id":foe.id,"style":axe_style,"at":foe.at,
				"duration":axe_recoil.duration,"height":axe_recoil.height})
		elif shove and not foe.has("axe_recoil"):
			foe.stun=.205
			foe.push=from.direction_to(foe.at)*(3.9*impulse)
		if not foe.has("profile") and not foe.has("raid"): g._chips(foe.at,"stone")

func axe(heading: float, style:=&"") -> int:
	last_axe_impacts.clear()
	if phase!="wave" or g.air>.55: return 0
	if style==&"" and "strike_style" in g.hero_motion:
		style=StringName(g.hero_motion.strike_style)
	if not EnemyMelee.NAMES.has(style): style=&"side"
	var from: Vector2=g.position_xz
	var dir := Vector2.UP.rotated(-heading)
	var hits := []
	for foe in enemies:
		if foe.hp<=0 or float(foe.lift)>g.air+.67: continue
		var delta: Vector2=foe.at-from
		if delta.length_squared()>pow(3.25,2) or delta.normalized().dot(dir)<.50: continue
		if not _line_clear(from,foe.at,"",.78): continue
		hits.append(foe)
	hits.sort_custom(func(a,b): return from.distance_squared_to(a.at)<from.distance_squared_to(b.at))
	for i in mini(3,hits.size()):
		var before := int(hits[i].hp)
		var amount: int=[29,13,9][i]
		var foe: Dictionary=hits[i]
		var at: Vector2=foe.at
		var height: float=float(foe.node.position.y)-g.ground(at)+.83
		_damage(foe,amount,from,true,style,i)
		last_axe_impacts.append({"at":at,"family":foe.family,"remaining_hp":foe.hp,"id":foe.id,"height":height,"actual_damage":before-int(foe.hp)})
		g.events.append({"kind":"axeHit","target":foe.id,"hp_before":before,"hp":foe.hp,"damage":amount,"style":style,"at":at})
	return mini(3,hits.size())

func _special_attack_near(foe: Dictionary) -> bool:
	if foe.carries_bow:
		return foe.has("bow_order") or Vector2(foe.at).distance_squared_to(g.position_xz)<archers.RANGE*archers.RANGE
	if foe.family=="brute":
		return foe.has("heavy_order") or elapsed<float(foe.get("heavy_recover",0.0)) or Vector2(foe.at).distance_squared_to(g.position_xz)<9.0
	return false

func tick(dt: float) -> void:
	if phase!="wave": return
	elapsed+=dt
	if g.arcade_horde: g.arcade_horde.refresh_pressure()
	if is_instance_valid(tide_fx): tide_fx.tick(dt)
	var cap := int(opening.cap)
	var remaining_burst: int=opening.get("maxBurst",1000)
	enemies=enemies.filter(func(e): return e.hp>0)
	while remaining_burst>0 and spawn_index<opening.queue.size() and elapsed+.000001>=float(opening.queue[spawn_index].startAt)+departure_delay:
		var scheduled: Dictionary=opening.queue[spawn_index]
		var capacity := cap + int(scheduled.get("arcade_elite",false))
		if enemies.size()>=capacity:
			departure_delay+=dt
			break
		_spawn(scheduled)
		spawn_index+=1
		remaining_burst-=1
		var flank: Dictionary=opening.get("flank",{})
		if not flank.is_empty() and spawn_index==int(flank.warnAfter) and not active_portals.has(int(flank.index)):
			warning="Следующий натиск: "+_portal_name(int(flank.index)) if g.arcade_horde or not is_instance_valid(g.raid_forest) else "Атака со всех сторон"
			warning_until=elapsed+3.8
			flank_order={"portal":int(flank.index),"time":g.now,"wave":wave}
			g.events.append({"kind":"flankWarning","portal":String(g.data.meta.portals[int(flank.index)].id),"wave":wave})
	_sample_crowd()
	raid_path_budget=3
	if horde_kernel:
		horde_kernel.obstacles(g.build.records,g.position_xz,not g.crew.local_player and g.build.storeys.slots.is_empty())
	var has_rocks: bool=g.battle_forge and not g.battle_forge.combat.stones.is_empty()
	for foe in enemies:
		if foe.hp<=0 or fire<=0: continue
		if foe.has("forge_time"): _slow_attack(foe,dt)
		if foe.has("forge_sheep") and _flee_as_sheep(foe,dt): continue
		_guide(foe)
		if horde_kernel and foe.has("native_gait") and not foe.has("siege_target") and not foe.has("arcade_detour") and not _special_attack_near(foe) and (not has_rocks or g.battle_forge.combat.blocking_stone(foe.at,1.8).is_empty()):
			var target: Vector2=foe.goal
			foe.goal=_lane_target(foe,target)
			var step: Vector3=horde_kernel.advance(foe,dt,raid_leads)
			foe.goal=target
			if step.z>=0:
				_pose(foe,Vector2(step.x,step.y),step.z,dt)
				continue
		_enemy(foe,dt)
	if fire<=0:
		if g.fort_test:
			g.fort_test.end("defeat")
			return
		if g.creator:
			g.creator.finish("defeat")
			return
		phase="lose"
		if g.arcade_horde:
			g.arcade_horde.targets.reset()
			g.arcade_horde.collect()
		if is_instance_valid(g.day_cycle): g.day_cycle.wave_lost()
		_clear_raid_fx()
		rifts.reset()
		heavy.reset()
		roller.prepare()
		throwers.reset()
		hexes.reset()
		traps.reset()
		g._say("Костёр погас. Esc — вернуться в меню")
		return
	traps.tick()
	roller.tick()
	throwers.tick()
	hexes.tick()
	archers.tick()
	if g.fort_test: g.fort_test.tick()
	if arcade_volley: arcade_volley.tick(dt)
	_turrets(dt)
	heavy.tick(dt)
	if g.arcade_horde: g.arcade_horde.targets.artillery()
	if g.battle_forge:
		g.battle_forge.combat.tick()
		g.battle_forge.tick_wave()
	enemies=enemies.filter(func(e): return e.hp>0)
	rifts.tick()
	if spawn_index==opening.queue.size() and enemies.is_empty() and throwers.shots.is_empty() and hexes.shots.is_empty() and archers.shots.is_empty():
		if g.arcade_horde:
			_cleared()
			return
		traps.reset()
		if g.creator: g.creator.finish("cleared")
		elif g.fort_test: g.fort_test.end("victory")
		else: _cleared()

func refresh_breach_marker() -> void:
	if DisplayServer.get_name()=="headless" or g.creator: return
	var row: Dictionary=g.build.records.get(latest_breach.get("id",""),{})
	var active: bool=not row.is_empty() and row.hp<=0 and g.position_xz.distance_to(latest_breach.at)<28.0 and phase in ["prep","wave"]
	if not active:
		if is_instance_valid(breach_marker): breach_marker.hide()
		return
	if not is_instance_valid(breach_marker):
		breach_marker=Label3D.new()
		breach_marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		breach_marker.font_size=42
		breach_marker.outline_size=8
		breach_marker.pixel_size=.008
		breach_marker.modulate=Color("#ffd387")
		breach_marker.outline_modulate=Color("#261419")
		add_child(breach_marker)
	breach_marker.position=_world(latest_breach.at,2.4)
	breach_marker.text="Пролом · J" if phase=="prep" and row.type in ["wall","fence"] and g.position_xz.distance_to(latest_breach.at)<=3.5 else "Пролом"
	breach_marker.show()

func reward_readout() -> String:
	if phase!="prep" or g.creator or g.fort_test or last_clear.is_empty() or g.now>=float(last_clear.at)+REWARD_READOUT_SECONDS:
		return ""
	var reward: Dictionary=last_clear.reward
	return "Волна %d отбита   ·   Дерево +%d   Камень +%d   Осколки +%d"%[last_clear.wave,reward.wood,reward.stone,reward.shard]

func prep_breach() -> Dictionary:
	if phase!="prep" or g.creator or g.fort_test: return {}
	var row: Dictionary=g.build.records.get(latest_breach.get("id",""),{})
	if not row.is_empty() and g.build._rebuildable(row) and g.position_xz.distance_to(_point(row))<28.0: return row
	return {}

func label() -> String:
	match phase:
		"prep":
			var first := front_label()
			return "Костёр %d  ·  Волна %d: %s   ·   Enter — начать"%[fire,wave,first]
		"wave":
			var tip := warning if elapsed<warning_until else "Q — первый залп" if not first_shot and first_rig!="" else front_label()
			return "Костёр %d  ·  Волна %d: %d / %d  ·  %s"%[fire,wave,kills,opening.queue.size(),tip]
		_: return "Костёр погас на волне %d  ·  Esc — меню"%wave
