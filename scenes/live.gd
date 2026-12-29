extends Node3D
## One playable session on the chosen map. The arcade controller owns the wave
## clock, economy and recurring bosses. The live scene handles movement, input and aiming.
const LANG = preload("res://scenes/language.gd")

signal return_to_menu
signal restart_fort(staged: bool)
const MAIN = preload("res://scenes/main_mode.gd")
const BUILD = preload("res://scenes/build.gd")
const SIEGE = preload("res://scenes/siege.gd")
const CREW = preload("res://scenes/companion.gd")
const DamageType = preload("res://scenes/damage_type.gd")
var engineering:Control
var damage_type:DamageType
var siege: Node3D
const PROGRESS = preload("res://scenes/progression.gd")
const RUNE = preload("res://scenes/rune_hammer.gd")
var progress: Node3D
var rune_hammer: Node3D
var crew: Node3D
var contacts := preload("res://scenes/body_contacts.gd").new()
var build: Node3D
var watchtower: Node3D
const VIDEO = preload("res://scenes/video_options.gd")
const HERO_MAX_HP := 100
const HERO_WALK_SPEED := 6.1
const HERO_RUN_SPEED := 8.7
const RESCUE_DISTANCE := 1.9
const RESCUE_SECONDS := .96
var hp := HERO_MAX_HP
var down_at := -1.0
var hit_at := -10.0
var recover_at := -1.0
var rescue_since := -1.0
var down_pose := 0.0
var map_id := ""
var data: Dictionary
var cam: Camera3D
var crosshair: Control
var actor: Node3D
var companion: Node3D
var terrain: Node3D
var meshes := {}
var batches := {}
var resources := {}
var stock := {}
var bag := {}
var events: Array = []
var buckets := {}
const WoodlandMotion = preload("res://scenes/woodland_motion.gd")
var woodland:=WoodlandMotion.Grove.new()
var woodland_walk:=WoodlandMotion.new()

var guarded_treasure: Node3D
var axes := Vector2.ZERO
var pace := Vector2.ZERO
var position_xz := Vector2.ZERO
var air := 0.0
var floor_id := ""
var lift_velocity := 0.0
var jump_buffer := 0.0
var now := 0.0
var yaw := 0.0
var visual_yaw := 0.0
var hero_motion = preload("res://scenes/hero_motion.gd").new()
var hero_kit := preload("res://scenes/hero/arsenal.gd").new()
var hero_gear := preload("res://scenes/hero/gear.gd").new()
var hero_action := preload("res://scenes/hero/action.gd").new()
var hero_camera := preload("res://scenes/hero/camera_motion.gd").new()
var hero_expression := preload("res://scenes/hero_expression.gd").new()
const Mantle = preload("res://scenes/hero_mantle.gd")
const Footing = preload("res://scenes/hero_footing.gd")
var mantle: Mantle
var footing: Footing
var melee_fx: Node3D
var last_enemy_contact: Dictionary={}
var tide_stride := {}
const TideLocomotion = preload("res://scenes/orc_tide_locomotion.gd")
const TowerFraming = preload("res://scenes/tower_framing.gd")
const OVERHEAD_HEIGHT := TowerFraming.BASE_HEIGHT
var _tower_framing := TowerFraming.new()
const DEFAULT_DISTANCE := 7.7
const MAX_DISTANCE := 11.0*1.15
var overhead := true
var pitch := deg_to_rad(32.0)
var _other_pitch := .38
var distance := DEFAULT_DISTANCE
var local_framing := Vector2.ZERO
var local_zoom := 0.0
var _steady_height := OVERHEAD_HEIGHT
var _auto_zoom := 0.0
var _threat_zoom := 0.0
var _threat_timer := 0.0
var _camera_floor := 0.0
var stride := 0.0
var stride_speed := 0.0
var stride_vector := Vector2.ZERO
var attack_at := -1.0
var melee_held := false
var melee_queued := false
var contact_at := -1.0
var last_attack := -10.0
var target_id := ""
var message := ""
var message_until := 0.0
var motion_keys := {}
var canvas := CanvasLayer.new()
var readout := Label.new()
var prompt := Label.new()
var preview := preload("res://scenes/field_guide.gd").new()
var shortcuts_open := false
const UI = preload("res://scenes/ember_ui.gd")
const BUILD_SLOTS := ["wall", "turret", "catapult", "cannon"]
var armory: Control
var hero_hud: Button
var pause_menu: Control
var field_hud: Control
var summary: Control
var random := RandomNumberGenerator.new()
var debris: Node3D
var updating := false
var play_focused := true
var field_stones: Node3D
var siege_audio: Node3D
const CampLife = preload("res://scenes/camp_life.gd")
var camp_life: Node3D
var raid_forest: Node3D
var scenery := preload("res://scenes/scenery.gd").new()
var hit_flash := preload("res://scenes/hit_flash.gd").new()
var arcade_horde: Node
var hearth_call: Node3D
var lens: CanvasLayer
var battle_forge: Node
var experience: Node

func open(id: String, camera: Camera3D, ui := true, mode: String = MAIN.ID, sun: DirectionalLight3D=null, light: Environment=null) -> void:
	if id != MAIN.MAP_ID or mode != MAIN.ID: return
	map_id = id
	arcade_horde=preload("res://scenes/arcade_horde.gd").new()
	add_child(arcade_horde)
	hearth_call=preload("res://scenes/hearth_call.gd").new()
	add_child(hearth_call)
	cam = camera
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s-live.json" % id))
	stock = data.meta.stock.duplicate()
	bag = data.meta.players.host.bag.duplicate()
	var terrain_path := "res://assets/%s-live.gltf" % id
	if not ResourceLoader.exists(terrain_path):
		terrain_path = "res://assets/%s-live.glb" % id
	terrain = load(terrain_path).instantiate()
	_clear_legacy_camp()
	add_child(terrain)
	var heroes: Node3D = load("res://assets/%s-live-heroes.glb" % id).instantiate()
	# The exported pair shares one scene. Only a connected human can add P2.
	heroes.find_child("Hero_guest",true,false).free()
	add_child(heroes)
	actor = heroes.find_child("Hero_host", true, false)
	for key in ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]:
		var part: Node3D = actor.find_child(key,true,false)
		if part:
			motion_keys[key] = [part, part.position, part.rotation]
	preload("res://scenes/axe_trail.gd").setup_grip(actor)
	hero_expression.setup(actor)
	if DisplayServer.get_name()!="headless":
		preload("res://scenes/frontier_finish.gd").apply(actor,true)
		mantle=Mantle.new()
		mantle.fit(actor,motion_keys.BodyPivot[0])
		footing=Footing.new()
		footing.fit(actor)
	woodland_walk.setup(actor,motion_keys,-1)
	for node in terrain.find_children("Gather_*", "Node3D", true, false):
		meshes[String(node.name).trim_prefix("Gather_")] = node
	preload("res://scenes/frontier_clearings.gd").apply(data,meshes)
	for row in data.resources:
		resources[row.id] = row
	_restore_batches()
	preload("res://scenes/meadow.gd").apply(terrain,id)
	_index_solids()
	raid_forest=preload("res://scenes/raid_forest.gd").new()
	add_child(raid_forest)
	raid_forest.setup(self)
	scenery.setup(self)
	var spawn: Dictionary = data.meta.players.host
	position_xz = Vector2(spawn.x,spawn.z)
	random.seed = 430
	add_child(canvas)
	canvas.add_child(readout)
	canvas.add_child(prompt)
	canvas.add_child(preview)
	if ui:
		_create_ui()
		updating = true
	build = BUILD.new()
	add_child(build)
	build.setup(self)
	siege=SIEGE.new()
	add_child(siege)
	siege.setup(self)
	if DisplayServer.get_name()!="headless": enable_damage_type()
	camp_life=CampLife.new()
	add_child(camp_life)
	camp_life.setup(self)
	siege_audio=preload("res://scenes/siege_audio.gd").new()
	add_child(siege_audio)
	siege_audio.setup(self)
	if DisplayServer.get_name()!="headless":
		melee_fx=preload("res://scenes/melee_impact_fx.gd").new()
		add_child(melee_fx)
		melee_fx.setup(actor)
	crew=CREW.new()
	add_child(crew)
	crew.setup(self)
	if not play_focused: crew.set_local_focus(false)
	progress=PROGRESS.new()
	add_child(progress)
	progress.setup(self)
	rune_hammer=RUNE.new()
	add_child(rune_hammer)
	rune_hammer.setup(self)
	hero_kit.setup(self)
	hero_gear.fit(motion_keys,rune_hammer.axe_mesh)
	field_stones=preload("res://scenes/field_stones.gd").new()
	add_child(field_stones)
	field_stones.setup(self)
	watchtower=preload("res://scenes/watchtower.gd").new()
	add_child(watchtower)
	watchtower.setup(self)
	var map_life:=preload("res://scenes/map_life.gd").new()
	map_life.name="MapLife"
	add_child(map_life)
	map_life.setup(self)
	arcade_horde.setup(self,ui,sun,light)
	hearth_call.setup(self)
	battle_forge = preload("res://scenes/battle_forge.gd").new()
	add_child(battle_forge)
	battle_forge.setup(self, ui)
	if ui:
		engineering=preload("res://scenes/engineering_panel.gd").new()
		canvas.add_child(engineering)
		engineering.setup(self)
	experience = preload("res://scenes/hero_experience.gd").new()
	add_child(experience)
	experience.setup(self, ui)
	if ui:
		armory=preload("res://scenes/hero/armory.gd").new()
		canvas.add_child(armory)
		armory.setup(self)
		hero_hud=preload("res://scenes/hero/hud.gd").new()
		field_hud.add_child(hero_hud)
		hero_hud.setup(self)
		pause_menu = preload("res://scenes/pause_menu.gd").new()
		canvas.add_child(pause_menu)
		pause_menu.setup(self)
		var starter: int = battle_forge.starter_id
		_say(LANG.t("Стартовая карта  ·  %s  ·  3") % battle_forge.combat.rules.catalog[starter].name)
	if ui and DisplayServer.get_name()!="headless":
		lens=preload("res://scenes/frontier_lens.gd").new()
		add_child(lens)
		lens.setup(self)
	_update_view(0.0,true)
	if ui: _update_hud()

