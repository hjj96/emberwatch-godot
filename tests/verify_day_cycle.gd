extends SceneTree
# Boots the real menu; Enter below goes through the player's key path, not
# Fort's compatibility simulation helper.
const ROOT=preload("res://scenes/fort.tscn")
var failed: Array[String]=[]
var out:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
var capture:=not out.is_empty() and DisplayServer.get_name()!="headless"

func _initialize()->void:
	_run.call_deferred()

func _expect(condition: bool, label: String)->void:
	if not condition: failed.append(label)

func _key(g:Node3D, code:Key)->void:
	var press:=InputEventKey.new()
	press.physical_keycode=code
	press.pressed=true
	g.updating=true
	g._unhandled_input(press)
	g.updating=false

func _steps(g:Node3D, duration:float)->void:
	var count:=maxi(1,ceili(duration/.058))
	for i in count: g.tick(duration/float(count),Vector2.ZERO)

func _events(g:Node3D, kind:String)->int:
	return g.events.filter(func(e): return e.kind==kind).size()

func _run()->void:
	var game:Node3D=ROOT.instantiate()
	root.add_child(game)
	await process_frame
	for map in ["compact","frontier"]:
		var button:Button=game.menu.find_child("normal_"+map,true,false)
		button.pressed.emit()
		var g:Node3D=game.session
		g.set_physics_process(false)
		await process_frame
		g._set_play_focus(true)
		await _normal(game,g,map)
		game._leave_live()
		_expect(is_equal_approx(game.sun.light_energy,.94) and is_equal_approx(game.viewport_lighting.environment.ambient_light_energy,.66),
			map+" shared lighting leaked into title screen")
		for mode in ["creator","fort_test","orc_tide"]:
			game._open_live(map,mode,true)
			g=game.session
			g.set_physics_process(false)
			await process_frame
			g._set_play_focus(true)
			_expect(not is_instance_valid(g.day_cycle) and g.siege.phase=="prep",map+"/"+mode+" unexpected clock or forced raid")
			_key(g,KEY_ENTER)
			_expect(g.siege.phase=="wave",map+"/"+mode+" existing immediate entry changed")
			game._leave_live()
			await process_frame
	for why in failed: push_error(why)
	quit(0 if failed.is_empty() else 1)

