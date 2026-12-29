extends Node3D
## Sound belongs to a run. Reuse a fixed spatial pool, reserving three channels
## for rewards / warnings. All decisions use a private RNG, never combat RNG.
const LANG = preload("res://scenes/language.gd")
const WEAPON = preload("res://scenes/weapon_audio.gd")
const WORLD = preload("res://scenes/world_audio.gd")
const BANK = preload("res://scenes/audio_bank.gd")
const VOICE_COUNT := 16
const VOLUME_FILE := "user://frontier_audio.cfg"
const OUTDOORS := ["brush","ember_pop","finch"]
const UI_VOICES := 3
const BURST := 5
# Individual voices still have their own recovery. Within a mixed horde keep
# distinct windows for pain, falling and dying, independent of hero sounds.
const MOB_GAP := {"hurt":.11,"land":.14,"death":.16}
const MOB_REPEAT := {"hurt":.24,"land":.23,"death":.36}
const GAP := {"sheep":.9,"raven":.58,"wolf":.82,"horn":.76,"dragon":.6,"breath":.58,
	"steam":.24,"conduction":.18,"shatter":.18,"round_hit":.055,
	"waveOpen":.90,"waveWind":1.1,"axeContact":.09,"heroContact":.13,
	"hero_step":.13,"foe_step":.17,"foe_attack":.32,"foe_hurt":.29,"foe_death":.42,
	"chitter":.35,"carapace":.28,"brush":1.5,"finch":9.0,"ember_pop":.41,
	"hero_attack":.15,"hero_hurt":.22,"hero_death":.6,"throw":.23,"land":.19,"bow":.14,
	"cast":.22,"slam":.26,"card":.05,"level":.35,"wood_hit":.16,"stone_hit":.16,
	"tree_fall":.35,"rock_break":.29,"collapse_stone":.3,"collapse_wood":.3}
const ACTORS := {
	"hero_step":[2,-7.0],"hero_attack":[4,0.0],"hero_hurt":[5,-1.0],"hero_death":[6,2.0],
	"foe_step":[1,-11.0],"foe_attack":[2,-5.0],"foe_hurt":[2,-6.0],"foe_death":[3,-4.0],
	"bow":[2,-4.0],"cast":[3,-3.0],"throw":[2,-4.0],"slam":[4,-1.0],"land":[2,-5.0]}
const ENEMY_SHOTS := {
	"venom":["venom","acid_hit"],"void":["void","magic_hit"],"shard":["arcane","ice_hit"],
	"fire":["flame","fire_hit"],"storm":["storm","spark_hit"],"bomb":["throw","shell_hit"],
	"ice":["frost","ice_hit"],"soul":["swarm","magic_hit"],"flask":["throw","acid_hit"],
	"time":["sun","magic_hit"],"bolt":["bow","bolt_hit"],"rune":["cast","spark_hit"]}
const RALLIES := {"rebirth":"arcane","shell":"build_stone","sap":"venom","eclipse":"void",
	"tide":"swarm","charge":"slam","frost":"frost","embers":"flame"}
const MATERIALS := {
	"timber":{"attack":"stake","hurt":"wood_hit","death":"collapse_wood"},
	"construct":{"attack":"slam","hurt":"stone_hit","death":"collapse_stone"},
	"spirit":{"attack":"void","hurt":"magic_hit","death":"swarm"},
	"slime":{"attack":"venom","hurt":"acid_hit","death":"acid_hit"}}
var g: Node3D
var samples: Dictionary = {}
var voices: Array[Dictionary] = []
var last_at := {}
var counts := {}
var cursor := 0
static var muted_for_run := false
static var levels := {"effects":100,"nature":100,"music":80}
static var loaded := false
var muted := false
var ambience: Node
var music := preload("res://scenes/frontier_music.gd").new()
var actors := preload("res://scenes/actor_foley.gd").new()
var _rng := RandomNumberGenerator.new()
var _last_take := {}
var _bags := {}
var _pending := {}
var _bus := &""
var _audible := false
var _focused := true

static func read_levels(path: String = VOLUME_FILE) -> void:
	if loaded: return
	loaded = true
	var config := ConfigFile.new()
	if config.load(path)!=OK: return
	var saved_mute: Variant = config.get_value("volume","muted",false)
	muted_for_run = saved_mute is bool and saved_mute
	for group in levels:
		var saved: Variant = config.get_value("volume",group,levels[group])
		if saved is int: levels[group] = clampi(saved,0,100)

static func group_gain(group: String) -> float:
	# A half-way slider attenuates the signal by 12 dB.
	return maxf(-80.0,linear_to_db(pow(float(levels[group])*.01,2.0)))