# Pause keeps this session alive. Refresh text and drawing caches only, without
# ticking combat, changing the focused tower or dealing a new hand.
func refresh_language() -> void:
	battle_forge.refresh_language()
	build.upgrades.refresh_language()
	if not is_instance_valid(field_hud): return
	engineering.refresh_language()
	hero_hud.refresh()
	field_hud.journal.text = LANG.t("Журнал рецептов")
	field_hud.queue_redraw()
	experience.overlay.queue_redraw()
	# Drop a short-lived notification assembled in the previous language.
	message_until = 0.0
	build.preview()
	if build.records.has(build.focused_id):
		build.show_focus(build.records[build.focused_id])
	arcade_horde.refresh_language()
	arcade_horde.hud()
	prompt.visible = not prompt.text.is_empty()

func _clear_legacy_camp() -> void:
	# The export also contains a baked copy of each loose throwing stone.
	for pattern in ["Camp watch*", "Preparation approach signs*", "Frontier yard*paired workcourt*", "Stoneborn workshop*", "Field stone*ready to pick up*"]:
		for prop in terrain.find_children(pattern,"Node3D",true,false):
			prop.free()
	# The supply chest has an unnamed root. Wilderness caches share its lid mesh.
	var at := Vector2(data.meta.chest.x,data.meta.chest.z)
	for lid: Node3D in terrain.find_children("Shared chest lid*","Node3D",true,false):
		var chest := lid.get_parent_node_3d()
		if Vector2(chest.position.x,chest.position.z).distance_squared_to(at)<.01:
			chest.free()
	for i in range(data.solids.size()-1,-1,-1):
		if data.solids[i][7] in ["chest","workbench"]:
			data.solids.remove_at(i)

func enable_damage_type() -> void:
	if is_instance_valid(damage_type): return
	damage_type=DamageType.new()
	damage_type.name="CarvedDamage"
	add_child(damage_type)
	damage_type.setup()

func show_damage(target: StringName, at: Vector3, dealt: int, kind: StringName) -> void:
	if is_instance_valid(damage_type): damage_type.push(target,at,dealt,kind,now,position_xz,cam)

func _create_ui() -> void:
	field_hud = preload("res://scenes/game_hud.gd").new()
	canvas.add_child(field_hud)
	canvas.move_child(field_hud, 0)
	field_hud.setup(self)
	crosshair = preload("res://scenes/building_focus.gd").new()
	field_hud.add_child(crosshair)

func build_slot_price(index: int) -> String:
	var kind: String = BUILD_SLOTS[index]
	if index >= 1:
		var count: int = battle_forge.base_count(kind)
		if count == 0: return LANG.t("Нет карты")
		return LANG.t("Карта ×%d") % count if count < 100 else LANG.t("Карта ×99+")
	return arcade_horde.section_label()

func select_build_slot(index: int) -> void:
	if index < 0 or index >= BUILD_SLOTS.size() or hp <= 0 or siege.phase == "lose": return
	build.cancel_dismantle()
	build.cancel_repair()
	build.last_hint = ""
	var kind: String = BUILD_SLOTS[index]
	if build.is_barrier(kind): build.choose(kind)
	else: battle_forge.select_arcade_rig(kind)
	if is_instance_valid(field_hud):
		arcade_horde.updated = -10.0
		_update_hud()

var batch_matrices := {}

func _restore_batches() -> void:
	preload("res://scenes/map_palette.gd").restore_world(terrain)
	var wind_cache: Dictionary={}
	var wind_slots:=CampLife.forest_slots(resources,data.slots)
	CampLife.sway_standing(meshes,resources,wind_cache)
	var markers := {}
	for node in terrain.find_children("NativeBatch_*","MeshInstance3D",true,false):
		markers[String(node.name)] = node
	for row in data.instanceSets:
		if not markers.has(row.key): continue
		var marker: MeshInstance3D = markers[row.key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = row.colors != null
		batch.use_custom_data = wind_slots.has(row.key)
		batch.mesh = marker.mesh
		var arr: Array = row.matrices
		batch_matrices[row.key]=arr
		batch.instance_count = int(arr.size()/16.0)
		for j in batch.instance_count:
			batch.set_instance_transform(j,_matrix(arr,j*16))
			if batch.use_colors:
				batch.set_instance_color(j,Color(row.colors[j*3],row.colors[j*3+1],row.colors[j*3+2]))
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = batch
		preload("res://scenes/map_palette.gd").restore_batch_colors(inst, row.matrices)
		inst.transform = marker.transform
		marker.get_parent().add_child(inst)
		marker.hide()
		if wind_slots.has(row.key): CampLife.sway_batched(inst,wind_slots[row.key],self,wind_cache)
		batches[row.key] = inst
	arcade_horde.lighting.landscape.trees.assign(wind_cache.values())

func _matrix(a: Array,i: int) -> Transform3D:
	return Transform3D(Basis(Vector3(a[i],a[i+1],a[i+2]),Vector3(a[i+4],a[i+5],a[i+6]),Vector3(a[i+8],a[i+9],a[i+10])),Vector3(a[i+12],a[i+13],a[i+14]))

func _index_solids() -> void:
	for s in data.solids: _index_one_solid(s)

func _index_one_solid(s: Array) -> void:
	woodland.add(s,resources)
	for x in range(floori((minf(s[0],s[2])-s[4]-.4)/5.0),floori((maxf(s[0],s[2])+s[4]+.4)/5.0)+1):
		for z in range(floori((minf(s[1],s[3])-s[4]-.4)/5.0),floori((maxf(s[1],s[3])+s[4]+.4)/5.0)+1):
			var key := Vector2i(x,z)
			if not buckets.has(key): buckets[key] = []
			buckets[key].append(s)

func _surface(at: Vector2, values: Array) -> float:
	var limit := int(data.meta.limit)
	var w := limit*2+1
	var x := clampf(at.x+limit,0,w-1)
	var z := clampf(at.y+limit,0,w-1)
	var x0 := floori(x)
	var z0 := floori(z)
	var x1 := mini(w-1,x0+1)
	var z1 := mini(w-1,z0+1)
	return lerpf(lerpf(values[z0*w+x0],values[z0*w+x1],x-x0),lerpf(values[z1*w+x0],values[z1*w+x1],x-x0),z-z0)

func ground(at: Vector2) -> float:
	return _surface(at,data.ground)

func _gap(point: Vector2,s: Array) -> float:
	var a := Vector2(s[0],s[1])
	var b := Vector2(s[2],s[3])
	if a.is_equal_approx(b): return point.distance_to(a)
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point,a,b))

