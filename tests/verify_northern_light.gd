extends SceneTree
## --script res://tests/verify_northern_light.gd
## Run once with a real viewport for the depth, material and quality probes.
const LENS = preload("res://scenes/frontier_lens.gd")
const MARKS = preload("res://scenes/impact_marks.gd")
const FX = preload("res://scenes/forge_combat_fx.gd")
const SURFACES = preload("res://scenes/frontier_finish.gd")
var failures:=0
var graphical:=false

func _initialize() -> void:
	_run.call_deferred()

func _check(ok:bool, message:String) -> void:
	if not ok:
		push_error(message)
		failures+=1

func _history(g:Node3D) -> void:
	var siege:Node3D=g.siege
	var fx:Node3D=g.battle_forge.combat.fx
	var marks:MARKS=fx.marks
	if not graphical:
		marks=MARKS.new()
		g.add_child(marks)
		marks.setup(siege)
	_check(marks.multimesh.instance_count==MARKS.LIMIT,"impact allocation")
	var families:={}
	for id in range(1,96): families[FX.imprint(id)]=true
	_check(families.size()==MARKS.Kind.size(),"missing impact family")
	_check(FX.imprint(22)==MARKS.Kind.FIRE and FX.imprint(52)==MARKS.Kind.ICE
		and FX.imprint(19)==MARKS.Kind.LIGHTNING and FX.imprint(59)==MARKS.Kind.RIFT
		and FX.imprint(36)==MARKS.Kind.ACID and FX.imprint(63)==MARKS.Kind.RESONANCE
		and FX.imprint(2)==MARKS.Kind.STONE,"signature attacks")
	var p:=Vector3(3.,.1,1.)
	marks.deposit(p+Vector3.UP*5.,MARKS.Kind.ICE,2.,false)
	_check(marks.history.is_empty(),"mid-air damage painted the ground")
	for i in 12: marks.deposit(p,MARKS.Kind.FIRE,2.,true)
	_check(marks.history.size()==1,"double imprint on the same actor")
	var original:float=siege.elapsed
	for i in 5:
		siege.elapsed+=.1
		for j in 17:
			marks.deposit(Vector3(j-8.,.1,i*2.-4.),MARKS.Kind.LIGHTNING,.44,false)
		marks._process(0.)
		_check(marks.multimesh.visible_instance_count<=MARKS.LIMIT and marks._added<=MARKS.PER_TICK,"salvo cap")
	_check(marks.history.size()==MARKS.LIMIT,"history failed to recycle")
	var previous:=marks.history.duplicate(true)
	marks._process(10.)
	_check(marks.history==previous and marks.multimesh.visible_instance_count==MARKS.LIMIT,"paused residue drift")
	siege.elapsed+=4.
	marks._process(.01)
	_check(marks.history.is_empty() and not marks.is_processing() and marks.multimesh.visible_instance_count==0,"residue expiry")
	siege.elapsed=original
	marks.reset()
	if not graphical: marks.free()

func _bank(g:Node3D) -> void:
	g.position_xz=Vector2(35.9,66.1)
	g.pitch=deg_to_rad(29.)
	g.yaw=deg_to_rad(-20.)
	g._update_view(.016,true)
	var cam:Camera3D=g.cam
	var size:=cam.get_viewport().get_visible_rect().size
	for x in [0.,.25,.5,.75,1.]:
		var origin:=cam.project_ray_origin(Vector2(x*size.x,size.y))
		_check(origin.y>g.ground(Vector2(origin.x,origin.z)),"bank clipped by near plane")
	var focus:=Vector3(g.position_xz.x,g.ground(g.position_xz)+2.35,g.position_xz.y)
	_check(cam.unproject_position(focus).distance_to(size*.5)<.05,"camera retreat changed framing")