func set_level(group: String, value: int) -> void:
	if not levels.has(group): return
	levels[group] = clampi(value,0,100)
	for slot in voices:
		if slot.get("group","")==group:
			_level_voice(slot)
	if group=="nature": ambience.update_volume()
	if group=="music": music.refresh()

static func save_levels(path: String = VOLUME_FILE, save_mute := false) -> void:
	var config := ConfigFile.new()
	config.load(path)
	for group in levels: config.set_value("volume",group,levels[group])
	# F5 remains temporary. Only the settings switch changes the saved mute state.
	if save_mute: config.set_value("volume","muted",muted_for_run)
	var result := config.save(path)
	if result!=OK: push_warning(LANG.t("Громкость не сохранена (%s)")%error_string(result))

func _level_voice(slot: Dictionary) -> void:
	var db: float=slot.dry_db+group_gain(slot.group)
	slot.node.volume_db=db
	# A tower behind the hero can almost touch the third-person camera.
	# Keep the near-field boost bounded even at a very low slider setting.
	if not slot.alert: slot.node.max_db=db+2.0

func setup(live: Node3D) -> void:
	g = live
	read_levels()
	muted = muted_for_run
	_rng.randomize()
	actors.setup(g)
	samples = BANK.load_samples()
	_audible = DisplayServer.get_name()!="headless" or OS.get_cmdline_user_args().has("--mix-audio")
	# Only non-spatial UI voices should continue while a card is being chosen.
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _audible: _install_bus()
	for i in VOICE_COUNT:
		var node: Node
		if i<UI_VOICES:
			node = AudioStreamPlayer.new()
		else:
			var spot := AudioStreamPlayer3D.new()
			spot.unit_size = 9.0
			spot.max_distance = 43.0
			spot.max_db = 0.0
			spot.panning_strength = 1.65
			spot.attenuation_filter_cutoff_hz = 15500.0
			spot.attenuation_filter_db = -5.0
			spot.process_mode = Node.PROCESS_MODE_PAUSABLE
			node = spot
		add_child(node)
		if _audible: node.bus = _bus
		voices.append({"node":node,"until":-1.0,"priority":0,"alert":i<UI_VOICES})
	ambience = preload("res://scenes/siege_ambience.gd").new()
	add_child(ambience)
	ambience.process_mode = Node.PROCESS_MODE_PAUSABLE
	ambience.setup(g,muted)
	if _audible:
		for layer in ambience.layers: layer.bus = _bus
	add_child(music)
	music.setup(self)

func _install_bus() -> void:
	# Leave Master and other sessions alone. Compression handles sustained
	# volleys, a final ceiling catches simultaneous transients.
	_bus = StringName("Frontier_%d" % get_instance_id())
	var index := AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index,_bus)
	AudioServer.set_bus_send(index,&"Master")
	var glue := AudioEffectCompressor.new()
	glue.threshold = -14
	glue.ratio = 2.4
	glue.attack_us = 3600
	glue.release_ms = 115
	glue.gain = 4.5
	AudioServer.add_bus_effect(index,glue)
	var peak := AudioEffectHardLimiter.new()
	peak.ceiling_db = -1.6
	peak.release = .085
	AudioServer.add_bus_effect(index,peak)

func _exit_tree() -> void:
	music.stop()
	for slot in voices: slot.node.stop()
	if not _bus.is_empty():
		var index := AudioServer.get_bus_index(_bus)
		if index>0: AudioServer.remove_bus(index)

func tick(dt: float) -> void:
	ambience.tick(dt)
	actors.tick(dt)
	dispatch()

func _process(_delta: float) -> void:
	if get_tree().paused and g.events.size()!=cursor:
		dispatch()

func set_focused(value: bool) -> void:
	_focused = value
	music.refresh()
	if _audible: AudioServer.set_bus_mute(AudioServer.get_bus_index(_bus),not value)
	if not value:
		_pending.clear()
		cursor = g.events.size()
	ambience.set_silenced(not value or muted)
	for slot in voices:
		slot.node.stream_paused = not value or (not slot.alert and get_tree().paused)

func toggle() -> void:
	muted = not muted
	muted_for_run = muted
	music.refresh()
	ambience.set_silenced(muted or not g.play_focused)
	cursor = g.events.size()
	_pending.clear()
	if muted:
		for slot in voices:
			slot.node.stop()
			slot.until = -1.0
	g._say(LANG.t("Звуки выключены · F5") if muted else LANG.t("Звуки включены · F5"))