func _blocked(from: Vector2,to: Vector2,height: float, padding := .32, ignore := "", escape := true, camera_ray := false) -> bool:
	if is_instance_valid(build) and build.blocking(from,to,height,padding,escape): return true
	var key := Vector2i(floori(to.x/5.0),floori(to.y/5.0))
	for s: Array in buckets.get(key,[]):
		# The hearth's 100 m column prevents crossing the fire on foot.
		# It's not an opaque pillar between the lens and the player.
		if camera_ray and s.size()>7 and s[7]=="campfire": continue
		if absf(to.x-float(s[0]))>float(s[4])+padding and s[0]==s[2]: continue
		if absf(to.y-float(s[1]))>float(s[4])+padding and s[1]==s[3]: continue
		var id: String = "" if s[6]==null else str(s[6])
		if height>=float(s[5]) or id!="" and (id==ignore or int(resources[id].hp)<=0): continue
		var gap := _gap(to,s)
		if gap<float(s[4])+padding and (not escape or gap<=_gap(from,s)+.0001):
			return true
	return false

func _line_clear(to: Vector2,id: String) -> bool:
	for i in range(1,11):
		var at := position_xz.lerp(to,float(i)/10.0)
		if _blocked(at,at,air,.04,id,false): return false
	return true

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		_set_play_focus(false)
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:
		_set_play_focus(true)

func _set_play_focus(focused: bool) -> void:
	if play_focused==focused: return
	play_focused=focused
	if not focused:
		pace=Vector2.ZERO
		cancel_melee_input()
		if is_instance_valid(build):
			build.cancel_wall()
			build.cancel_dismantle()
			build.cancel_repair()
			build.crew_repair.stop(self)
	if is_instance_valid(crew): crew.set_local_focus(focused)
	if is_instance_valid(siege_audio): siege_audio.set_focused(focused)

func _offer_level_reward() -> bool:
	if siege.phase in ["lose","victory"]:
		if is_instance_valid(field_hud) and not is_instance_valid(summary):
			summary = preload("res://scenes/round_summary.gd").new()
			canvas.add_child(summary)
			summary.present(self)
		return true
	if not experience or experience.pending == 0 or not experience.overlay: return false
	experience.overlay.present()
	return true

func _physics_process(dt: float) -> void:
	if not updating or not play_focused: return
	if _offer_level_reward(): return
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if crew.local_player: crew.sample_local_input()
	tick(dt,keys.rotated(-yaw),Input.is_physical_key_pressed(KEY_SHIFT))
	_update_view(dt)
	build.tick_dismantle(dt)
	build.tick_repair(dt)
	build.tick_wall(dt)
	build.preview()
	_update_hud()
	# Finish the damage pass first, even if a single hit earns several levels.
	_offer_level_reward()

func tick(dt: float, input: Vector2, run := false) -> void:
	now += dt
	if not hit_flash.active.is_empty(): hit_flash.advance(now)
	_update_rescue()
	if hp<=0:
		input=Vector2.ZERO
		pace=Vector2.ZERO
	if siege.phase in ["lose","victory"]: return
	experience.tick(dt)
	var old := position_xz
	var magnitude := input.length()
	var burst:=now-dt<hero_kit.dash_start+hero_kit.DASH_TIME
	var steps := ceili(dt/(.008 if burst else .025))
	var slice := dt/float(maxi(1,steps))
	for i in steps:
		if is_instance_valid(watchtower) and watchtower.climb_step(slice): continue
		var old_ground := ground(position_xz)
		var before := old_ground+air
		var grounded: bool= air<=.0001 or (floor_id!="" and build.records.has(floor_id) and build.records[floor_id].hp>0)
		if grounded and jump_buffer>0 and now<=jump_buffer:
			jump_buffer = 0
			lift_velocity = 8.6
			grounded=false
			floor_id=""
		var speed := (HERO_RUN_SPEED if run else HERO_WALK_SPEED)*float(rune_hammer.speed())*(1.0-.28*_surface(position_xz,data.wet) if grounded and floor_id=="" else 1.0)
		if engineering: speed*=float(engineering.lab.hero_speed)
		var aim := input.limit_length(1.0)*speed*float(arcade_horde.SPEED)
		var alignment := input.dot(pace)/maxf(.001,magnitude*pace.length())
		var accelerate := run and alignment>.86 and pace.length()>3.4 and pace.length()<aim.length()-.25
		var rate := (9.5 if magnitude>.01 else 2.4) if not grounded else (14.0 if accelerate else 44.0) if magnitude>.01 else 68.0
		pace = pace.lerp(aim,1.0-exp(-rate*slice))
		if pace.length()<.035: pace=Vector2.ZERO
		var predicted := before
		if not grounded:
			var gravity := 22.0 if lift_velocity>0 else 29.0
			predicted=build.storeys.ceiling(position_xz,before,before+lift_velocity*slice-.5*gravity*slice*slice)
			lift_velocity=0.0 if predicted==before and lift_velocity>0 else lift_velocity-gravity*slice
		var move_height := maxf(0,predicted-old_ground)
		var offset:=pace*slice
		var frame_start:=now-dt+slice*i
		var lunge:=burst and frame_start<hero_kit.dash_start+hero_kit.DASH_TIME and hp>0
		if lunge: offset=hero_kit.displacement(frame_start,frame_start+slice)
		var slice_origin:=position_xz
		var want := (position_xz+offset).clamp(Vector2.ONE*-float(data.meta.limit),Vector2.ONE*float(data.meta.limit))
		if floor_id=="" and before>predicted and _blocked(position_xz,position_xz,move_height,.32,"",false) and not _blocked(position_xz,position_xz,air,.32,"",false):
			predicted=before
			move_height=air
			lift_velocity=0
		if not _blocked(position_xz,want,move_height):
			position_xz=want
		else:
			var x := Vector2(want.x,position_xz.y)
			var z := Vector2(position_xz.x,want.y)
			if not _blocked(position_xz,x,move_height): position_xz=x
			elif not _blocked(position_xz,z,move_height): position_xz=z
		if lunge:
			hero_kit.moved(position_xz.distance_to(slice_origin))
			if is_instance_valid(melee_fx):
				melee_fx.technique.step(frame_start,Vector3(slice_origin.x,before+.05,slice_origin.y),hero_kit.weapon)
		var local_ground := ground(position_xz)
		var landing: Array=build.storeys.contact(position_xz,before,predicted,grounded,floor_id)
		if landing[0]=="" and is_instance_valid(watchtower):
			var perch: Array=watchtower.platform(position_xz,before,predicted,floor_id)
			if not perch.is_empty(): landing=perch
		var prior_floor := floor_id
		floor_id=landing[0]
		if floor_id!="":
			air=maxf(0,float(landing[1])-local_ground)
			lift_velocity=0
		elif grounded and prior_floor=="" or predicted<=local_ground:
			air=0
			lift_velocity=0
		else:
			air=predicted-local_ground
	if contact_at>=0 and now>=contact_at:
		contact_at = -1
		_impact()
	hero_kit.tick()
	if hp<=0 or build.selected!="":
		cancel_melee_input()
	elif melee_queued or melee_held:
		_try_melee()
	var travel := position_xz-old
	hero_motion.movement(travel,dt,now)
	stride_speed = lerpf(stride_speed,travel.length()/maxf(dt,.001),1.0-exp(-22.0*dt))
	if travel.length()>.00025:
		if air<=.02 or floor_id!="":
			stride = fposmod(stride+travel.length()/_step_length(),1.0)
		stride_vector = stride_vector.lerp(travel.normalized(),1.0-exp(-26.0*dt))
	for i in steps:
		arcade_horde.tick(slice)
		hearth_call.tick(slice)
		siege.tick(slice)
		if crew.local_player: crew.tick(slice)
		contacts.solve(self)
		rune_hammer.tick(slice)
	raid_forest.renew()
	field_stones.tick(dt)
	_update_effects(dt)
	siege_audio.tick(dt)
	arcade_horde.compact_log()
	if is_instance_valid(watchtower): watchtower.tick(dt)

