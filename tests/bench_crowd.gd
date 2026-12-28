extends SceneTree
## Drawn, repeatable stress fixture (no production cap or settings are changed).
## godot --path . --disable-vsync --script res://tests/bench_crowd.gd -- --samples=120
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
var samples:=120
var warm:=24
var snapshot:=""
var extra_fx:=false
var populations:Array=[0,40,100,150,PRESSURE.MAX_ENEMIES]

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--samples="): samples=clampi(int(arg.get_slice("=",1)),8,900)
		if arg.begins_with("--warmup="): warm=clampi(int(arg.get_slice("=",1)),3,240)
		if arg.begins_with("--capture-dir="): snapshot=arg.trim_prefix("--capture-dir=")
		if arg=="--impact-fx": extra_fx=true
		if arg.begins_with("--population="): populations=[clampi(int(arg.get_slice("=",1)),0,PRESSURE.MAX_ENEMIES)]
	if DisplayServer.get_name()=="headless":
		printerr("This benchmark requires a rendered game window; headless FPS is not a GPU test.")
		quit(2)
		return
	run.call_deferred()

func quantile(values:Array,p:float)->float:
	var sorted:=values.duplicate()
	sorted.sort()
	return float(sorted[clampi(ceili(p*sorted.size())-1,0,sorted.size()-1)])

func run()->void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	print("CROWD_ENV ",JSON.stringify({"gpu":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"resolution":str(root.size),"samples":samples,"warmup":warm,"impact_fx":extra_fx}))
	for population in populations:
		var status:=await stage(population)
		if status!=0:
			quit(status)
			return
	quit(0)

func stage(count:int)->int:
	seed(481502)
	var menu: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu._open_live()
	var g:Node3D=menu.session
	g.updating=false
	var s:Node3D=g.siege
	s.begin()
	# Only the fixture suppresses new campaign spawns and gives actors high HP.
	s.fire=100000000 # keep the siege active even for a long measurement
	s.opening=s.opening.duplicate(true)
	s.opening.queue=[{"startAt":1.0e8,"portal":0,"type":"runner"}]
	s.opening.cap=maxi(1,count)
	for i in count:
		var angle:=TAU*float(i%32)/32.0+float(i/32)*.18
		var point:=Vector2(cos(angle),sin(angle))*(9.0+1.50*float(i/32))
		s.spawn_index=i
		s._spawn({"portal":i%4,"rank":i,"type":"runner","x":point.x,"z":point.y,"hp":1000000})
	s.spawn_index=0
	var cam:Camera3D=g.cam
	cam.make_current()
	# Frame the outer ring (radius 18 m) with the normal overhead projection.
	# Refresh the light rig too, or the old near-view clip plane cuts off a rank.
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=40.0
	cam.position=Vector3(0,24,16)
	cam.look_at(Vector3.ZERO)
	g.arcade_horde.lighting.sample(g)
	var ticks:Array=[]
	var frames:Array=[]
	var draws:Array=[]
	var primitives:Array=[]
	var objects:Array=[]
	var front:int=0
	var last:=Time.get_ticks_usec()
	for i in range(warm+samples):
		var start:=Time.get_ticks_usec()
		g.tick(1.0/60,Vector2.ZERO)
		# Optional reproducible burst of the production chips effect.
		if extra_fx and count>0 and i%3==0:
			for k in 3:
				g._chips(s.enemies[(i*7+k*17)%count].at,"stone" if k%2==0 else "wood")
		var tick_ms:=float(Time.get_ticks_usec()-start)*.001
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if i>=warm:
			ticks.append(tick_ms)
			frames.append(float(now-last)*.001)
			draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			objects.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
			primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		last=now
	if s.enemies.size()!=count or s.phase!="wave":
		printerr("CROWD_INVALID: alive %d instead of %d, phase %s"%[s.enemies.size(),count,s.phase])
		return 3
	for foe in s.enemies:
		if cam.is_position_in_frustum(foe.node.global_position): front+=1
	if front!=count:
		printerr("CROWD_INVALID: only %d of %d actors in the camera frustum"%[front,count])
		return 4
	print("CROWD_RESULT ",JSON.stringify({"alive":count,"in_frustum":front,"tick_median_ms":snappedf(quantile(ticks,.5),.01),"tick_p95_ms":snappedf(quantile(ticks,.95),.01),"frame_median_ms":snappedf(quantile(frames,.5),.01),"frame_p95_ms":snappedf(quantile(frames,.95),.01),"draws_median":quantile(draws,.5),"objects_median":quantile(objects,.5),"primitives_median":quantile(primitives,.5)}))
	if not snapshot.is_empty():
		# The fixture's inflated camp HP is a guard for long samples. Only
		# hide the HUD in the reference image, after all timings are collected.
		g.canvas.hide()
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		if image.save_png(snapshot.path_join("crowd-%d.png"%count))!=OK:
			printerr("CROWD_INVALID: could not save reference image")
			return 5
	menu._leave_live()
	menu.queue_free()
	await process_frame
	await process_frame
	return 0
