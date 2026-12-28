extends SceneTree
## Run with godot --path . --fixed-fps 20 --script res://tools/play_frontier.gd -- 300
## This entry point is independent of the normal, manual game.
const MAIN = preload("res://scenes/main_mode.gd")
const Controls = preload("res://tools/frontier_player/controls.gd")
const Builder = preload("res://tools/frontier_player/builder.gd")
const Defender = preload("res://tools/frontier_player/defender.gd")

var fort: Node3D
var g: Node3D
var controls: Controls
var builder: Builder
var defender: Defender
var elapsed := 0.0
var wave := 0
var choice := -1
var timer := 0.0
var lesson := -1
var last_lesson := -3.0

func _initialize() -> void:
	run.call_deferred()

func open_game() -> void:
	fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)

func start() -> void:
	fort.menu.mode_buttons[MAIN.ID].pressed.emit()
	g = fort.session
	g._set_play_focus(true)
	controls = Controls.new(g)
	builder = Builder.new(controls)
	defender = Defender.new(controls)
	print("FRONTIER ",g.map_id," physics=",Engine.physics_ticks_per_second)

func draft(dt: float) -> void:
	var xp: Node = g.experience
	var hud: Control = xp.overlay
	if hud._animating_pick: return
	if choice < 0:
		choice = builder.plan.reward(g)
		timer = 0
	if choice < 0: return
	timer += dt
	var first: bool = xp.picked.is_empty()
	if timer > (.68 if first else .32): hud._select(choice)
	if timer > (1.32 if first else .92) and hud._armed():
		print("PICK ",snappedf(elapsed,.01)," level=",xp.level-xp.pending+1," ",xp.choices[choice])
		controls.key([KEY_1,KEY_2,KEY_3,KEY_4][choice])
		choice = -1

func train() -> bool:
	if g.hero_kit.points <= 0 or g.now-last_lesson < 3 or builder.danger(): return false
	for limit in [3,6]:
		for id in [4,0,1,2,3]:
			if g.hero_kit.ranks[id] >= limit: continue
			lesson = id
			last_lesson = g.now
			timer = 0
			controls.release()
			controls.walk()
			controls.key(KEY_H)
			return true
	return false

func study(dt: float) -> void:
	timer += dt
	if timer > 1.68:
		controls.key(KEY_H)
	elif timer > .38 and lesson >= 0:
		if g.armory._selected != lesson: controls.key(KEY_DOWN)
		elif timer > .94:
			controls.key(KEY_ENTER)
			lesson = -1

func step(dt: float) -> void:
	if not g.play_focused: g._set_play_focus(true)
	if paused:
		controls.walk()
		if g.experience.overlay.opened: draft(dt)
		elif g.armory.opened: study(dt)
		return
	if g.hp <= 0:
		controls.walk()
		controls.release()
		return
	if g.siege.wave != wave:
		wave = g.siege.wave
		print("WAVE ",snappedf(elapsed,.01)," ",wave)
	if g.now < .9:
		controls.look(0,.79,dt*.35)
		return
	if builder.job.is_empty():
		if defender.cast():
			controls.walk()
			controls.release()
			return
		if train(): return
	if builder.step(dt):
		defender.quiet = 0
	else:
		defender.step(dt)

func report() -> void:
	var plan := builder.plan
	plan.survey(g)
	print("RUN t=",snappedf(elapsed,.01)," real=",snappedf(Time.get_ticks_msec()*.001,.01),
		" world=",snappedf(g.now,.01)," wave=",g.siege.wave," kills=",g.arcade_horde.total_kills,
		" lvl=",g.experience.level," h=",g.hp," fire=",g.siege.fire," towers=",plan.tower_count,
		" walls=",plan.wall_count," core=",plan.core_count," stock=",g.arcade_horde.sections,
		" cards=",g.battle_forge.cards.size()," xy=",g.position_xz.snapped(Vector2(.1,.1)),
		" task=",builder.job.get("kind","-")," paused=",paused," phase=",g.siege.phase)

func finish(code := 0) -> void:
	controls.release()
	controls.walk()
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	await process_frame
	quit(code)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var duration := 300 if args.is_empty() else args[0].to_int()
	if duration < 1:
		printerr("Expected a duration in seconds")
		quit(2)
		return
	open_game()
	var warmup := 0.0
	while warmup < 2-.00001:
		await process_frame
		warmup += root.get_process_delta_time()
	start()
	var next_report := 0.0
	while elapsed < duration+.00001 and is_instance_valid(g):
		if is_instance_valid(g.summary): break
		var dt := root.get_process_delta_time()
		step(dt)
		if elapsed >= next_report-.00001:
			report()
			next_report += 5
		await process_frame
		elapsed += dt
	if not is_instance_valid(g):
		quit()
		return
	report()
	await finish()