func jump() -> void:
	if hp>0 and not hero_kit.dashing(): jump_buffer = now+.17

# Melee requires reach, same elevation band and clear line at contact.
func hero_melee_reachable(at: Vector2, reach: float) -> bool:
	if hp<=0 or siege.phase!="wave" or at.distance_squared_to(position_xz)>reach*reach:
		return false
	var y := ground(position_xz)+air
	if absf(y-ground(at))>.85: return false
	return siege.projectile_clear(Vector3(at.x,ground(at)+.58,at.y),Vector3(position_xz.x,y+.56,position_xz.y),"",floor_id)

func hurt_hero(amount: int, source: String, impact_from := Vector2.INF, impact_style := &"", local_guard := false) -> bool:
	if amount<=0 or hp<=0 or now<recover_at or (siege.phase!="wave" and not (local_guard and siege.phase=="prep")): return false
	amount=siege.incoming_damage(source,"host",amount)
	if amount==0: return true
	var before:=hp
	hp=maxi(0,hp-amount)
	show_damage(&"Viking/host",Vector3(position_xz.x,ground(position_xz)+air+1.79,position_xz.y),before-hp,
		DamageType.CRUSH if impact_style==&"overhead" else DamageType.INCOMING)
	hit_at=now
	field_stones.windup.clear()
	events.append({"kind":"heroHit","source":source,"hp":hp,"at":position_xz,"heavy":impact_style==&"overhead"})
	if impact_from.is_finite(): _enemy_contact(impact_from,impact_style,amount,source)
	if hp==0:
		build.cancel_wall()
		build.cancel_repair()
		cancel_melee_input()
		down_at=now
		rescue_since=-1.0
		pace=Vector2.ZERO
		jump_buffer=0.0
		contact_at=-1.0
		attack_at=-1.0
		last_attack=-10.0
		hero_motion.cancel_strike()
		hero_kit.cancel()
		rune_hammer.thunder_end=-1.0
		build.hide_selection()
		events.append({"kind":"heroDown","source":source,"at":position_xz})
		_say(revive_hint())
	return true

# Called only by an accepted, line-tested blow, after HP is committed.
# Projectile, dive, poison and generic scripted damage keep their own cues.
func _enemy_contact(from: Vector2, style: StringName, damage: int, source: String) -> void:
	var away:=from.direction_to(position_xz)
	if away.is_zero_approx(): away=Vector2.DOWN.rotated(-visual_yaw)
	var high:=1.26 if style==&"overhead" else .85 if style==&"rising" else 1.04
	# The previous contact point was inside the torso mesh from most views.
	var rim:=.50 if style==&"overhead" else .55 if style==&"rising" else .58
	var edge:=position_xz-away*rim
	var at:=Vector3(edge.x,ground(position_xz)+air+high,edge.y)
	var planted:=floor_id!="" or (air<.04 and absf(lift_velocity)<.10)
	var strength:=.46+.47*smoothstep(4.0,21.0,float(damage))
	if style==&"overhead": strength=maxf(.80,strength)
	last_enemy_contact={"kind":"heroContact","source":source,"at":at,"away":away,"timestamp":now,
		"style":style,"damage":damage,"planted":planted,"strength":strength,"fatal":hp==0}
	events.append(last_enemy_contact)
	if is_instance_valid(melee_fx): melee_fx.enemy_contact(last_enemy_contact)
	if hp>0 and hero_motion.has_method("receive_hit"):
		if hero_motion.get_method_argument_count("receive_hit")>=6:
			hero_motion.call("receive_hit",away,strength,now,planted,style==&"overhead",style)
		else:
			hero_motion.call("receive_hit",away,strength,now,planted,style==&"overhead")

const RESPAWN_SECONDS := 10.0

func revive_hint() -> String:
	if crew.local_player and rescue_since>=0.0: return LANG.t("Второй игрок поднимает тебя…")
	return LANG.t("До возвращения к костру  ·  ") + UI.seconds(ceili(maxf(0,RESPAWN_SECONDS-(now-down_at))))

func _update_rescue() -> void:
	if hp>0 or not siege.phase in ["wave","prep"]: return
	var ally: Vector2=crew.at
	var eligible: bool = crew.local_player and crew.hp>0 and air<.24 and ground(position_xz)-ground(ally)<.45 and ground(ally)-ground(position_xz)<.45 and ally.distance_to(position_xz)<RESCUE_DISTANCE and crew._clear(ally,position_xz)
	if eligible:
		if rescue_since<0.0: rescue_since=now
		elif now-rescue_since>=RESCUE_SECONDS:
			_revive_hero(false)
			return
	else: rescue_since=-1.0
	if now-down_at>=RESPAWN_SECONDS: _revive_hero(true)

func _revive_hero(fallback: bool) -> void:
	if fallback:
		var spawn: Dictionary=data.meta.players.host
		var preferred:=Vector2(-1.5,3.25)
		var home_point:=Vector2(spawn.x,spawn.z)
		for point in [preferred,home_point,preferred+Vector2(-1,0),preferred+Vector2(1,0),preferred+Vector2(0,1)]:
			if not _blocked(point,point,0.0,.32,"",false):
				position_xz=point
				floor_id=""
				air=0.0
				break
		pace=Vector2.ZERO
	hp=roundi(hero_kit.max_health()*.55)
	down_at=-1.0
	rescue_since=-1.0
	recover_at=now+1.25
	events.append({"kind":"heroRevived","method":"camp" if fallback else "companion","hp":hp})
	_say(LANG.t("Костёр вернул тебя в бой") if fallback else LANG.t("Второй игрок поставил тебя на ноги"))

func _step_length() -> float:
	return .88+1.71*clampf(stride_speed/8.5,0,1)

