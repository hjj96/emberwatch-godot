extends SceneTree
## Runtime size, ground contact, shot and damage anchors on Frontier.
const DAMAGE = preload("res://scenes/damage_type.gd")
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")
const FIELD_SCALE := .64
const BOSS_SCALE := .5 * FIELD_SCALE
const CENTER := Vector2(2.4,6.0)
var errors := 0
var g: Node3D
var siege: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error("Enemy size / "+message)

func capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join("sizes-"+tag+".png"))==OK,"save "+tag)

func setup(fort: Node3D, distance: float, elevation: float) -> void:
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g.enable_damage_type()
	g.position_xz = Vector2(CENTER.x,20)
	g._update_view(.016,true)
	siege = g.siege
	check(siege.begin(),"start")
	g.engineering.spawn_switch.button_pressed = false
	g.message_until = g.now
	g._update_hud()
	g.crosshair.hide()
	g.cam.global_position = Vector3(CENTER.x,elevation+2.6,CENTER.y+distance)
	g.cam.look_at(Vector3(CENTER.x,elevation,CENTER.y))

func spawn(x: float, data: Dictionary) -> Dictionary:
	siege._spawn({"portal":0,"x":CENTER.x+x,"z":CENTER.y,"type":"champion"}.merged(data,true))
	siege.spawn_index+=1
	var foe: Dictionary = siege.enemies.back()
	foe.node.rotation.y = PI
	return foe

func species(id: String, x: float, scale_by: float) -> Dictionary:
	var foe := spawn(x,{"bestiary":id,"type":ROSTER.UNITS[id].type})
	var actor: Node3D = foe.node
	var mesh: MeshInstance3D = actor.find_children("*","MeshInstance3D",true,false)[0]
	var bounds: AABB = mesh.global_transform * mesh.mesh.get_aabb()
	var floor_y: float = g.ground(foe.at)
	var height := mesh.mesh.get_aabb().size.y*scale_by
	check(is_equal_approx(bounds.size.y,height) and absf(bounds.position.y-floor_y)<.01,"grounded model "+id)
	check(is_equal_approx(DAMAGE.crown(foe),height),"number height "+id)
	check(actor.player.current_animation=="Move" and foe.body_radius>=foe.stats.radius and
		foe.body_radius<=.90 and not g._blocked(foe.at,foe.at,0.0,foe.stats.radius,"",false),"movement clearance "+id)
	print("SIZE ",id," height=",snappedf(bounds.size.y,.001)," radius=",foe.stats.radius," body=",foe.body_radius)
	return foe

func impact(foe: Dictionary) -> void:
	var ground: float = g.ground(foe.at)
	var point: Vector3 = siege.arcade_volley.aim_point(foe)
	var forged: Vector3 = g.battle_forge.combat.destination({},{"id":51,"target":foe})
	check(point.is_equal_approx(forged) and point.y>ground+DAMAGE.crown(foe)*.30 and
		point.y<ground+DAMAGE.crown(foe)*.75,"shot at body "+foe.id)
	siege._damage(foe,13,g.position_xz,false)
	var index: int = g.damage_type.by_target.get(StringName(foe.id),-1)
	check(index>=0 and is_equal_approx(g.damage_type.slugs[index].anchor.y,ground+DAMAGE.crown(foe)),"damage anchor "+foe.id)

func cast(foe: Dictionary) -> void:
	var skill: Node3D = foe.node.skill
	var tower := Node3D.new()
	root.add_child(tower)
	tower.add_to_group(&"emberwatch_towers")
	tower.position = skill.to_global(Vector3(0,0,-13.0 if skill.web else -3.39))
	var turret := MeshInstance3D.new()
	turret.mesh = BoxMesh.new()
	turret.position.y = .85
	tower.add_child(turret)
	var upgrade := Node3D.new()
	tower.add_child(upgrade)
	upgrade.hide()
	upgrade.position.y = 2.
	upgrade.add_child(turret.duplicate())
	check(skill.cast(tower.position,[tower]),"cast "+foe.bestiary)
	if skill.web:
		skill._tick(.79)
		check(not skill.orb.visible,"early web")
		skill._tick(.8)
		check(skill.orb.position.is_equal_approx(skill.FANGS*BOSS_SCALE),"web starts at scaled fangs")
		skill._tick(1.3499)
		var at: Vector3=skill.orb.global_position
		check(at.distance_to(tower.position+Vector3.UP*1.44)<.01,"web misses turret top")
		check(skill.affected.is_empty(),"early web contact")
	else:
		check(skill.center.is_equal_approx(skill.CONTACT*BOSS_SCALE),"shockwave starts at scaled hammer")
	skill._tick(1.36)
	check(not skill.orb.visible,"shot survived impact")
	check(skill.affected.has(tower) and is_equal_approx(skill.radius,3.4 if skill.web else 5.3),"skill range "+foe.bestiary)
	skill.cancel()
	tower.free()

