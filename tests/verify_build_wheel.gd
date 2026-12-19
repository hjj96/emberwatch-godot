extends SceneTree
# Native UI regression. -- --wheel-capture=/absolute/output also saves actual GPU frames.
var errors:=PackedStringArray()
var captures:=""
var pass_count:=0
func _initialize() -> void: call_deferred("_run")
func check(ok:bool,what:String) -> void:
	if not ok:
		errors.append(what)
		push_error(what)
	else: pass_count+=1

func key(code: Key, press:=true, shift:=false) -> void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=code
	ev.keycode=code
	ev.pressed=press
	ev.shift_pressed=shift
	root.push_input(ev,true)

func pad_button(w:Control,id:int,which:JoyButton,pressed:bool) -> void:
	var ev:=InputEventJoypadButton.new()
	ev.device=id
	ev.button_index=which
	ev.pressed=pressed
	w.handle_pad(ev,PackedInt32Array([id]))

func axis(w:Control,id:int,which:JoyAxis,value:float) -> void:
	var ev:=InputEventJoypadMotion.new()
	ev.device=id
	ev.axis=which
	ev.axis_value=value
	w.handle_pad(ev,PackedInt32Array([id]))

func mouse(button: MouseButton, press:bool) -> void:
	var ev:=InputEventMouseButton.new()
	ev.position=root.get_visible_rect().get_center()
	ev.button_index=button
	ev.pressed=press
	root.push_input(ev,true)

func move_to(w:Control,p:Vector2) -> void:
	var motion:=InputEventMouseMotion.new()
	motion.position=w._center_point()+p*w._scale_factor()
	motion.relative=(p-w.cursor)*w._scale_factor()
	root.push_input(motion,true)

func capture(name:String) -> void:
	if captures=="" or DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(captures.path_join(name+".png"))==OK,"capture "+name)