func _pose(dt: float) -> void:
	var action:Dictionary=hero_motion.strike_pose(now) if hp>0 and last_attack>=0 else {}
	var active:=not action.is_empty()
	var attack_mix:=float(action.get("mix",0.0))
	var stone: bool=not field_stones.windup.is_empty()
	visual_yaw=hero_motion.facing(yaw,false,hp<=0,stone,field_stones.heading() if stone else yaw,now,dt)
	actor.rotation.y=visual_yaw
	down_pose=lerpf(down_pose,1.0 if hp<=0 else 0.0,1.0-exp(-11.0*dt))
	if hp<=0: hero_motion.clear_hit()
	var hurt:Dictionary=hero_motion.received_pose(now,visual_yaw)
	# Hazards without directional melee contact keep the legacy small cue.
	var fallback:=.19*(1.0-smoothstep(0.0,.22,now-hit_at)) if hurt.is_empty() and hp>0 else 0.0
	actor.rotation.z=down_pose*1.38+fallback*(1.0-down_pose)
	var local_travel := stride_vector.rotated(visual_yaw)
	var amount := smoothstep(0,2.5,stride_speed)
	var support := .585-.05*clampf((stride_speed-4.9)/4.3,0,1)
	var length := _step_length()
	var in_flight:=floor_id=="" and (air>.003 or absf(lift_velocity)>.05)
	var takeoff:Dictionary=tide_stride.get("walk",{})
	var jump_lead:=stride
	if in_flight and not hero_motion.airborne and not takeoff.is_empty():
		jump_lead=.20 if int(takeoff.swing if takeoff.swing>=0 else takeoff.next)==0 else .70
	var touched_down:bool=hero_motion.airborne and not in_flight
	var jump_pose: Dictionary=hero_motion.jump_pose(in_flight,lift_velocity,air,stride_speed,jump_lead,now,motion_keys)
	var flight:=float(jump_pose.get("strength",0.0))
	var j: Array=jump_pose.get("v",[])
	var jump_arms:=1.0-.91*(1.0 if stone else attack_mix)
	# Use the same speed scale as tick(). Comparing world units directly
	# to the base run speed put an ordinary walk almost fully into sprint.
	var sprint:=smoothstep(HERO_WALK_SPEED,HERO_RUN_SPEED,stride_speed/float(arcade_horde.SPEED)) if not in_flight and hp>0 else 0.0
	var planted:=false
	# Shared ground-contact animation, without changing input or hero physics.
	# Jumps, downed poses and elevated supports retain their authored poses.
	if floor_id=="" and not in_flight and hp>0 and dt>0.0:
		if tide_stride.is_empty():
			tide_stride={"hero":true,"family":"viking","node":actor,"parts":motion_keys,
				"at":position_xz,"stun":0.0,"profile":{"tempo":.54},"march_id":0}
		tide_stride.at=position_xz
		var grounding:=TideLocomotion.apply(tide_stride,self,dt,now)
		planted=not grounding.is_empty()
		if touched_down and planted and hero_motion.landing_force>.1:
			hero_motion.land_feet(self,motion_keys,tide_stride.walk)
			if is_instance_valid(siege.tide_fx) and _surface(position_xz,data.wet)<.28:
				var sole:Node3D=motion_keys["FootL" if hero_motion.lead==0 else "FootR"][0]
				var puff:=sole.global_position
				puff.y=ground(Vector2(puff.x,puff.z))+.045
				siege.tide_fx.land(puff,stride_vector)
		if planted and sprint>0.0:
			# Raise only the departing heel. The planted sole and ground
			# contacts are still owned by the shared stride solver.
			var walk:Dictionary=tide_stride.walk
			if walk.swing>=0 and not walk.get("settling",false):
				var boot:Node3D=motion_keys["FootL" if walk.swing==0 else "FootR"][0]
				var u:=float(walk.u)
				var lift:=sin(PI*u)*sprint
				boot.position.y+=lift*.105
				boot.rotation.x+=lift*(.38*cos(PI*u)+.11)
		var stamp: Vector3=grounding.get("contact",Vector3.INF)
		if stamp.is_finite() and stride_speed>.7: siege_audio.actors.planted(Vector2(stamp.x,stamp.z))
		if stamp.is_finite() and stride_speed>2.0 and is_instance_valid(siege.tide_fx):
			stamp.y=ground(Vector2(stamp.x,stamp.z))+.045
			siege.tide_fx.step(stamp,stride_vector,false)
	else:
		tide_stride.erase("walk")
	if not planted:
		for i in range(2):
			var row: Array = motion_keys.get("FootL" if i==0 else "FootR",[])
			if row.is_empty(): continue
			var part: Node3D = row[0]
			var t := fposmod(stride+i*.5,1.0)
			var half := length*support*.5
			var u := clampf((t-support)/(1.0-support),0,1)
			var step := half-length*t if t<support else (smoothstep(0,1,u)*2-1)*half
			var h := pow(sin(PI*u),1.55)*.18
			var base: Vector3 = row[1]
			var fit := maxf(.2,part.get_parent().global_transform.basis.get_scale().y)
			part.position = base + Vector3(-local_travel.x*step,h,-local_travel.y*step)*(amount*(1.0-flight)/fit)
			part.rotation=row[2]
			part.rotation.x+=sin(u*TAU)*sin(u*PI)*.28*amount*(1.0-flight)
			if not j.is_empty():
				var k:=1 if i==int(jump_pose.lead) else 4
				var side:=1.0 if i==0 else -1.0
				part.position+=Vector3(side*.055*flight,float(j[k]),float(j[k+1])*float(jump_pose.reach))
				part.rotation.x+=float(j[k+2])
				part.rotation.y+=side*.24*float(jump_pose.tuck)
	if not hurt.is_empty():
		hero_motion.brace_feet(self,motion_keys,stride_speed,in_flight,planted or floor_id!="",hurt)

	# Footfall, stride and actual displacement drive all upper-body beats.
	# Poses blend over the live input; no extra waiting or altered sprint/jump.
	var weight:Dictionary=hero_motion.weight_pose(tide_stride.get("walk",{}),stride,stride_speed,flight,not in_flight and hp>0,sprint,now,dt,1.0 if rune_hammer.equipped else .44)
	var stone_wind:=0.0
	if stone: stone_wind=clampf((now-float(field_stones.windup.start))/float(field_stones.cfg.setup),0,1)
	var stone_release:=1.0-smoothstep(0,.25,now-float(field_stones.released_at))
	var release:=1.0-smoothstep(.03,.31,now-float(rune_hammer.throw_at))
	var catch_beat:=1.0-smoothstep(0,.23,now-float(rune_hammer.catch_at))
	var quiet:bool=hp>0 and planted and stride_speed<.2 and not active and not stone and hurt.is_empty() and release+catch_beat+stone_release<.015 and build.selected=="" and rune_hammer.flight.is_empty()
	var idle:=float(hero_motion.rest_pose(quiet,dt))
	var breath:=sin(now*2.58+.19*sin(now*1.1))*idle
	var glance:=float(hero_motion.glance)
	var grip:=float(hero_motion.grip)
	for key in ["HandR","HandL","BodyPivot","HeadPivot"]:
		var row:Array=motion_keys.get(key,[])
		if row.is_empty(): continue
		var part:Node3D=row[0]
		part.rotation=row[2]
		part.position=row[1]
		if key=="HandR" or key=="HandL":
			var weapon_hand:bool=key=="HandR"
			var side:=-1.0 if weapon_hand else 1.0
			hero_motion.carry(part,weapon_hand,rune_hammer.equipped,weight,1.0-attack_mix,idle,breath)
			if not j.is_empty():
				var k:=11 if weapon_hand else 8
				part.position+=Vector3(side*float(jump_pose.spread),float(j[k]),float(j[k+1]))*jump_arms
				part.rotation.z+=float(j[k+2])*jump_arms
				part.rotation.x+=float(jump_pose.axe)*(1.0 if weapon_hand else -.55)*jump_arms
			if weapon_hand:
				part.rotation.x+=(-1.38*smoothstep(0,.8,stone_wind))+stone_release*.94-release*1.12
				part.rotation.z+=catch_beat*.30
		elif key=="BodyPivot":
			part.rotation.y+=float(weight.chest_yaw)*(1.0-attack_mix*.9)+release*.24-catch_beat*.21
			part.rotation.y+=.36*stone_wind-.43*stone_release
			if not j.is_empty():
				part.rotation+=Vector3(float(j[7]),float(jump_pose.twist),float(jump_pose.tilt))*jump_arms
				part.position.y+=float(jump_pose.stretch)
			part.rotation.x+=float(weight.chest_pitch)*(1.0-attack_mix*.75)
			part.rotation.z+=float(weight.chest_roll)*(1.0-attack_mix*.75)
			part.position.x+=float(weight.chest_shift)
			part.position.y+=float(weight.chest_y)+breath*.016
			part.position.z+=float(weight.chest_reach)
			part.position.x+=.057*idle+.071*glance-.07*grip
			part.rotation.z+=-.058*idle-.056*glance
			part.rotation.y+=.10*idle+.15*glance-.23*grip
		else:
			if not j.is_empty():
				part.rotation+=Vector3(float(j[14]),-float(jump_pose.twist)*.8,-float(jump_pose.tilt)*.7)*jump_arms
			if not stone: part.rotation.y+=hero_motion.turn_look*(1.0-attack_mix)
			part.rotation.x+=float(weight.head_pitch)+breath*.032+.33*grip-.13*absf(glance)
			part.rotation.z-=float(weight.chest_roll)*.76+.08*glance-.034*idle
			part.rotation.y+=.35*glance-.31*grip-.10*idle-.81*float(weight.chest_yaw)*(1.0-attack_mix*.9)
		if active: hero_action.strike_joint(key,part,action,hero_motion.heavy)

		if not hurt.is_empty():
			var axis:Vector2=hurt.axis
			var recoil:=float(hurt.recoil)
			var sink:=float(hurt.compress)
			var guard:=float(hurt.guard)
			var snap:=float(hurt.snap)
			var ward:=float(hurt.ward)
			var brush:=float(hurt.brush)
			var chin:=float(hurt.chin)
			var reset:=float(hurt.reset)
			var stance:float=(1.0-smoothstep(.22,2.35,stride_speed)) if not in_flight and bool(hurt.planted) else .0
			var knee:=float(hurt.knee)*stance
			var push_up:=float(hurt.push_up)*stance
			var strength:=1.0-attack_mix*.53
			if key=="HandR" or key=="HandL":
				var armed:bool=key=="HandR"
				var side:= -1.0 if armed else 1.0
				var close_side:=.5-.50*axis.x*side
				# The close hand instinctively shields the face; the far
				# hand counterbalances. The axe stays in its own grip.
				var brace_lift:=lerpf(.20,.41,close_side)*guard*(.70 if armed else 1.0)
				var reach:float=-axis.y*guard*lerpf(.14,.32,close_side)+axis.y*snap*.15
				part.position+=Vector3((axis.x*recoil*.18+side*snap*.16),brace_lift+snap*.10,reach)*strength
				part.rotation.x+=(-guard*(.48 if armed else .78)+recoil*.21)*strength
				part.rotation.y+=axis.x*(guard*.30+snap*.13)*strength
				part.rotation.z+=(-side*guard*.37+side*snap*.32)*strength
				# Forearm wards, then sweeps away; on an uppercut it lifts
				# to the chin; on an overhead the spare palm braces the leg.
				var screen_side:float=lerpf(.32,1.0,close_side)
				part.position+=Vector3(-side*.215, .255,.153)*ward*screen_side*strength
				part.rotation+=Vector3(-.69,.06*side,-.51*side)*ward*screen_side*strength
				if not armed:
					part.position+=Vector3(.228,.16,.265)*brush*strength
					part.rotation+=Vector3(.24,-.26,.70)*brush*strength
				else:
					part.position+=Vector3(-.077,.025,-.111)*brush*strength
				part.position+=Vector3(side*.096,.235 if not armed else .166,-.072)*chin*strength
				part.rotation.x-=chin*(.46 if armed else .62)*strength
				part.position.y-=reset*.093*strength
				part.position.y-=knee*(.334 if not armed else .100)*strength
				part.position.z+=knee*(.323 if not armed else .106)*strength
				part.rotation.x+=(knee*(.51 if not armed else -.09)-push_up*.21)*strength
			elif key=="BodyPivot":
				part.position+=Vector3(axis.x*(recoil*.275+guard*.054),-sink*.175,axis.y*(recoil*.24+guard*.047))
				part.rotation.x+=axis.y*(recoil*.46+guard*.12)+sink*.10
				part.rotation.y+=axis.x*(snap*.39+guard*.14)
				part.rotation.z-=axis.x*(recoil*.52+guard*.12)
				part.position.y+=chin*.152-reset*.083-knee*.235+push_up*.082
				part.position.x+=axis.x*knee*.113
				part.position.z+=axis.y*knee*.068
				part.rotation.x+=-chin*.190+reset*.143+knee*.195-push_up*.106
				part.rotation.y+=brush*(.174 if axis.x>=0 else -.174)
			else:
				part.rotation.x+=axis.y*snap*.20-sink*.068
				part.rotation.y+=-axis.x*(snap*.25+guard*.13)
				part.rotation.z+=axis.x*snap*.26
				part.rotation.x+=-chin*.455+reset*.302+knee*.195-push_up*.176
				part.rotation.y+=brush*(.267 if axis.x>=0 else -.267)
				part.rotation.z+=brush*(.115 if axis.x>=0 else -.115)
				part.position.y+=chin*.087-knee*.060
				part.position.z+=chin*.037

	hero_action.layer(self,dt,action,not stone and not rune_hammer.equipped,in_flight,not hurt.is_empty())
	hero_motion.blend_launch(motion_keys,now,active or stone or not hurt.is_empty())
	hero_expression.pose(now,dt,hero_motion,weight,attack_mix,hurt,hp>0,jump_pose)
	woodland_walk.apply(self,position_xz,dt,now,hp>0 and not in_flight and floor_id=="" and
		not active and not stone and (not is_instance_valid(watchtower) or watchtower.climb.is_empty()) and stone_release<.015 and release<.015 and catch_beat<.015 and hurt.is_empty() and fallback<.01)

