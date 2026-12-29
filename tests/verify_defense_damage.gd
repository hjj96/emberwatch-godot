extends SceneTree
## Actual structures on Frontier, real hits, repair, replacement and teardown.
const AT := Vector2(6,4)
var errors := 0
var fort: Node3D
var g: Node3D
var radar: Control
var defense: Node3D

func _initialize() -> void: run.call_deferred()

func check(ok: bool, detail: String) -> bool:
	if not ok:
		errors+=1
		push_error("Defence / "+detail)
	return ok

func sample() -> void:
	g.now+=.1
	radar.sample([])
	if defense.is_processing(): defense._process(.1)

func capture(tag: String) -> void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	g.cam.projection=Camera3D.PROJECTION_PERSPECTIVE
	g.cam.global_position=Vector3(7.5,3.8,10)
	g.cam.look_at(Vector3(6,1.26,4))
	await create_timer(.48).timeout
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join("defense-"+tag+".png"))==OK,tag)

func paint(row: Dictionary) -> Material:
	for piece: MeshInstance3D in row.node.find_children("*","MeshInstance3D",true,false):
		if piece.material_overlay: return piece.material_overlay
	return null

func exercise() -> void:
	g.position_xz=Vector2(4,2)
	g.arcade_horde.sections=250
	var forge: Node=g.battle_forge
	var b: Node=g.build
	var h: Node=g.arcade_horde
	forge.grant_card(1,2)
	var id: String=forge.place_card(1,AT)
	var west: String=h.place("wall",AT+Vector2.LEFT*2,0)
	var east: String=h.place("wall",AT+Vector2.RIGHT*2,0)
	if not check(id!="" and west!="" and east!="","initial construction"): return
	var gun: Dictionary=b.records[id]
	var wall: Dictionary=b.records[west]
	var neighbor: Dictionary=b.records[east]
	sample()
	check(not defense.smoke and not defense.rubble and defense.critical.is_empty(),"idle particle batch allocated")
	# Lock-on alone is not a strike. A cancelled wind-up clears in both
	# views. A real hit must persist even after its shooter is gone.
	var attacker: Dictionary=fort._rune_fixture(g,AT+Vector2.RIGHT)
	attacker.siege_target=id
	h.signals.sample(g)
	sample()
	check(defense.attacked.is_empty(),"route mistaken for a strike")
	attacker.wall_order={"target":id}
	h.signals.sample(g)
	sample()
	check(defense.attacked.has(AT) and paint(gun)!=null and paint(gun).get_shader_parameter("alarm")>=0.,"missing wind-up alarm")
	attacker.erase("wall_order")
	attacker.erase("siege_target")
	attacker.hp=0
	h.signals.sample(g)
	sample()
	check(defense.attacked.is_empty() and not paint(gun),"cancelled attack kept alarm")
	for row: Dictionary in [gun,wall,neighbor]:
		check(not paint(row),"wear on new "+row.type)
		g.siege._structure_hit(row,{"id":"test"},9)
	sample()
	for row: Dictionary in [gun,wall,neighbor]:
		check(paint(row)!=null and paint(row).get_shader_parameter("severity")==1,"initial mark "+row.type)
		row.hp=floori(row.max_hp*.6)
	check(defense.attacked.size()==1 and defense.attacked.has(AT),"hit lights only the tower")
	var mat: ShaderMaterial=paint(gun)
	check(is_equal_approx(mat.get_shader_parameter("alarm"),.5+.5*sin(g.now*6.0)),"out of phase with dial")
	g.now+=defense.ALERT_TIME
	sample()
	for row: Dictionary in [gun,wall,neighbor]:
		check(paint(row)!=null and paint(row).get_shader_parameter("severity")==2,"medium wear "+row.type)
		row.hp=floori(row.max_hp*.3)
	check(defense.attacked.is_empty() and paint(gun)!=mat,"attack signal did not expire")
	check(defense.critical.is_empty() and not defense.smoke,"premature warning")
	sample()
	check(defense.critical.size()==3 and defense.outlets.size()==1,"missing warnings")
	check(defense.smoke and defense.smoke.visible_instance_count==defense.PUFFS,"one plume")
	# The dummy rendering server does not retain per-instance transforms.
	if defense.smoke and DisplayServer.get_name()!="headless":
		var old: Transform3D=defense.smoke.get_instance_transform(0)
		defense._process(.1)
		check(old==defense.smoke.get_instance_transform(0),"animation ignored paused clock")
		sample()
		check(old!=defense.smoke.get_instance_transform(0),"stationary smoke")
	for row: Dictionary in [gun,wall,neighbor]:
		check(paint(row)!=null and paint(row).get_shader_parameter("severity")==3,"critical wear "+row.type)
	for row: Dictionary in [gun,wall,neighbor]: row.hp=floori(row.max_hp*.25)
	g.now+=fposmod(.5-g.now-AT.x*.71-AT.y*.31,2.25)
	sample()
	check(defense.rubble!=null and defense.rubble.visible_instance_count>0,"no falling stones below 30 percent")
	check(is_equal_approx(paint(gun).get_shader_parameter("height"),b.PLATFORM.STONE_HEIGHT),"cracks do not reach plinth crown")
	await capture("critical")
	var original: Node3D=gun.node
	check(forge.fuse(id,1) and gun.node!=original,"fusion")
	sample()
	check(paint(gun)!=null and defense.outlets.size()==1,"lost or doubled effects on fusion")
	check(g.siege.dismantle(neighbor),"dismantle")
	sample()
	check(defense.breaches.is_empty() and defense.critical.size()==2,"dismantle flagged as breach")
	g.siege._structure_hit(wall,{"id":"orc"},10000)
	sample()
	check(defense.breaches.has(Vector2(wall.x,wall.z)) and defense.critical.size()==1,"destruction not flagged")
	g.now+=1.0
	h.tick(.025)
	sample()
	check(defense.breaches.size()==1,"lost breach with rubble")
	await capture("breach")
	g.position_xz=AT+Vector2.DOWN*1.7
	g.yaw=0.0
	g.pitch=.68
	g._set_play_focus(true)
	g._update_view(.025,true)
	g._update_hud()
	check(b.repair_action() and b.repair_id==gun.id,"start repair")
	b.tick_repair(5.0)
	check(gun.hp==gun.max_hp and b.repair_id=="","complete repair")
	sample()
	check(paint(gun)==null and defense.smoke.visible_instance_count==0 and defense.rubble.visible_instance_count==0 and defense.critical.is_empty(),"repair left effects")
	var fresh: String=h.place("wall",Vector2(wall.x,wall.z),0)
	sample()
	check(fresh!="" and defense.breaches.is_empty(),"rebuilt opening still marked")
	g.siege._structure_hit(gun,{"id":"orc"},10000)
	sample()
	check(defense.breaches.has(AT),"tower gap")
	g.siege.phase="lose"
	sample()
	check(defense.critical.is_empty() and defense.breaches.is_empty(),"game over")