func check_catalogue() -> void:
	var heights := {}
	for id: String in ROSTER.UNITS:
		var foe := spawn(0, {"bestiary":id})
		var actor: Node3D = foe.node
		var mesh: MeshInstance3D = actor.find_children("*","MeshInstance3D",true,false)[0]
		var bounds: AABB = mesh.global_transform * mesh.mesh.get_aabb()
		var floor_y: float = g.ground(foe.at)
		var height: float = mesh.mesh.get_aabb().size.y * ROSTER.UNITS[id].scale*FIELD_SCALE
		heights[id] = height
		check(is_equal_approx(bounds.size.y,height) and bounds.position.y >= floor_y-.01, "scale/floor " + id)
		var top:=bounds.end.y-floor_y
		if id=="B09-glacier":
			# The boots stay on the ground while Avalanche carries the
			# crystals higher. Measure the shift from the actual skin.
			var attack: Animation=actor.player.get_animation(&"Attack")
			var path:=NodePath(String(attack.track_get_path(0)).get_slice(":",0)+":Avalanche")
			var track:=attack.find_track(path,Animation.TYPE_POSITION_3D)
			var standing:=attack.position_track_interpolate(track,0.)
			for slot in mesh.skin.get_bind_count():
				if mesh.skin.get_bind_name(slot)!=&"Avalanche": continue
				top+=(standing.y+mesh.skin.get_bind_pose(slot).origin.y)*actor.body_scale
			check(top>height+.60*FIELD_SCALE,"glacier crown below crystals")
		check(is_equal_approx(top,DAMAGE.crown(foe)), "crown " + id)
		var aim: Vector3 = siege.arcade_volley.aim_point(foe)
		check(aim.y > bounds.position.y and aim.y < bounds.end.y, "aim " + id)
		check(foe.body_radius >= foe.stats.radius and foe.body_radius <= .90, "lane " + id)
		var start: Vector2 = foe.at
		foe.goal = start + Vector2.UP * 3.0
		foe.route = PackedVector2Array([foe.goal])
		for i in 12:
			siege.elapsed += .025
			siege._enemy(foe, .025)
		check(foe.at.distance_to(start) > .12, "movement " + id)
		siege.enemies.erase(foe)
		actor.free()
	check(heights["49-hydra"] > heights["01-drummer"] * 1.8, "hydra size")
	for id: String in heights:
		if id.begins_with("B"): check(heights[id] > heights["49-hydra"], "boss height " + id)
	print("CATALOGUE models=", heights.size(), " hydra=", heights["49-hydra"], " dragon=", heights["B10-dragon"])

func comparison(fort: Node3D) -> void:
	setup(fort, 13.0, 2.45)
	check_catalogue()
	for pair in [["53-imp",-6.6],["01-drummer",-4.4],["08-reaver",-1.7],["49-hydra",1.7],["B10-dragon",6.45]]:
		spawn(pair[1], {"bestiary":pair[0]})
	await capture("lineup")
	fort._leave_live()
	await process_frame

func run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	await comparison(fort)
	setup(fort,9.5,2.1)
	var gorr := species("B01-gorr",-5,BOSS_SCALE)
	var mantis := species("08-reaver",0,1.3*FIELD_SCALE)
	var mother := species("B02-matriarch",5,BOSS_SCALE)
	check(is_equal_approx(mantis.stats.radius,1.3*FIELD_SCALE*ROSTER.UNITS["08-reaver"].radius),"mantis collision")
	await capture("bestiary")
	for foe in [gorr,mantis,mother]: impact(foe)
	g.hit_flash.advance(g.now+.2)
	g.damage_type.draw_at(g.now+.2,g.cam)
	await capture("hits")
	cast(gorr)
	cast(mother)
	fort._leave_live()
	await process_frame
	setup(fort,6.6,1.45)
	var chief := spawn(-3.6,{"warlord":true})
	var boss := spawn(0,{"warlord":true,"arcade_elite":true})
	var normal := spawn(3.6,{})
	check(is_equal_approx(chief.node.scale.y,1.18*FIELD_SCALE) and is_equal_approx(normal.node.scale.y,FIELD_SCALE),"ordinary champions changed")
	check(is_equal_approx(boss.node.scale.y,1.38*BOSS_SCALE) and is_equal_approx(boss.stats.radius,normal.stats.radius*.5) and
		boss.body_radius<chief.body_radius,"Warlord model and collision")
	await capture("warlord")
	impact(boss)
	g.hit_flash.advance(g.now+.2)
	g.damage_type.draw_at(g.now+.2,g.cam)
	await capture("title")
	fort._leave_live()
	await process_frame
	print("ENEMY SIZES Frontier errors=",errors)
	quit(1 if errors else 0)