func _melee_recovery_fx() -> void:
	if last_enemy_contact.is_empty() or now-float(last_enemy_contact.timestamp)>.78: return
	if not "recovery_stamps" in hero_motion: return
	var stamps: Array=hero_motion.recovery_stamps
	if stamps.is_empty(): return
	# A render may be snapped twice in a frame; consume actual pose stamps
	# exactly once. An air/deck brace is animated but doesn't kick up soil.
	if hp>0 and not last_enemy_contact.fatal and floor_id=="" and air<.04 and absf(lift_velocity)<.10:
		var away: Vector2=last_enemy_contact.away
		for stamp in stamps:
			var at: Vector3=stamp.at
			var foot_at:=Vector2(at.x,at.z)
			if not at.is_finite() or foot_at.distance_squared_to(position_xz)>2.25: continue
			if _surface(foot_at,data.wet)>.28 or absf(at.y-ground(foot_at))>.13: continue
			melee_fx.recovery_contact(at,away,stamp.style,stamp.phase,float(stamp.strength),now)
	stamps.clear()

func _update_view(dt: float,snap := false) -> void:
	actor.position = Vector3(position_xz.x,ground(position_xz)+air,position_xz.y)
	_pose(dt)
	if is_instance_valid(watchtower): watchtower.decorate_climb()
	if is_instance_valid(mantle):
		mantle.follow(dt)
		footing.follow(self,motion_keys,air,floor_id=="" and watchtower.climb.is_empty())
	rune_hammer.pose()
	field_stones.pose()
	hero_gear.follow(self)
	if is_instance_valid(melee_fx):
		_melee_recovery_fx()
		melee_fx.draw_tick(now,actor.position,hero_motion,cam,siege.elapsed)
	_update_camera(dt,snap)
	arcade_horde.lighting.sample(self)
	if is_instance_valid(damage_type): damage_type.draw_at(now,cam)

func _nearby_threat_zoom() -> float:
	# Distant spawns should not pull the camera back for an entire wave.
	# Weight the edge of the encounter so circling a pack has no hard cutoff.
	var pressure := 0.0
	for foe: Dictionary in siege.enemies:
		if foe.hp<=0: continue
		var gap := position_xz.distance_squared_to(foe.at)
		if gap<14.0*14.0:
			pressure += 1.0-smoothstep(7.0*7.0,14.0*14.0,gap)
			if pressure>=6.0: break
	var crowd := .22*smoothstep(0.0,6.0,pressure)
	var boss: Dictionary = arcade_horde.warlord.boss
	if boss.is_empty() or boss.hp<=0: return crowd
	return maxf(crowd,.30*(1.0-smoothstep(10.0,18.0,position_xz.distance_to(boss.at))))