func catalog() -> void:
	var forge: Node=g.battle_forge
	g.position_xz=Vector2(4,2)
	var count:=0
	for key in forge.combat.rules.catalog:
		var id:=preload("res://tests/fusion_fixture.gd").deploy(forge,key,AT)
		if not check(not id.is_empty(),"deploy "+str(key)): return
		var rig: Dictionary=g.build.records[id]
		var crest: MultiMeshInstance3D=rig.node.get_node_or_null("TimberPlatform/ElementCrest")
		check(crest!=null and crest.multimesh.instance_count==4,"missing elemental crest "+str(key))
		rig.hp=1
		sample()
		check(paint(rig)!=null and defense.outlets.size()==1,"missing plinth or smoke "+str(key))
		check(g.siege.dismantle(rig),"remove "+str(key))
		count+=1
		if count%10==0:
			g.now+=.7
			g.arcade_horde.tick()
			await process_frame
	sample()
	check(defense.outlets.is_empty() and defense.breaches.is_empty(),"stale catalog markers")
	print("DEFENSE DAMAGE models=",count)

func run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g=fort.session
	g.updating=false
	radar=g.arcade_horde.minimap
	defense=radar.defense
	await exercise()
	fort._open_live()
	await process_frame
	check(not is_instance_valid(defense) and not fort.session.arcade_horde.minimap.defense.smoke,"restart")
	g=fort.session
	g.updating=false
	radar=g.arcade_horde.minimap
	defense=radar.defense
	await catalog()
	fort._leave_live()
	await process_frame
	print("DEFENSE DAMAGE Frontier errors=",errors)
	quit(1 if errors else 0)