func setup_camera(g:Node3D,at:Vector2) -> void:
	var point:=Vector3(at.x,g.ground(at)+.02,at.y)
	g.cam.position=point+Vector3(0,4.0,7.0)
	g.cam.look_at(point,Vector3.UP)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wheel-capture="): captures=arg.trim_prefix("--wheel-capture=")
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	var device:=7 # Simulated host controller; no physical pad is required.
	await process_frame
	for map_id in ["compact","frontier"]:
		for mode in ["normal","creator","fort_test","orc_tide"]:
			fort._open_live(map_id,mode,true)
			await process_frame
			var g:Node3D=fort.session
			g.set_physics_process(false)
			var w:Control=g.build_wheel
			var b:Node3D=g.build
			var tag:String=map_id+"/"+mode
			if mode=="creator": g.creator.storage.auto=false
			g._set_play_focus(true)
			var cam_yaw:float=g.yaw
			var mouse_mode:=Input.mouse_mode
			var event_count:int=b.blueprints.size()
			var n_records:int=b.records.size()
			var stock_before:Dictionary=g.stock.duplicate()
			key(KEY_F)
			check(w.opened and w.visible and is_zero_approx(w.reveal_time),tag+" opens and accepts input on frame zero")
			key(KEY_F,false)
			check(not w.opened and b.selected=="",tag+" neutral tap cancels")
			key(KEY_F)
			move_to(w,Vector2.UP*200)
			check(w.selected_piece()=="wall" and is_equal_approx(g.yaw,cam_yaw),tag+" mouse picks wall without rotating hero")
			mouse(MOUSE_BUTTON_LEFT,true)
			mouse(MOUSE_BUTTON_LEFT,false)
			check(g.attack_at<0.0 and b.blueprints.size()==event_count and b.records.size()==n_records,tag+" no action while open")
			# Advance a paint tick, then release during the reveal, not after a timer.
			w._process(.045)
			check(w.reveal_time>0.0 and w.reveal_time<w.REVEAL,tag+" stagger is running")
			if map_id=="frontier" and mode=="normal": await capture("01-wheel")
			key(KEY_F,false)
			check(not w.opened and b.selected=="wall" and b.blueprints.size()==event_count and b.records.size()==n_records and stock_before==g.stock,tag+" release arms only")
			check(w.visible and not w.opened and w.tail_commit,tag+" non-modal commit echo")
			check(Input.mouse_mode==mouse_mode,tag+" capture preserved")
			key(KEY_F)
			check(w.opened and is_zero_approx(w.reveal_time) and not w.tail_commit,tag+" reopen preempts the tail")
			move_to(w,Vector2.UP*125)
			check(w.selected_piece()=="wall",tag+" branch remembers piece")
			w._process(.09)
			key(KEY_ESCAPE)
			check(not w.tail_commit and w.visible,tag+" cancellation never plays confirmation")
			w._process(.2)
			check(not w.visible and not w.is_processing(),tag+" no idle updates")
			check(fort.session==g and b.selected=="wall" and not w.opened,tag+" escape cancels only wheel")
			key(KEY_F,false)
			key(KEY_F)
			key(KEY_TAB)
			key(KEY_1)
			check(w.selected_piece()=="fence",tag+" keyboard Tab, 1")
			mouse(MOUSE_BUTTON_RIGHT,true)
			mouse(MOUSE_BUTTON_RIGHT,false)
			key(KEY_F,false)
			check(not w.opened and b.selected=="wall",tag+" right cancel preserves previous piece")
			key(KEY_F)
			g._set_play_focus(false)
			check(not w.opened and b.selected=="wall",tag+" focus loss never commits")
			g._set_play_focus(true)
			key(KEY_F,false)
			g.hp=0
			key(KEY_F)
			check(not w.opened,tag+" downed hero cannot open")
			g.hp=g.HERO_MAX_HP
			key(KEY_F,false)
			var guarded:=LineEdit.new()
			g.canvas.add_child(guarded)
			guarded.grab_focus()
			key(KEY_F)
			check(not w.opened,tag+" another focused control retains input")
			guarded.release_focus()
			guarded.queue_free()
			key(KEY_F,false)
			var selected_before:int=b.rotation_index
			key(KEY_R)
			check(b.rotation_index==(selected_before+1)%4,tag+" ordinary R unchanged")
			b.rotation_index=0
			var cell:=Vector2.INF
			for at in [Vector2(1,-8),Vector2(-7,-6),Vector2(-7,4),Vector2(3,8),Vector2(9,8),Vector2(-11,6),Vector2(-11,-6)]:
				g.position_xz=at+Vector2(0,2.4)
				g.crew.at=at+Vector2(2.5,0)
				var row:Dictionary=b.snap("wall",at,0)
				if b._blueprint_reason(row)=="": cell=at; break
			check(cell.is_finite(),tag+" test site available")
			if cell.is_finite() and mode!="orc_tide":
				setup_camera(g,cell)
				mouse(MOUSE_BUTTON_LEFT,true)
				mouse(MOUSE_BUTTON_LEFT,false)
				if mode=="creator":
					check(b.records.size()==n_records+1 and b.blueprints.size()==event_count and g.creator.layout_dirty,tag+" free Creator build via ordinary click and history")
				else:
					check(b.blueprints.size()==event_count+1 and b.records.size()==n_records and stock_before==g.stock,tag+" one click creates one unfunded plan")
					if b.blueprints.size()==event_count+1:
						var bp:Dictionary=b.blueprints.values()[-1]
						check(bp.paint.albedo_color.a<.6 and bp.paid.is_empty(),tag+" translucent and not paid")
						if map_id=="frontier" and mode=="normal":
							b.hide_selection()
							g._update_hud()
							await capture("02-blueprint")
			if device>=0:
				pad_button(w,device,JOY_BUTTON_LEFT_SHOULDER,true)
				axis(w,device,JOY_AXIS_RIGHT_Y,-1.0)
				check(w.opened and w.selected_piece()=="wall",tag+" host pad picks with right stick")
				pad_button(w,device,JOY_BUTTON_LEFT_SHOULDER,false)
				check(b.selected=="wall" and not w.opened,tag+" pad release selects only")
				if mode!="orc_tide" and cell.is_finite():
					b.rotation_index=1
					var pad_at:=Vector2.INF
					for at in [cell+Vector2(4,0),cell+Vector2(-4,0),cell+Vector2(0,-4),Vector2(-9,-8)]:
						g.position_xz=at+Vector2(0,2.4)
						var row:Dictionary=b.snap("wall",at,1)
						if b._blueprint_reason(row)=="": pad_at=at; break
					if pad_at.is_finite():
						setup_camera(g,pad_at)
						var built:int=b.records.size()+b.blueprints.size()
						pad_button(w,device,JOY_BUTTON_RIGHT_SHOULDER,true)
						pad_button(w,device,JOY_BUTTON_RIGHT_SHOULDER,false)
						check(b.records.size()+b.blueprints.size()==built+1,tag+" RB confirms exactly one")
			if mode!="creator":
				g.crew.set_local(true)
				key(KEY_F)
				var pad_action:=InputEventJoypadButton.new()
				pad_action.button_index=JOY_BUTTON_X
				pad_action.pressed=true
				check(not w.handle(pad_action),tag+" P2 pad is not stolen")
				g.crew.set_local(false)
				key(KEY_ESCAPE)
				key(KEY_F,false)
			print("BUILD WHEEL ",tag," checks=",pass_count," errors=",errors.size())
			fort._leave_live()
			await process_frame
	quit(1 if not errors.is_empty() else 0)