func actor_cue(kind: String, at: Vector2, family: String, heavy := false) -> void:
	if muted or not _focused: return
	var key := kind
	if kind in ["step","attack","hurt","death"]:
		key = ("hero_" if family=="hero" else "foe_")+kind
	if not ACTORS.has(key): return
	var spec: Array = ACTORS[key]
	var pitch := .81 if heavy else 1.22 if family in ["flyer","runner"] else 1.0
	var gain := float(spec[1])+(1.5 if heavy else 0.0)
	var reaction := "mob_"+family+"_"+kind if MOB_GAP.has(kind) else ""
	if samples.has(reaction):
		key = reaction
		pitch = .88 if heavy else 1.0
		if kind=="land": gain-=1.5
	elif family in ["brute","flyer","insect"] and kind in ["attack","hurt","death"]:
		key = "chitter" if kind=="attack" else "carapace"
		if kind=="death": pitch *= .68
	elif MATERIALS.has(family) and MATERIALS[family].has(kind):
		key = MATERIALS[family][kind]
		if kind=="death": pitch *= .78
	_offer([key,at,int(spec[0]),pitch,gain])

func _cue(ev: Dictionary, wave_open: bool) -> Array:
	match ev.kind:
		"waveOpen","arcadeStage": return ["waveOpen",null,5,1.0,-3.0]
		"portalOpen":
			if not wave_open: return ["waveWind",null,4,1.0,-5.0]
		"waveCleared": return ["siegeBreath",null,6]
		"arcadeBoss","arcadeBossFury": return ["siegeHeld",null,6,.83,-1.0]
		"orcArrowImpact","hexImpact":
			return ["bolt_hit" if ev.kind=="orcArrowImpact" else "magic_hit",ev.at,2,.92,-4.5 if ev.hit else -8.0]
		"bestiaryLaunch","bestiaryImpact":
			if not ENEMY_SHOTS.has(ev.element): return []
			var launch: bool = ev.kind=="bestiaryLaunch"
			var sound: String = ENEMY_SHOTS[ev.element][0 if launch else 1]
			return [sound,ev.origin if launch else ev.at,2,.87,-4.5 if launch or ev.hit else -8.0]
		"bossGrant":
			# Several allies can be buffed at once. The mixer combines them.
			return [RALLIES[ev.power],ev.origin,4,.72,1.0]
		"reloaded": return ["socketLatch",g.position_xz,2]
		"axeHit","localVikingHit":
			var contact: Vector2 = ev.get("at",g.position_xz)
			match StringName(ev.get("style","")):
				&"overhead": return ["axeContact",contact,4,.81,1.8]
				&"rising": return ["axeContact",contact,4,1.13,0.0]
				_: return ["axeContact",contact,4,.99,0.0]
		"heroContact":
			var hit: Vector3 = ev.at
			var contact := Vector2(hit.x,hit.z)
			match ev.style:
				&"overhead": return ["heroContact",contact,5,.79,1.0,hit.y]
				&"rising": return ["heroContact",contact,5,1.08,0.0,hit.y]
				_: return ["heroContact",contact,5,.96,0.0,hit.y]
		"runeLaunch","runeTurn": return ["storm",ev.at,2]
		"upgradeContact": return ["runeSeat",ev.origin,4,1.24,-4.0]
		"runeCatch": return ["runeSeat",ev.at,3]
		"thunderBegin": return ["thunderOn",null,6]
		"shoot","arcadeBoltLaunch","arcadeBoltHit","forgeLaunch","forgeImpact","towerPhase","forgeCombo","artilleryLaunch","artilleryImpact":
			return WEAPON.cue(ev,g)
	return WORLD.cue(ev,g)

func _ready_to_play(key: String, now: float) -> bool:
	# A warmed-up gun fires every 60 ms, sometimes just two physics ticks apart.
	var gap: float = .03 if key in WEAPON.BURSTS else GAP.get(key,.11)
	if key.begins_with("mob_"):
		var kind := key.get_slice("_",2)
		if now-float(last_at.get("mob_"+kind,-50.0))<float(MOB_GAP[kind]): return false
		gap = MOB_REPEAT[kind]
	return now-float(last_at.get(key,-50.0))>=gap

