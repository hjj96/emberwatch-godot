extends SceneTree
# godot --headless --path . --script res://tests/verify_solo_defense.gd
const MODES := ["normal","creator","fort_test","orc_tide","arcade_horde"]
const NPC_EVENTS := [
	"crewPost","crewWindup","crewCover","arcadeHire","garrisonHit",
	"builderHired","builderPickup","builderDelivery","watchtower_scouthired"
]
var failures := PackedStringArray()
var tag := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if ok: return
	failures.append(tag+" "+message)
	push_error(failures[-1])

func _solo(g: Node3D) -> void:
	_check(not g.crew.local_player and not is_instance_valid(g.crew.model),"unexpected second player")
	_check(not is_instance_valid(g.get("garrison")) and not is_instance_valid(g.get("hired_builders")),"NPC controller loaded")
	_check(g.actor.is_inside_tree() and g.actor.is_visible_in_tree(),"missing host")
	for pattern in ["Hero_guest*","Camp watch*","Warfront guard*","Watch_*","HiredViking_*","TowerScout_*"]:
		_check(g.find_child(pattern,true,false)==null,"unexpected actor "+pattern)
	g.contacts.solve(g)
	for i in g.contacts.count:
		_check(g.contacts.bodies[i].kind!=g.contacts.ALLY,"empty seat has a collider")
	g._update_hud()
	var text := (str(g.readout.text)+" "+str(g.prompt.text)+" "+str(g.preview.text)).to_lower()
	for stale in ["напарник","наём","найм","нанять","дозорный","гарнизон","викинги  ","строители  "]:
		_check(not text.contains(stale),"NPC text in HUD: "+stale)
	for event in g.events:
		_check(event.kind not in NPC_EVENTS,"NPC event: "+str(event.kind))

func _retired_keys(fort: Node3D, g: Node3D) -> void:
	var start: Vector2 = g.position_xz
	g.position_xz = Vector2(g.data.meta.camp.x,g.data.meta.camp.z)
	var coins: int = g.progress.coins
	g.progress.coins = 100
	var stock: Dictionary = g.stock.duplicate()
	var bag: Dictionary = g.bag.duplicate()
	var before: String = g.message
	fort._live_key(g,KEY_K)
	fort._live_key(g,KEY_B)
	_check(g.progress.coins==100 and g.stock==stock and g.bag==bag,"K or B spent resources")
	_check(g.message==before,"K or B still issued a command")
	_solo(g)
	g.progress.coins = coins
	g.position_xz = start

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map in ["compact","frontier"]:
		for mode in MODES:
			tag = map+"/"+mode
			var before := failures.size()
			fort._open_live(map,mode,true)
			var g: Node3D = fort.session
			g.updating = false
			g._set_play_focus(true)
			await process_frame
			_check(g.siege.phase=="prep","initial phase")
			_retired_keys(fort,g)
			fort._live_key(g,KEY_F2)
			if mode!="creator":
				_check(g.crew.local_player and is_instance_valid(g.crew.model),"F2 did not join the second player")
				_check(g.crew.parts.has("BodyPivot") and g.crew.parts.has("FootR"),"connected player lacks an animation rig")
				fort._live_key(g,KEY_F2)
			await process_frame
			_solo(g)
			_check(g.siege.begin(),"start wave")
			for i in 200:
				g.tick(.025,Vector2.ZERO)
				if g.siege.spawn_index>0: break
			_check(g.siege.phase=="wave" and g.siege.spawn_index>0,"enemies did not spawn")
			for i in 12: g.tick(.025,Vector2.ZERO)
			_retired_keys(fort,g)
			if mode=="creator":
				fort._live_key(g,KEY_BACKSPACE)
				_check(g.siege.phase=="prep","could not stop trial")
				_solo(g)
			print("SOLO ",tag," prep, player seat, wave, no NPCs ok=",before==failures.size())
			fort._leave_live()
			await process_frame
	fort.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