func _normal(game:Node3D,g:Node3D,map:String)->void:
	var d:Node=g.day_cycle
	var r:Node3D=g.siege
	_expect(is_instance_valid(d) and d.phase==&"day" and r.phase=="prep" and _events(g,"spawn")==0,map+" didn't boot in genuine day prep")
	if not is_instance_valid(d): return
	_expect(d.seconds_left()>=185.0 and is_equal_approx(d.shade,0.0),map+" too little prep or wrong starting light")
	_expect(d.dial.name=="NightWatchDial" and d.dial.mouse_filter==Control.MOUSE_FILTER_IGNORE and d.dial.note.contains("До сумерек"),
		map+" dial isn't small passive and useful")
	_layout(g,map)
	var base:=d.seconds_left() as float
	g.updating=true
	g._set_play_focus(false)
	g._physics_process(.35)
	_expect(is_equal_approx(d.seconds_left(),base) and _events(g,"spawn")==0,map+" day countdown consumed when out of focus")
	g._set_play_focus(true)
	g.updating=false
	g.position_xz=Vector2(1.6,4.82)
	await _take(g,map,"01-day")
	_key(g,KEY_ENTER)
	_expect(d.phase==&"dusk" and r.phase=="prep" and d.seconds_left()>6.8 and _events(g,"waveOpen")==0,map+" Enter skipped warning/light transition")
	_steps(g,3.55)
	_expect(r.phase=="prep" and r.enemies.is_empty() and d.shade>.1 and d.shade<.9 and _events(g,"spawn")==0,map+" enemy emerged before night or light didn't blend")
	await _take(g,map,"02-dusk")
	var warning:float=d.seconds_left()
	_key(g,KEY_ENTER)
	_expect(is_equal_approx(float(d.seconds_left()),warning),map+" repeated Enter extended dusk")
	_steps(g,warning-.04)
	_expect(_events(g,"waveOpen")==0 and r.spawn_index==0 and d.phase==&"dusk",map+" began before the last dusk beat")
	_steps(g,.07)
	_expect(d.phase==&"night" and r.phase=="wave" and is_equal_approx(d.shade,1.0) and _events(g,"waveOpen")==1,map+" nighttime didn't admit exactly one real assault")
	_expect(float(game.sun.light_energy)<.60 and game.sun.light_color.b>game.sun.light_color.r and game.sun.shadow_enabled,
		map+" fake night / cast shadow changed")
	_steps(g,2.4)
	await _take(g,map,"03-night")
	var wave_position:=0
	var first_spawn:=-1
	var night_event:=-1
	for event in g.events:
		if event.kind=="dayPhase" and event.phase==&"night" and night_event<0: night_event=wave_position
		if event.kind=="spawn" and first_spawn<0: first_spawn=wave_position
		wave_position+=1
	_expect(night_event>=0 and first_spawn>night_event,map+" first real spawn was not after night")
	for i in 675:
		g.tick(.025,Vector2.ZERO)
		if r.spawn_index>=r.opening.queue.size() or r.phase!="wave": break
	_expect(r.spawn_index==400 and r.enemies.size()==400,map+" normal first wave population altered")
	# Resolve actual wave actors through the same authoritative damage API.
	# Hold one living foe to prove the sun doesn't rise with a survivor.
	var survivors:Array=r.enemies.duplicate()
	if survivors.is_empty(): return
	for i in range(survivors.size()-1):
		var foe:Dictionary=survivors[i]
		r._damage(foe,int(foe.hp),g.position_xz,false)
	_steps(g,.30)
	_expect(r.phase=="wave" and d.phase==&"night" and r.enemies.size()==1,map+" dawn while one foe remained")
	var last:Dictionary=survivors[-1]
	r._damage(last,int(last.hp),g.position_xz,false)
	_steps(g,.09)
	_expect(r.phase=="prep" and r.wave==2 and d.phase==&"dawn" and _events(g,"waveCleared")==1,
		map+" real wave end didn't trigger dawn exactly once")
	var old_spawns:=_events(g,"spawn")
	_steps(g,4.1)
	_expect(d.shade<.85 and d.shade>.1 and _events(g,"spawn")==old_spawns,map+" dawn isn't gradual / spawns appeared")
	await _take(g,map,"04-dawn")
	if map=="compact":
		_key(g,KEY_ENTER)
		_expect(d.early_after_dawn and d.phase==&"dawn" and r.phase=="prep",map+" early Enter can't queue without skipping dawn")
		d.tick(d.seconds_left()+.02)
		_expect(d.phase==&"dusk" and d.seconds_left()>6.8 and _events(g,"waveOpen")==1,map+" queued next dusk launched too early")
	else:
		d.tick(d.seconds_left()+.02)
		_expect(d.phase==&"day" and d.seconds_left()>143.0,map+" no finite intermission after dawn")
		d.tick(d.seconds_left()-.12)
		_expect(d.phase==&"day" and _events(g,"spawn")==old_spawns,map+" natural timer admits day spawns")
		d.tick(.3)
		_expect(d.phase==&"dusk" and d.seconds_left()>14.5 and r.phase=="prep",map+" natural sunset didn't start")
		d.tick(2.2)
		var look:float=d.phase_progress
		_key(g,KEY_ENTER)
		_expect(is_equal_approx(d.phase_progress,look) and d.seconds_left()<=7.01,map+" shortening dusk jumped the light")
	d.tick(d.seconds_left()+.02)
	_expect(d.phase==&"night" and r.phase=="wave" and _events(g,"waveOpen")==2,map+" second night didn't open exactly once")
	r.fire=0
	_steps(g,.07)
	_expect(d.phase==&"defeat" and r.phase=="lose" and is_equal_approx(d.shade,1),map+" defeat reset to daylight")
	var final_spawns:=_events(g,"spawn")
	d.tick(600)
	_key(g,KEY_ENTER)
	_expect(_events(g,"spawn")==final_spawns and _events(g,"waveOpen")==2,map+" defeat allows nocturnal restart/duplicate attack")
	print("NIGHT CYCLE ",map," 400 in first assault, event order=",night_event,"/",first_spawn,
		", dawn/wave #2/terminal verified, sun-moon shader=",is_instance_valid(d.sky)," captures=",capture)

func _layout(g:Node3D,map:String)->void:
	var d:Control=g.day_cycle.dial
	var compass:Control=g.watchtower.minis
	var objective:Control=g.siege_hud
	var bounds:=root.get_visible_rect()
	var visible_rect:=d.get_global_rect()
	_expect(bounds.encloses(visible_rect),map+" clipped day dial")
	_expect(not visible_rect.intersects(compass.get_global_rect()) and not visible_rect.intersects(objective.get_global_rect()),map+" dial overlaps scout map or wave HUD")
	# Re-evaluate the exact native anchors in a narrow 800x360 layout.
	# Container theme content should still have room in its own rectangle.
	var right:=800.0
	var narrow:=Rect2(Vector2(right+d.offset_left,d.offset_top),d.size)
	var small_map:=Rect2(Vector2(right+compass.offset_left,compass.offset_top),compass.size)
	var tide:=Rect2(Vector2(right*.5+objective.offset_left,objective.offset_top),objective.size)
	_expect(Rect2(0,0,800,360).encloses(narrow) and not narrow.intersects(small_map) and not narrow.intersects(tide),
		map+" narrow viewport has conflicting dials")

func _take(g:Node3D,map:String,label:String)->void:
	if not capture: return
	g._update_view(.016,true)
	var eye:=Vector3(1.75,4.49,14.4)
	g.cam.position=eye
	g.cam.look_at(Vector3(-.2,.92,1.2),Vector3.UP)
	g._update_hud()
	for i in 3: await RenderingServer.frame_post_draw
	var filename:=out.path_join(map+"-"+label+".jpg")
	var image:=root.get_texture().get_image()
	var size:=Vector2(image.get_size())
	var luminance:=0.0
	for x in 16:
		for y in 12:
			var p:=image.get_pixelv(Vector2i(size*Vector2(.23+.52*float(x)/16.0,.38+.44*float(y)/12.0)))
			luminance+=p.r*.2126+p.g*.7152+p.b*.0722
	print("CAPTURE ",filename," ground luma=",snappedf(luminance/192.0,.001)," native size=",image.get_size())
	image.save_jpg(filename,.96)