func _offer(cue: Array) -> void:
	if cue.is_empty(): return
	var key: String = cue[0]
	if levels["nature" if key in OUTDOORS else "effects"]==0: return
	if not samples.has(key): return
	var pos: Variant = cue[1]
	var now: float = Time.get_ticks_msec()*.001 if pos==null else g.now
	if not _ready_to_play(key,now): return
	var distance := 0.0
	if pos!=null:
		distance = Vector2(pos).distance_squared_to(g.position_xz)
		if distance>38.0*38.0 and g.crew and g.crew.local_player:
			distance = minf(distance,Vector2(pos).distance_squared_to(g.crew.at))
		if distance>38.0*38.0: return
	# Keep only the nearest representative per sample in a frame. A hundred
	# deaths still need just one voice, one sort entry and one pitch draw.
	var score := float(cue[2])-distance/1450.0
	# Keep UI notifications ahead of volleys. Rotate similarly distant voices
	# when more than five different guns keep firing on the same frame.
	if pos==null: score += 1.0
	elif now-float(last_at.get(key,-50.0))<.8: score -= .18
	var group := "mob_"+key.get_slice("_",2) if key.begins_with("mob_") else key
	if not _pending.has(group) or score>_pending[group].score:
		_pending[group] = {"cue":cue,"score":score}

func dispatch() -> void:
	if g.events.size()<cursor: cursor = 0
	var first := cursor
	cursor = g.events.size()
	if muted or not _focused:
		_pending.clear()
		return
	var intro := false
	for i in range(first,cursor):
		if g.events[i].kind in ["waveOpen","arcadeStage"]: intro = true
	for i in range(first,cursor):
		var ev: Dictionary = g.events[i]
		actors.event(ev)
		_offer(_cue(ev,intro))
	if _pending.is_empty(): return
	var batch := _pending.values()
	_pending.clear()
	batch.sort_custom(func(a,b): return a.score>b.score)
	var played := 0
	for request in batch:
		if _play(request.cue): played += 1
		if played>=BURST: return

func _take(key: String, size: int) -> int:
	if size<=1: return 0
	var last: int = _last_take.get(key,-1)
	var pick: int
	if size>2:
		# Draw all takes once, including across loud and quiet passages.
		# Keep the first draw of each new bag different from the last one.
		var bag: Array = _bags.get(key,[])
		if bag.is_empty():
			bag = range(size)
			_bags[key] = bag
		var index := _rng.randi_range(0,bag.size()-1)
		if bag.size()==size and bag[index]==last:
			index = (index+_rng.randi_range(1,size-1))%size
		pick = bag.pop_at(index)
	else:
		pick = (last+_rng.randi_range(1,size-1))%size
	_last_take[key] = pick
	return pick

func _play(cue: Array) -> bool:
	var key: String = cue[0]
	var place: Variant = cue[1]
	var priority: int = cue[2]
	var now: float = Time.get_ticks_msec()*.001 if place==null else g.now
	if not samples.has(key) or not _ready_to_play(key,now): return false
	var choice: Dictionary = {}
	var active := 0
	for slot in voices:
		if bool(slot.alert)!=(place==null): continue
		if now>=slot.until:
			if choice.is_empty() or now<choice.until: choice = slot
		else:
			active += 1
			if priority>int(slot.priority) and (choice.is_empty() or (now<choice.until and slot.priority<choice.priority)):
				choice = slot
	if choice.is_empty(): return false
	var pool: Array = samples[key]
	var pick := _take(key,pool.size())
	var node: Node = choice.node
	var stream: AudioStream = pool[pick]
	var pitch: float = float(cue[3]) if cue.size()>3 else 1.0
	var gain: float = float(cue[4]) if cue.size()>4 else 0.0
	if place!=null:
		var repeating := key.begins_with("ballista") or key.begins_with("catapult") or key.begins_with("cannon")
		pitch *= _rng.randf_range(.936,1.064) if repeating else _rng.randf_range(.966,1.036)
		if repeating and now-float(last_at.get(key,-50.0))<1.1: gain-=2.7
		gain += _rng.randf_range(-.95,.35) - minf(5.5,maxi(0,active-3)*.65)
		var height: float = float(cue[5]) if cue.size()>5 and cue[5] is float else g.ground(place)+.82
		node.position = Vector3(place.x,height,place.y)
	node.stream = stream
	node.pitch_scale = pitch
	choice.group = "nature" if key in OUTDOORS else "effects"
	choice.dry_db = (-6.5 if place==null else -7.0)+gain
	_level_voice(choice)
	if _audible: node.play()
	if key=="wolf":
		music.duck=.95
		ambience.eclipse_left=.95
	elif priority>=5: music.duck=maxf(music.duck,.44)
	choice.until = now+stream.get_length()/pitch
	choice.priority = priority
	last_at[key] = now
	if key.begins_with("mob_"): last_at["mob_"+key.get_slice("_",2)] = now
	counts[key] = int(counts.get(key,0))+1
	return true
