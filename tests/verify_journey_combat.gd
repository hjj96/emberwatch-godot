extends SceneTree
## Solo playthrough. Optional --frontier and --axes after the argument separator.
## Only issue movement, attacks, orders, blueprints and keys. Enemies and health
## are entirely controlled by the live simulation.
const STEP := .05
const WEST := Vector2(-6,4)
const WAVE_SIZES := [20,34,48]
var g: Node3D
var raid: Node3D
var axes := OS.get_cmdline_user_args().has("--axes")
var next_attack := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game: Node3D=preload("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var map_id:="frontier" if OS.get_cmdline_user_args().has("--frontier") else "compact"
	game._open_live(map_id,"journey")
	g=game.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	raid=g.siege
	var error:=_campaign()
	if error!="": push_error("%s, ночь %d: %s"%[map_id,raid.wave,error])
	game._leave_live()
	quit(0 if error.is_empty() else 1)

func _campaign() -> String:
	if g.hired_builders.team.is_empty() or not _build(g.journey.suggested):
		return "Эйнар не построил первую баллисту"
	for night in range(1,4):
		if night==3:
			if g.journey.screen!="post": return "нет выбора поста"
			g.journey.respond("north")
			if g.journey.clan.post!=0: return "дозорные не приняли приказ"
		if night>1 and not _prepare(night): return "не удалось снарядиться: "+g.message
		if not _walk(Vector2(0,-3.9) if night<3 else Vector2(-2.2,-2.1)):
			return "нет прохода к месту обороны"
		var expected: int=WAVE_SIZES[night-1]
		var coins: int=g.progress.coins
		var first_event: int=g.events.size()
		_key(KEY_ENTER)
		for i in 200:
			if raid.phase=="wave": break
			g.tick(STEP,Vector2.ZERO)
		if raid.phase!="wave" or raid.wave!=night or raid.opening.queue.size()!=expected:
			return "неверный старт волны"
		_defend()
		print("JOURNEY ",g.map_id," axes=",axes," night=",night," killed=",raid.kills,
			"/",expected," elapsed=",snappedf(raid.elapsed,.1)," fire=",raid.fire," hp=",g.hp)
		if raid.phase!="prep" or raid.wave!=night+1 or raid.fire<=0 or raid.kills!=expected:
			return "оборона не завершена, осталось врагов: "+str(raid.enemies.size())
		var events: Array=g.events.slice(first_event)
		var hit:="axeHit" if axes or night==1 else "runeHit"
		if not events.any(func(e): return e.kind==hit): return "нет ударов героя"
		if not events.any(func(e): return e.kind=="shoot"): return "баллиста не стреляла"
		if night==3 and not events.any(func(e): return e.kind=="spawn" and e.family=="champion"):
			return "вожак не вышел на поле"
		if g.progress.coins!=coins+8: return "неверная награда за ночь"
		for i in 220:
			if g.day_cycle.phase!=&"dawn": break
			g.tick(STEP,Vector2.ZERO)
	if g.journey.screen!="victory": return "нет победы после третьего рассвета"
	return ""

func _key(code: Key) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=true
	g._unhandled_input(event)

func _walk(at: Vector2) -> bool:
	for i in 150:
		var pos: Vector2=g.position_xz
		if pos.distance_to(at)<=.45:
			g.tick(STEP,Vector2.ZERO)
			return true
		var path: Array=g.crew._route(pos,at,40.0)
		g.tick(STEP,pos.direction_to(at if path.is_empty() else path[0]))
	return false

func _build(at: Vector2) -> bool:
	if not _walk(at-at.normalized()*2.5): return false
	var id: String=g.build.stake_blueprint("turret",at,0)
	if id.is_empty(): return false
	for i in 1000:
		g.tick(STEP,Vector2.ZERO)
		if not g.build.blueprints.has(id): return true
	return false

func _prepare(night: int) -> bool:
	if not _walk(Vector2(2.4,-1.7)): return false
	if night==2 and not axes: _key(KEY_P)
	var bench: Dictionary=g.data.meta.workbench
	var station:=Vector2(bench.x,bench.z-1.6)
	if not _walk(station): return false
	if night==2 and not axes:
		_key(KEY_5)
		_key(KEY_U)
		if not g.rune_hammer.rune: return false
	_key(KEY_T)
	if not _walk(g.journey.suggested+Vector2.DOWN*2.35): return false
	_key(KEY_T)
	if axes:
		if night==2: return _build(WEST)
		if not _walk(station): return false
		_key(KEY_T)
		if not _walk(WEST+Vector2.RIGHT*2.35): return false
		_key(KEY_T)
	return true

func _defend() -> void:
	next_attack=0.0
	var move:=Vector2.ZERO
	# Reconsider the next move every 200 ms. Stop after 150 simulated seconds
	# so a stalled enemy outside the courtyard also fails the test.
	for i in 3000:
		if g.hp<=0: move=Vector2.ZERO
		elif i%4==0: move=_choose_action()
		g.tick(STEP,move)
		if raid.phase!="wave": return

func _choose_action() -> Vector2:
	var at: Vector2=g.position_xz
	var threat:=Vector2.INF
	var rank:=INF
	var target:=Vector2.INF
	var reach:=3.12
	for foe in raid.enemies:
		if foe.hp<=0: continue
		var pos: Vector2=foe.at
		var gap:=at.distance_to(pos)
		var score:=pos.length()+.28*gap+(3.0 if foe.lift>.8 else .0)
		if score<rank:
			rank=score
			threat=pos
		if gap<reach and foe.lift<=.58 and raid._line_clear(at,pos,"",.78):
			reach=gap
			target=pos
	if target.is_finite() and raid.elapsed>=next_attack and g.now>=g.attack_at:
		var dir:=at.direction_to(target)
		g.yaw=-atan2(dir.x,-dir.y)
		if g.rune_hammer.charge>=100 and not g.rune_hammer.empowered(): _key(KEY_H)
		g.attack("")
		next_attack=raid.elapsed+.7
	if threat.length()>=6.5: return Vector2.ZERO
	if raid._line_clear(at,threat,"",.78):
		return at.direction_to(threat) if at.distance_to(threat)>2.35 else Vector2.ZERO
	# Circle around the solid fire pit to reach attackers on the opposite side.
	var goal:=threat.normalized()*maxf(2.5,threat.length())
	if at.length()<6.0 and threat.length()<6.0:
		var step:=at.normalized().rotated(clampf(at.angle_to(goal),-.65,.65))*2.8
		return at.direction_to(step) if at.distance_to(step)>.45 else Vector2.ZERO
	var path: Array=g.crew._route(at,goal,55.0)
	return at.normalized().orthogonal() if path.is_empty() else at.direction_to(path[0])
