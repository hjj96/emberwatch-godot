extends SceneTree
## Enter through the actual menu on both maps. Optional native screenshots/clips.
var failures: PackedStringArray=[]

func _initialize() -> void: call_deferred("_run")

func require(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)

func _by_kind(life: Node3D, kind: int) -> Array:
	return life.spots.filter(func(s: Dictionary) -> bool: return s.kind==kind)

func _visible(life: Node3D) -> Vector2i:
	return Vector2i(life.wings.multimesh.visible_instance_count,life.motes.multimesh.visible_instance_count)

func _visit(g: Node3D, life: Node3D, spot: Dictionary, pos: Vector2, t: float) -> void:
	g.position_xz=pos
	g.now=t
	var towards:=pos.direction_to(spot.at)
	g.yaw=atan2(-towards.x,-towards.y)
	g._update_view(.015,true)
	life.update_life(.26)

func _capture(g: Node3D, life: Node3D, spot: Dictionary, label: String, clip: bool=false, close: bool=false) -> void:
	var dest:=OS.get_environment("EMBERWATCH_LIFE_CAPTURE")
	if dest.is_empty(): return
	var offset := Vector2(2.2,-2.35) if spot.kind==2 else Vector2(1.80,3.45)
	var pos: Vector2=spot.at+offset
	_visit(g,life,spot,pos,2.42)
	g._update_hud()
	for i in (21 if clip else 1):
		_visit(g,life,spot,pos,2.42+i*.067)
		if close:
			var p: Vector2=spot.at
			var y: float=g.ground(p)
			# Optional close camera is proof only; nobody ships with this view.
			g.cam.position=Vector3(p.x+.65,y+1.79,p.y+2.55)
			g.cam.look_at(Vector3(p.x,y+.96,p.y),Vector3.UP)
		await RenderingServer.frame_post_draw
		var frame:=root.get_texture().get_image()
		if frame and not frame.is_empty():
			frame.save_png(dest.path_join("%s-%02d.png"%[label,i]))
		else:
			require(false,label+": native capture returned no image")
			break

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for id: String in ["compact","frontier"]:
		var mark:=failures.size()
		fort.menu.map_buttons[id].pressed.emit()
		for mode: String in ["normal","creator","fort_test","orc_tide"]:
			var tag:=id+"/"+mode
			if mode=="orc_tide": fort.menu.find_child("OrcTide",true,false).pressed.emit()
			else: fort.menu.mode_buttons[mode].pressed.emit()
			var g: Node3D=fort.session
			g.updating=false
			var life: Node3D=g.get_node_or_null("MapLife")
			require(life!=null,tag+": common ambience missing")
			if not life: continue
			require(_visible(life)==Vector2i.ZERO,tag+": spawn/build yard clutter")
			require(life.get_child_count()==2 and life.find_children("*","CollisionObject3D",true,false).is_empty() and life.find_children("*","Light3D",true,false).is_empty(),tag+": effects not batched or affect gameplay")
			var wings:=_by_kind(life,0)
			var dust:=_by_kind(life,1)
			var water:=_by_kind(life,2)
			require(wings.size()>=(3 if id=="compact" else 7) and dust.size()>=(1 if id=="compact" else 2) and water.size()==(0 if id=="compact" else 2),tag+": missing biome witnesses %d/%d/%d"%[wings.size(),dust.size(),water.size()])
			for s: Dictionary in life.spots:
				var p: Vector2=s.at
				require(p.length()>=life.BUILD_CLEAR and maxf(absf(p.x),absf(p.y))<float(g.data.meta.limit),tag+": anchor inside build pad or off map")
				var wet: float=g._surface(p,g.data.wet)
				require(wet>=.35 if s.kind==2 else wet<.10,tag+": wrong habitat for "+s.name)
				g.position_xz=p
				g.now=4.0
				life.update_life(.26)
				var amounts:=_visible(life)
				require(amounts.x<=6 and amounts.y<=16,tag+": active geometry broke budget")
				if mode=="orc_tide": require(amounts==Vector2i.ZERO,tag+": overhead shows small flying decoration")
				elif s.kind==0: require(amounts.x>=1,tag+": missing butterfly at "+s.name)
				else: require(amounts.y>=1,tag+": missing small drift at "+s.name)

			if not wings.is_empty() and mode!="orc_tide":
				var choice: Dictionary=wings[0]
				g.position_xz=choice.at
				g.now=1.0
				life.update_life(.26)
				var before: Vector3=life.butterfly_transform(choice,0,g.now).origin
				g.now=1.4
				life.update_life(.1)
				var after: Vector3=life.butterfly_transform(choice,0,g.now).origin
				require(before.distance_to(after)>.025 and before.distance_to(after)<1.50,tag+": discontinuous or static flight")
				if DisplayServer.get_name()!="headless":
					var drawn: Vector3=life.wings.multimesh.get_instance_transform(0).origin
					require(drawn.distance_to(after)<.001,tag+": native batch frame not updated")
				require(absf(after.y-g.ground(Vector2(after.x,after.z)))<1.6,tag+": flying too high from ground")
				g.position_xz=Vector2.ZERO
				life.update_life(.26)
				require(_visible(life)==Vector2i.ZERO,tag+": previous zone stays activated from camp")
				if mode=="normal":
					await _capture(g,life,choice,id+"-wings")
					if id=="compact": await _capture(g,life,choice,id+"-detail",true,true)
					if not water.is_empty(): await _capture(g,life,water[0],id+"-creek")
			if mode=="normal":
				print("MAP LIFE ",id," butterflies=",wings.size()," forest=",dust.size()," creek=",water.size())
			fort._live_key(g,KEY_ESCAPE)
			await process_frame
		print("MAP LIFE ",id," four menu entries, near/far, air/shore and budgets checked ok=",failures.size()==mark)
	quit(0 if failures.is_empty() else 1)
