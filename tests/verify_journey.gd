extends SceneTree
## Menu, input, overlays and irreversible state changes. This test clears
## waves through the damage API. verify_journey_combat exercises real combat.
var failures: PackedStringArray=[]
var game: Node3D
var g: Node3D
var directory:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		push_error(why)
		failures.append(why)

func _key(code: Key) -> void:
	var press:=InputEventKey.new()
	press.physical_keycode=code
	press.pressed=true
	if not g.build_wheel.handle(press): g._unhandled_input(press)

func _tap(code: Key) -> void:
	# Route keys through GUI focus, including while the scene tree is paused.
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.physical_keycode=code
		event.keycode=code
		event.pressed=down
		Input.parse_input_event(event)
		await process_frame
		await process_frame

func _click() -> void:
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	if not g.build_wheel.handle(press): g._unhandled_input(press)
	press.pressed=false
	g._input(press)

func _take(tag: String) -> void:
	if directory.is_empty() or DisplayServer.get_name()=="headless": return
	for i in 3: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(img.save_jpg(directory.path_join(tag+".jpg"),.96)==OK,"capture "+tag)

func _bind() -> void:
	g=game.session
	g.set_physics_process(false)
	g._set_play_focus(true)

func _show() -> void:
	g._update_view(.016,true)
	g._update_hud()