func _projection(g:Node3D) -> void:
	# Round trip an off-centre point on the shockwave plane through the
	# same homogeneous clip intersection used by the lens shader.
	var lens:CanvasLayer=g.lens
	var camera:Camera3D=g.cam
	g.hearth_call.age=.35
	lens._process(.016)
	var clip:Projection=lens.effect.get_shader_parameter("clip_to_world")
	var point:=Vector3(1.63,0.,.83)
	var xy:=camera.unproject_position(point)/camera.get_viewport().get_visible_rect().size
	var sample_at:=clip*Vector4(xy.x*2.-1.,1.-xy.y*2.,0.,1.)
	var ray:=clip.z
	var floor_at:=sample_at*ray.y-ray*sample_at.y
	var out:=Vector2(floor_at.x,floor_at.z)/floor_at.w
	_check(out.distance_to(Vector2(point.x,point.z))<.003,"lens pressure drift, projection "+str(camera.projection))
	g.hearth_call.age=1.1
	lens._process(.016)
	_check(is_equal_approx(lens.effect.get_shader_parameter("front"),g.hearth_call.RADIUS),"front escaped gameplay radius")
	g.hearth_call.age=-1.
	lens._process(.016)

func _render(g:Node3D) -> void:
	var light:RefCounted=g.arcade_horde.lighting
	var land:RefCounted=light.landscape
	var lens:CanvasLayer=g.lens
	_check(land.river!=null and land.tips!=null and land.flowers!=null and not land.trees.is_empty(),"landscape materials")
	var body:MeshInstance3D=g.actor.find_child("Body",true,false)
	var steel:MeshInstance3D=g.actor.find_child("HeroHelmetShell_1",true,false)
	_check(body.material_override is ShaderMaterial and body.material_override.shader==SURFACES.SHADER,"hero surface")
	_check(steel.material_override is ShaderMaterial and steel.material_override.get_shader_parameter("finish")==4,"helmet surface")
	# Walk along the creek, then leave the clock stopped through a redraw.
	g.position_xz=Vector2(35.9,66.84)
	g.now=94.
	g._update_view(.016,true)
	lens._process(.016)
	var wake:PackedVector4Array=land.river.get_shader_parameter("wake")
	_check(Vector4(35.9,66.84,94.,1.) in wake and wake.size()==land.STEPS,"missing water step")
	_check(lens._air.get_shader_parameter("focus_xz")==g.position_xz,"retreating camera moved the fog")
	g._update_view(.016,true)
	_check(wake==land.river.get_shader_parameter("wake"),"repeated ripples at rest")
	g.now=96.
	g._update_view(.016,true)
	_check(land.tips.get_shader_parameter("scene_clock")==g.now and land.river.get_shader_parameter("night")==1.,"water and wind clocks")
	await RenderingServer.frame_post_draw
	g.position_xz=Vector2(0.,5.8)
	g.pitch=deg_to_rad(32.)
	g.yaw=0.
	g._update_view(.016,true)
	_projection(g)
	g._toggle_camera()
	g._update_view(.016,true)
	_projection(g)
	g._toggle_camera()
	g._update_view(.016,true)
	_check(light.local_shadows.multimesh.visible_instance_count>=1,"missing fire shadow")
	var fx:Node3D=g.battle_forge.combat.fx
	var p:=Vector3(3.,.17,0.)
	fx.burst(Vector2(p.x,p.z),2.,Color.ORANGE,true,{"id":22})
	var marks:MARKS=fx.marks
	fx.gravity(Vector2(p.x,p.z),4.2,Color.VIOLET,{"id":59})
	g.siege.elapsed+=.22
	fx._process(.22)
	lens._process(.016)
	var lensing:Vector3=lens.effect.get_shader_parameter("gravity")
	_check(lensing.z>.01 and fx.count[FX.Shape.ACCRETION]==1,"missing gravity refraction")
	_check(lens._air.get_shader_parameter("light_count")>0,"flash missing from atmosphere")
	await process_frame
	await RenderingServer.frame_post_draw
	_check(marks.multimesh.visible_instance_count==1 and lens.atmosphere.visible,"missing world passes")
	# Resolve depth against the internal world, independently of HUD pixels.
	root.msaa_3d=Viewport.MSAA_4X
	root.scaling_3d_scale=1.25
	await process_frame
	await RenderingServer.frame_post_draw
	_check(lens.effect.get_shader_parameter("gravity")==lensing,"scaled lens drift")
	root.msaa_3d=Viewport.MSAA_2X
	root.scaling_3d_scale=1.
	paused=true
	LENS.quality=LENS.Quality.CLEAR
	await process_frame
	await process_frame
	_check(not lens.atmosphere.visible and marks.history.is_empty(),"depth passes in clear mode")
	LENS.quality=LENS.Quality.OFF
	await process_frame
	await process_frame
	_check(not lens.visible and not lens.atmosphere.visible,"disabled lens")
	paused=false
	LENS.quality=LENS.Quality.CINEMA
	fx.clear()
	lens._process(.016)
	_check(lens._air.get_shader_parameter("light_count")==0 and lens.effect.get_shader_parameter("gravity")==Vector3.ZERO,"residual flash after reset")
	await process_frame