func _overhead_height(dt: float) -> float:
	# Zoom around the existing aim ray. Hold the adaptive part still while
	# placing a piece. Manual wheel zoom and the second player remain independent.
	if build.selected=="":
		_threat_timer-=dt
		if _threat_timer<=0.0:
			_threat_timer=.125
			_threat_zoom=maxf(_nearby_threat_zoom(),_tower_framing.sample(self))
		# Measure actual travel, not the run key (also used for wheel zoom).
		var travel := .22*smoothstep(1.0,HERO_RUN_SPEED*arcade_horde.SPEED,stride_speed)
		var wanted := maxf(travel,_threat_zoom)
		# Open quickly for a charge, ease back slowly between small steps.
		var rate := 4.0 if wanted>_auto_zoom else 2.1
		_auto_zoom=lerpf(_auto_zoom,wanted,1.0-exp(-rate*dt))
	# Preserve the old close-up at the near wheel stop. Zooming in also
	# lets the player opt out of automatic framing for precision work.
	var manual := distance/DEFAULT_DISTANCE
	var adapt := clampf(inverse_lerp(4.5,DEFAULT_DISTANCE,distance),0.0,1.0)
	if distance<DEFAULT_DISTANCE: manual=lerpf(6.37/OVERHEAD_HEIGHT,1.0,adapt)
	return OVERHEAD_HEIGHT*(manual+adapt*_auto_zoom)+local_zoom

# On a river bank the terrain at the lower corners of the view may be
# several metres higher than the target. Move back along the orthographic
# viewing axis. The framing, placement ray and zoom stay unchanged.
func _clear_near_plane() -> void:
	var frame:=cam.get_viewport().get_visible_rect().size
	var across:=cam.global_basis.x*cam.size*.5*(frame.x/maxf(1.,frame.y))
	var back:=cam.global_basis.z
	var lower:=cam.global_position-cam.global_basis.y*cam.size*.5-back*cam.near
	var steps:=clampi(ceili(across.length()),6,20)
	for pass_index in 3:
		if lower.y>10.: return
		var climb:=0.
		for i in steps+1:
			var sample:=lower+across*(2.*i/steps-1.)
			climb=maxf(climb,ground(Vector2(sample.x,sample.z))+.57-sample.y)
		if climb<=.001: return
		var retreat:=back*(climb/maxf(.16,back.y))
		cam.global_position+=retreat
		lower+=retreat

func _update_camera(dt: float,snap: bool) -> void:
	var spread: Vector2=crew.at-position_xz if crew.local_player else Vector2.ZERO
	var smoothing:=1.0 if snap else 1.0-exp(-6.0*dt)
	# Keep the build ghost steady while the partner is active. When they
	# leave, recenter on the hero as the extra zoom wears off.
	if build.selected=="" or not crew.local_player:
		local_framing=local_framing.lerp((spread*.48).limit_length(5.2),smoothing)
	local_zoom=lerpf(local_zoom,clampf((spread.length()-2.5)*.51,0.0,5.3),smoothing)
	# Both views aim through the same point above the helmet. Changing the
	# orthographic scale must not shift the build ghost under the reticle.
	var target := Vector3(position_xz.x+local_framing.x,ground(position_xz)+2.35,position_xz.y+local_framing.y)
	hero_camera.sample(self,dt,snap)
	target+=hero_camera.shift
	var shot_pitch:=pitch+hero_camera.pitch_lift
	var axis := Basis(Vector3.UP,yaw)*Vector3(0,sin(shot_pitch),cos(shot_pitch))
	# Track a climb or a raised deck fully, but only a fraction of a jump
	# above the takeoff surface. Keep tracking it while in the other view.
	_camera_floor=air if floor_id!="" or not watchtower.climb.is_empty() else minf(_camera_floor,air)
	if overhead:
		target.y+=lerpf(_camera_floor,air,.12)
		var height := _overhead_height(dt)
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_steady_height = height if snap else lerpf(_steady_height,height,1.0-exp(-14.0*dt))
		cam.size = _steady_height
		# Retreat along the projection axis on shallow inclines. Otherwise
		# the lower edge of the near plane can slice through the terrain.
		var depth := maxf(9.0,cam.size*.5/tan(pitch))
		cam.position = target+axis*depth
		cam.look_at(target,Vector3.UP)
		cam.size*=1.+hero_camera.zoom
		cam.rotate_object_local(Vector3.BACK,hero_camera.roll)
		_clear_near_plane()
		return
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	target.y-=hero_camera.close_frame(self)
	target.y+=air*(1.0 if floor_id!="" or air>1.92 else .32)
	var boom := axis*(distance+local_zoom)*(1.+hero_camera.zoom)
	var wanted := target+boom
	for i in range(1,15):
		var t := float(i)/14.0
		var pt := target.lerp(wanted,t)
		var xz := Vector2(pt.x,pt.z)
		var height:=pt.y-ground(xz)
		if height<.28 or _blocked(xz,xz,height,.14,"",false,true):
			wanted = target.lerp(wanted,maxf(.19,t-.10))
			break
	cam.position = wanted if snap else cam.position.lerp(wanted,1-exp(-16.0*dt))
	cam.look_at(target,Vector3.UP)
	cam.rotate_object_local(Vector3.BACK,hero_camera.roll)

func _toggle_camera() -> void:
	overhead = not overhead
	var previous := pitch
	pitch = _other_pitch
	_other_pitch = previous
	_update_camera(0.0,true)
	build.preview()
	_update_hud()

func aim_pixel() -> Vector2:
	return get_viewport().get_visible_rect().get_center()

func pick() -> String:
	var pointer := cam.project_ray_origin(aim_pixel())
	var ray := cam.project_ray_normal(aim_pixel())
	var best := INF
	var id := ""
	for row in resources.values():
		if row.hp<=0: continue
		var xz := Vector2(row.x,row.z)
		if xz.distance_to(position_xz)>3.25: continue
		var center := Vector3(row.x,ground(xz)+(1.10 if row.type=="tree" else .45),row.z)
		var to: Vector3 = center-pointer
		var along := to.dot(ray)
		if along<=0: continue
		var gap := (to-ray*along).length()
		var forward := Vector2(0,-1).rotated(-yaw).dot((xz-position_xz).normalized())
		var score := gap if gap<.78 else 2.0+1.3*(1.0-forward)+xz.distance_to(position_xz)*.12 if forward>.58 else INF
		if score<best and _line_clear(xz,row.id):
			best=score
			id=row.id
	return id

func cancel_melee_input() -> void:
	melee_held=false
	melee_queued=false
	hero_kit.discard_dash()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.pressed:
		match event.physical_keycode:
			KEY_Q: build.cancel_dismantle()
			KEY_E: build.cancel_repair()
			KEY_SLASH: build.crew_repair.stop(self)
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		melee_held=false
		if is_instance_valid(build): build.cancel_wall()

func _try_melee() -> void:
	if now<attack_at or now<hero_motion.strike_end or contact_at>=0: return
	if attack(""): melee_queued=false

func attack(_id: String) -> bool:
	if is_instance_valid(watchtower) and not watchtower.climb.is_empty(): return false
	if hp<=0: return false
	if hero_kit.dashing() or now<attack_at or not rune_hammer.flight.is_empty() or not field_stones.windup.is_empty(): return false
	build.cancel_repair()
	target_id = ""
	last_attack=now
	var animation_end: float
	if rune_hammer.equipped:
		contact_at=now+float(rune_hammer.cfg.melee.windup)/hero_motion.MELEE_RATE
		animation_end=now+float(rune_hammer.cfg.melee.finish)/hero_motion.MELEE_RATE
		attack_at=animation_end if melee_held or melee_queued else now+float(rune_hammer.cfg.melee.period)/hero_motion.MELEE_RATE
	else:
		var timing:=hero_kit.begin()
		contact_at=now+float(timing.x)
		attack_at=now+float(timing.y)
		animation_end=attack_at
	var heading:=yaw if rune_hammer.equipped else hero_kit.thrust_heading(yaw)
	hero_motion.swing(heading,now,contact_at,animation_end,rune_hammer.equipped)
	siege_audio.actor_cue("attack",position_xz,"hero",rune_hammer.equipped or hero_motion.strike_style==&"overhead")
	return true