func _run() -> void:
	game=load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await _take("01-menu")
	check(root.gui_get_focus_owner()==game.menu.mode_buttons.journey,"journey default focus")
	await _tap(KEY_ENTER)
	_bind()
	var j: Node=g.journey
	var r: Node3D=g.siege
	var b: Node3D=g.build
	check(g.map_id=="compact" and g.hired_builders.team.size()==1,"Compact, Einar")
	check(g.day_cycle.phase==&"day" and g.stock.wood==8 and g.stock.stone==6,"starter budget")
	_show()
	check(j.hud.target==j.suggested and g.prompt.text.contains("WASD"),"opening waypoint")
	await _take("02-day")
	var left: float=g.day_cycle.seconds_left()
	await _tap(KEY_ESCAPE)
	check(paused and j.screen=="pause","pause")
	g.tick(10,Vector2.ZERO)
	_key(KEY_ENTER)
	check(is_equal_approx(g.day_cycle.seconds_left(),left) and r.phase=="prep","day frozen")
	await _take("03-pause")
	await _tap(KEY_ENTER)
	check(not paused and j.screen=="" and g.day_cycle.phase==&"day","resume without skipping day")
	for i in 90:
		g.tick(.04,Vector2.UP)
		_show()
		if g.prompt.text.contains("Выбери баллисту"): break
	check(g.prompt.text.contains("Выбери баллисту"),"reach first build cue on foot")
	_key(KEY_E)
	check(g.build_wheel.opened and g.build_wheel.selected_piece()=="turret","first build choice")
	_show()
	await _take("04-wheel")
	_key(KEY_4)
	_click()
	check(g.build_wheel.opened and not g.build_wheel.quick,"all blueprints")
	_key(KEY_ESCAPE)
	check(g.build_wheel.quick,"return to basic choices")
	_key(KEY_1)
	_click()
	check(b.selected=="turret" and b.aim_point()==j.suggested,"snap to suggested ballista")
	_show()
	check(g.prompt.text.contains("Поставь чертёж баллисты"),"focused placement help")
	await _take("04b-place")
	_click()
	check(b.blueprints.size()==1 and b.selected=="","first placement")
	check(g.message.contains("Эйнар"),"real material source")
	_show()
	await _take("05-blueprint")
	for i in 900:
		g.tick(.04,Vector2.ZERO)
		if b.blueprints.is_empty(): break
	# The specific build confirmation displays for 2.4 s before the next action.
	for i in 64: g.tick(.04,Vector2.ZERO)
	_show()
	check(b.records.size()==1 and g.stock.wood==4 and g.stock.stone==3,"builder completion")
	check(g.prompt.text.contains("Баллиста готова"),"ready cue")
	await _take("06-built")
	var shots:=0
	var alarm:=false
	for n in range(1,4):
		var expected: int=[20,34,48][n-1]
		check(r.opening.queue.size()==expected,"preview for night "+str(n))
		var money:int=g.progress.coins
		_key(KEY_ENTER)
		for i in 142: g.tick(.05,Vector2.ZERO)
		check(r.phase=="wave" and r.opening.queue.size()==expected,"real night "+str(n))
		for i in 3400:
			g.tick(.05,Vector2.ZERO)
			if n==1 and i==300:
				_show()
				await _take("07-night")
				_key(KEY_ESCAPE)
				var age:float=r.elapsed
				g.tick(3,Vector2.ZERO)
				check(j.screen=="pause" and r.elapsed==age,"battle frozen")
				j.respond("resume")
			if n==1 and not alarm:
				if not j.danger: continue
				alarm=true
				check(g.siege_audio.counts.get("watchHorn",0)>0,"horn on breach")
				_show()
				check(g.siege_hud.cue.text.contains("у костра") and j.hud.target.is_finite(),"priority alarm")
				await _take("08-danger")
			if r.phase!="wave": break
			for foe in r.enemies.duplicate():
				r._damage(foe,int(foe.hp),g.position_xz,false)
		check(r.phase=="prep" and r.wave==n+1,"next preparation "+str(n))
		if r.phase!="prep": break
		check(j.nights==n and g.progress.coins==money+8,"one payment per night")
		if not directory.is_empty() and DisplayServer.get_name()!="headless":
			# Simulated ticks don't advance rendering tweens or combat text.
			await create_timer(1.0).timeout
		if n==1:
			shots=r.last_clear.ballista_kills
			check(shots>0 and alarm and j.clan.residents.size()==1,"smith, battle and report")
			_show()
			await _take("09-smith")
		if n==2: _key(KEY_ENTER)
		if n!=2:
			for i in 185: g.tick(.05,Vector2.ZERO)
		if n==1:
			g.position_xz=Vector2(4,-3)
			_show()
			check(g.prompt.text.contains("Зарядить"),"service controls survive general advice")
			_key(KEY_E)
			_key(KEY_TAB)
			var piece: String=g.build_wheel.selected_piece()
			_key(KEY_ENTER)
			check(piece!="" and not g.build_wheel.opened and b.selected==piece and g.day_cycle.phase==&"day","keyboard pick on day two")
			_key(KEY_ESCAPE)
		if n==2:
			check(j.screen=="post" and j.clan.sentries.size()==2,"no skipping assignment")
			await _take("10-post")
			j.respond("west")
			check(j.clan.post==1 and not paused,"west assignment")
			for i in 185: g.tick(.05,Vector2.ZERO)
		if n==3:
			check(j.screen=="victory" and j.clan.residents.size()==5 and paused,"third dawn")
			await _take("11-victory")
			var before: Array=b.records.keys()
			j.respond("continue")
			check(j.endless and not paused and before==b.records.keys() and r.wave==4,"continue in same fort")
			_key(KEY_ENTER)
			for i in 145: g.tick(.05,Vector2.ZERO)
			check(r.phase=="wave" and r.wave==4,"endless night")
	check(g.events.filter(func(e): return e.kind=="journeyWon").size()==1,"one victory")
	game._leave_live()
	await process_frame
	game.menu.map_buttons.frontier.pressed.emit()
	game.menu.mode_buttons.journey.pressed.emit()
	_bind()
	check(g.map_id=="frontier" and g.journey.nights==0,"fresh Frontier")
	_key(KEY_ENTER)
	for i in 2100:
		g.tick(.05,Vector2.ZERO)
		if g.journey.blocked(): break
	check(g.journey.screen=="defeat" and paused,"idle player can lose")
	await _take("12-defeat")
	g.journey.respond("retry")
	await process_frame
	await process_frame
	check(not paused and game.session!=g and game.session.map_id=="frontier","restart")
	_bind()
	_key(KEY_ESCAPE)
	g.journey.respond("menu")
	await process_frame
	check(not paused and game.menu.visible and not game.session,"safe exit")
	print("JOURNEY 20/34/48, ballista kills=",shots," alarms=",alarm," failures=",failures)
	quit(0 if failures.is_empty() else 1)