func _eclipse(g:Node3D) -> void:
	var raid:Node3D=g.siege
	var mode:Node=g.arcade_horde
	var light:RefCounted=mode.lighting
	var omen:RefCounted=light.omen
	g.position_xz=Vector2(0.,5.8)
	g.now=96.
	g._update_view(.016,true)
	_check(omen.phase==Vector2.ZERO and not omen.sparks,"early eclipse")
	var usual:Color=light.sun.light_color
	raid.begin()
	raid.elapsed=mode.PRESSURE.BOSS_AT-.01
	g.tick(.025,Vector2.ZERO)
	var boss:Dictionary=mode.warlord.boss
	_check(not boss.is_empty(),"no Warlord at climax")
	if boss.is_empty(): return
	g.now=102.
	g._update_view(.016,true)
	_check(omen.phase==Vector2.RIGHT and light.sun.light_color!=usual,"missing eclipse")
	raid._damage(boss,mode.warlord.FURY_HEALTH,Vector2.ZERO,false)
	g.now+=.4
	g._update_view(.016,true)
	var held:Vector2=omen.phase
	g._update_view(1.,true)
	_check(held==omen.phase and held.y>0. and held.y<1.,"fury drift with stopped clock")
	g.now+=.65
	g._update_view(.016,true)
	_check(omen.phase==Vector2.ONE and light.sky.get_shader_parameter("omen")==Vector2.ONE,"no fury in sky")
	if graphical:
		_check(omen.sparks.visible and omen.sparks.global_position.is_equal_approx(boss.node.global_position),"boss embers detached")
		_check(omen.crown.visible and omen.crown.global_transform.is_equal_approx(boss.parts.HeadPivot[0].global_transform),"boss crown detached")
		await RenderingServer.frame_post_draw
	raid._damage(boss,boss.hp,Vector2.ZERO,false)
	g.now+=.1
	g._update_view(.016,true)
	_check(omen.phase.y>0. and (not graphical or not omen.sparks.visible),"defeat transition")
	g.now+=3.5
	g._update_view(.016,true)
	_check(omen.phase==Vector2.ZERO and light.sun.light_color==usual and mode.warlord.summoned and mode.warlord.boss.is_empty(),"lighting after boss")

func _run() -> void:
	graphical=DisplayServer.get_name()!="headless"
	var host: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(host)
	await process_frame
	LENS.quality=LENS.Quality.CINEMA
	host._open_live()
	var g:Node3D=host.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	_history(g)
	_bank(g)
	if graphical: await _render(g)
	await _eclipse(g)
	host._leave_live()
	await process_frame
	await host.menu.stop_music_for_exit()
	host.queue_free()
	await process_frame
	print("NORTHERN LIGHT graphical=",graphical," failures=",failures)
	quit(1 if failures>0 else 0)