func _impact() -> void:
	if rune_hammer.equipped:
		if rune_hammer.melee(hero_motion.strike_yaw)<=0: scenery.swing(hero_motion.strike_yaw)
		elif lens: lens.impact()
		return
	if siege.axe(hero_motion.strike_yaw,&"",hero_kit.move)<=0:
		scenery.swing(hero_motion.strike_yaw)
		return
	for strike:Dictionary in siege.last_axe_impacts:
		if strike.actual_damage<=0: continue
		hero_motion.contact_hold=[.032,.021,.027,.059][hero_kit.weapon]
		if is_instance_valid(melee_fx): melee_fx.technique.hit(self,strike)
		hero_kit.contact()
		hero_camera.impact(self)
		if lens: lens.impact()
		break
	if not is_instance_valid(melee_fx): return
	var style:=StringName(hero_motion.get("strike_style"))
	for i in range(siege.last_axe_impacts.size()):
		var contact: Dictionary=siege.last_axe_impacts[i]
		var at_hit: Vector2=contact.at
		var floor_y:=ground(at_hit)
		melee_fx.contact(Vector3(at_hit.x,floor_y+float(contact.height),at_hit.y),
			position_xz.direction_to(at_hit),style,now,floor_y,i==0)

func deposit() -> bool:
	var chest: Dictionary = data.meta.chest
	if position_xz.distance_to(Vector2(chest.x,chest.z))>4.5: return false
	if int(bag.wood)+int(bag.stone)+int(bag.shard)==0: return false
	for key in ["wood","stone","shard"]:
		stock[key]+=bag[key]
		bag[key]=0
	_say(LANG.t("Ресурсы в общем сундуке"))
	return true

func _shake(id: String) -> void:
	if not meshes.has(id) or DisplayServer.get_name()=="headless": return
	var node: Node3D = meshes[id]
	var base := node.rotation.z
	var tween := create_tween()
	tween.tween_property(node,"rotation:z",base+.075,.065)
	tween.tween_property(node,"rotation:z",base,.21).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _fell(row: Dictionary, animate := true) -> void:
	scenery.refresh_navigation(row)
	var id := str(row.id)
	if animate and row.type=="tree" and is_instance_valid(raid_forest): raid_forest.fell_tree(id)
	if meshes.has(id):
		var model: Node3D = meshes[id]
		if animate and row.type=="tree" and DisplayServer.get_name()!="headless":
			var tween := create_tween()
			model.set_meta("fall_tween",tween)
			if not model.has_meta("unfallen"): model.set_meta("unfallen",model.rotation)
			tween.tween_property(model,"rotation:z",model.rotation.z+1.43,.42).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tween.tween_callback(model.hide)
		else: model.hide()
	var slot: Dictionary = data.slots.get(id,{})
	for part in slot.get("parts",[]):
		var batch: MultiMeshInstance3D = batches.get(part[0])
		if batch: batch.multimesh.set_instance_transform(part[1],Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
	var stump: Variant = slot.get("stump")
	if stump!=null and animate:
		var batch: MultiMeshInstance3D = batches.get(stump[0])
		if batch: batch.multimesh.set_instance_transform(stump[1],_matrix(stump[2],0))

func _restore_resource(id: String) -> void:
	scenery.refresh_navigation(resources[id])
	var model: Node3D=meshes.get(id)
	if is_instance_valid(model):
		if model.has_meta("fall_tween"):
			var tween: Tween=model.get_meta("fall_tween")
			if tween and tween.is_valid(): tween.kill()
			model.remove_meta("fall_tween")
		if model.has_meta("unfallen"): model.rotation=model.get_meta("unfallen")
		model.show()
	var slot: Dictionary=data.slots.get(id,{})
	for part in slot.get("parts",[]):
		var batch: MultiMeshInstance3D=batches.get(part[0])
		if batch: batch.multimesh.set_instance_transform(part[1],_matrix(batch_matrices[part[0]],int(part[1])*16))
	var stump: Variant=slot.get("stump")
	if stump!=null:
		var batch: MultiMeshInstance3D=batches.get(stump[0])
		if batch: batch.multimesh.set_instance_transform(stump[1],Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))

func _chips(at: Vector2,material: String) -> void:
	if DisplayServer.get_name()=="headless": return
	if not is_instance_valid(debris):
		debris=preload("res://scenes/debris_chips.gd").new()
		add_child(debris)
	debris.burst(at,position_xz,ground(at),material,random)

func _update_effects(dt: float) -> void:
	if is_instance_valid(debris): debris.advance(dt)

func clear_effects() -> void:
	hit_flash.advance(INF)
	if is_instance_valid(damage_type): damage_type.clear()
	if is_instance_valid(debris): debris.clear()

func _say(what: String, seconds := 2.4) -> void:
	message=what
	message_until=now+seconds

func _update_hud() -> void:
	preview.visible=shortcuts_open
	if is_instance_valid(hero_hud): hero_hud.refresh()
	if is_instance_valid(crosshair):
		var before: String = build.focused_id
		build.update_focus()
		if before != build.focused_id: field_hud.refresh()
	arcade_horde.hud()
	prompt.visible = not prompt.text.is_empty()

func _unhandled_input(event: InputEvent) -> void:
	if not updating or not play_focused or get_tree().paused: return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_BACKSPACE: restart_fort.emit(false)
			KEY_ESCAPE: pause_menu.open_menu()
			KEY_F1:
				shortcuts_open=not shortcuts_open
				_update_hud()
			KEY_F2:
				crew.set_local(not crew.local_player)
				_say(LANG.t("Игрок 2 · стрелки и точка или стик и A · помощь / или X") if crew.local_player else LANG.t("Второй игрок отключён"))
			KEY_F5: siege_audio.toggle()
			KEY_V: _toggle_camera()
			KEY_PERIOD: crew.local_key(true)
			KEY_SLASH: crew.local_key(false)
			_:
				if hp<=0 or siege.phase=="lose": return
				match event.physical_keycode:
					KEY_ENTER, KEY_KP_ENTER: arcade_horde.start_early()
					KEY_2: select_build_slot(0)
					KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0:
						battle_forge.use_slot(battle_forge.HOTKEYS.find(event.physical_keycode))
					KEY_R: build.rotate_piece()
					KEY_SPACE: jump()
					KEY_G: hearth_call.cast(event.shift_pressed)
					KEY_F: hero_kit.next_weapon()
					KEY_H: armory.open()
					KEY_E: build.repair_action()
					KEY_Q: build.begin_dismantle()
					KEY_Z: arcade_horde.upgrade("power")
					KEY_X: arcade_horde.upgrade("control")
	if event is InputEventMouseButton and event.pressed:
		if hp<=0 or siege.phase=="lose": return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if confirm_build_selection(): return
				melee_held=true
				if now<hero_motion.strike_end or now<attack_at or hero_kit.dashing(): melee_queued=true
				else: _try_melee()
			MOUSE_BUTTON_RIGHT:
				if build.selected!="" or not battle_forge.armed.is_empty():
					build.hide_selection()
					arcade_horde.updated = -10.0
					_update_hud()
				else:
					var direction:=Vector2(
						float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
						float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
					hero_kit.dash(direction.rotated(-yaw),true)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var step := 1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
				if build.selected in BUILD_SLOTS:
					build.rotate_wheel(step,event.shift_pressed)
				elif event.shift_pressed:
					if battle_forge.page_count()>1: battle_forge.turn_page(step)
				else:
					distance=clampf(distance+step*.65,4.5,MAX_DISTANCE)
	if event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		var sensitivity := VIDEO.sensitivity*.01
		yaw-=event.relative.x*.003*sensitivity
		pitch=clampf(pitch+event.relative.y*.0028*sensitivity*(-1.0 if VIDEO.invert_y else 1.0),.18 if overhead else .12,1.15)

func confirm_build_selection() -> bool:
	if battle_forge and battle_forge.commit_armed(): return true
	if battle_forge and not battle_forge.pending.is_empty():
		var consumed: bool = battle_forge.place(build.aim_point(), build.rotation_index)
		if field_hud: field_hud.refresh()
		return consumed
	if build.selected=="": return false
	return build.confirm()
