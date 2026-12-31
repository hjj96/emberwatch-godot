extends SceneTree
## Add --audio-driver Dummy --max-fps 60 before --script and -- --mix-audio
## after it to record the actual Frontier bus (no microphone / OS mixer).
const CREATURES := {"17-serpent":"snake","19-hornet":"insect","33-draugr":"bone",
	"01-drummer":"orc","14-toad":"beast","20-gargoyle":"stone","55-grinder":"metal",
	"56-ballista":"wood","25-wraith":"ghost","52-slime":"slime","23-ray":"wing",
	"B10-dragon":"dragon","43-pyro":"mage"}
const REACTIONS := ["hurt","land","death"]
var g: Node3D
var sound: Node3D
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, label: String) -> void:
	if not value:
		failures+=1
		push_error("Frontier mix: "+label)

func _bank() -> void:
	var music: AudioStreamPlayer=sound.music
	_check(music.tracks.size()==4,"playlist size")
	var prior: int=-1
	for batch in 4:
		var used: Array[int]=[]
		for i in music.tracks.size():
			var choice: int=music._take()
			_check(prior!=choice and not used.has(choice),"shuffle bag or repeat")
			used.append(choice)
			prior=choice
			var song: AudioStreamSynchronized=music.tracks[choice]
			var tune: AudioStreamOggVorbis=song.get_sync_stream(0)
			var pulse: AudioStreamOggVorbis=song.get_sync_stream(1)
			_check(not tune.loop and not pulse.loop and tune.get_length()>35 and
				is_equal_approx(tune.get_length(),pulse.get_length()),"score sync")
	var expected := sound.ACTORS.keys() as Array
	expected.append_array(sound.RALLIES.values())
	expected.append_array(["brush","ember_pop","finch","wood_hit","build_rig","build_stone",
		"build_wood","collapse_wood","collapse_stone","repair","dismantle","rock_break","tree_fall",
		"card","level","tower_level","boost_damage","boost_rate","boost_range","axeContact",
		"heroContact","chitter","carapace"])
	for row in sound.WEAPON.VOICES.values():
		expected.append_array(row.slice(0,2))
	expected.append_array(sound.WEAPON.PHASES.values())
	expected.append_array(sound.WEAPON.REACTIONS)
	expected.append_array(["flyby","capacitor","gravity","suction","sheep","hammer_return","rewind","mine_burst","rebirth"])
	for pair in sound.ENEMY_SHOTS.values(): expected.append_array(pair)
	_check(not sound.samples.has("coin"),"obsolete reward sound")
	for key in expected: _check(sound.samples.has(key),"missing "+key)
	var count := 0
	for key in sound.samples:
		var list: Array=sound.samples[key]
		_check(not list.is_empty(),key)
		for clip in list:
			count+=1
			_check(clip!=null and clip.get_length()>.04,key+" duration")
	print("BANK types=",sound.samples.size()," takes=",count)

func _tower_bank() -> void:
	var table: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/tower-sound.json"))
	var unique := {}
	var groups := 0
	for reel in table:
		for key in table[reel]:
			groups+=1
			var clips: Array=sound.samples.get(key,[])
			_check(clips.size()==3,"expected three takes for "+key)
			for clip: AudioStreamWAV in clips:
				_check(clip.mix_rate==44100 and not clip.stereo and clip.format==AudioStreamWAV.FORMAT_16_BITS,key)
				unique[clip.data]=true
			var previous := -1
			for i in 3:
				var heard := []
				for j in 3:
					var pick: int=sound._take(key,3)
					_check(pick!=previous and pick not in heard,key+" repeated take")
					heard.append(pick)
					previous=pick
	_check(unique.size()==groups*3,"duplicate or missing tower effects")
	print("TOWER BANK sounds=",groups," takes=",unique.size())

func _salvos(at: Vector2) -> void:
	# Two volleys compete for five starts. The sixth gun should get a turn.
	g.now+=2.
	var guns := [1,4,5,6,7,51]
	var before: Dictionary=sound.counts.duplicate()
	for i in 2:
		var old:=_total()
		for id in guns: g.events.append({"kind":"forgeLaunch","tower":id,"at":at})
		sound.dispatch()
		_check(_total()-old==sound.BURST,"elemental launches merged or over budget")
		g.now+=.35
	for id in guns:
		var key: String=sound.WEAPON.VOICES[id][0]
		_check(sound.counts.get(key,0)>before.get(key,0),"starved "+key)
	g.now+=2.
	before=sound.counts.duplicate()
	for id in guns: g.events.append({"kind":"forgeLaunch","tower":id,"at":at})
	for id in [63,64,65]: g.events.append({"kind":"forgeLaunch","tower":id,"at":at+Vector2.RIGHT*12})
	g.events.append({"kind":"rewardChosen"})
	sound.dispatch()
	for key in ["card","horn","kraken","wolf"]:
		_check(sound.counts.get(key,0)>before.get(key,0),"priority "+key)
	_check(sound.ambience.eclipse_left>0.0,"no eclipse contrast")
	g.now+=2.
	var count: int=sound.counts.get("rotary",0)
	for i in 5:
		g.events.append({"kind":"towerPhase","tower":26,"phase":"round","at":at})
		sound.dispatch()
		g.now+=.06
	_check(sound.counts.get("rotary",0)==count+5,"hot gun lost a round")
	var saved: int=sound.levels.effects
	sound.set_level("effects",0)
	g.events.append({"kind":"forgeLaunch","tower":65,"at":at})
	var old:=_total()
	sound.dispatch()
	sound.set_level("effects",saved)
	_check(_total()==old,"effects slider bypass")
	print("SALVOS Frontier 6 elemental releases, 3 mythic, 5 rapid shots")

func _creature_bank() -> void:
	var recordings := {}
	for family in CREATURES.values():
		for kind in REACTIONS:
			var key: String="mob_"+family+"_"+kind
			var clips: Array=sound.samples.get(key,[])
			_check(clips.size()==4,key+" needs four takes")
			for clip in clips:
				_check(clip is AudioStreamWAV and not clip.stereo,key+" spatial mono")
				if clip is AudioStreamWAV: recordings[clip.data]=true
			var previous := -1
			for batch in 4:
				var used := {}
				for i in clips.size():
					var take: int=sound._take(key,clips.size())
					_check(take>=0 and take<clips.size() and take!=previous and not used.has(take),key+" repeated take")
					used[take]=true
					previous=take
	_check(recordings.size()==156,"duplicate or missing creature recordings")
	print("CREATURE BANK families=",CREATURES.size()," reactions=",REACTIONS.size()," takes=",recordings.size())

func _burst(at: Vector2,step: int) -> void:
	var families:=CREATURES.values()
	for i in 300:
		var p := at+Vector2.RIGHT.rotated(i*.27)*float(3+i%15)
		g.events.append({"kind":"forgeLaunch" if i%2==0 else "forgeImpact",
			"at":p,"hits":1,"tower":1+(i+step)%sound.WEAPON.VOICES.size()})
		sound.actor_cue(REACTIONS[i%3],p,families[(i+step)%families.size()])

func _total() -> int:
	var result := 0
	for n in sound.counts.values(): result+=n
	return result

func _creature_routes(at: Vector2) -> void:
	for id in CREATURES:
		g.now+=2.0
		var foe := {"family":"orc","bestiary":id,"at":at}
		sound.actors.enemy("hurt",foe)
		sound.actors.event(foe.merged({"kind":"enemyRecoilLand"}))
		sound.actors.event(foe.merged({"kind":"foeDown"}))
		for kind in REACTIONS:
			var key: String="mob_"+CREATURES[id]+"_"+kind
			var cue: Array=sound._pending.get("mob_"+kind,{}).get("cue",[])
			_check(not cue.is_empty() and cue[0]==key and cue[1]==at,id+" "+kind)
		sound.dispatch()
	# Hero, falling rocks and the matriarch's slam keep their original sounds.
	for kind in ["hero","orcBoulderImpact","crewStoneImpact","boss"]:
		g.now+=2.0
		match kind:
			"hero": sound.actor_cue("land",at,"hero")
			"boss": sound.actors.boss_landed(Vector3(at.x,0,at.y),true)
			_: sound.actors.event({"kind":kind,"at":at})
		_check(sound._pending.size()==1 and sound._pending.has("land"),kind+" landing")
		sound.dispatch()

func _crowd(at: Vector2) -> void:
	var families:=CREATURES.values()
	g.now+=2.0
	for i in 300:
		var family: String="snake" if i==299 else families[i%families.size()]
		sound.actor_cue("hurt",at+Vector2.RIGHT*(3+(299-i)*.05),family)
	var nearest: Array=sound._pending.get("mob_hurt",{}).get("cue",[])
	_check(sound._pending.size()==1 and not nearest.is_empty() and nearest[0]=="mob_snake_hurt" and
		nearest[1].distance_to(at)<3.01,"nearest of 300 hurts")
	sound.dispatch()
	var hits := _total()
	sound.actor_cue("hurt",at,"insect")
	sound.actor_cue("attack",at+Vector2(80,0),"orc")
	sound.dispatch()
	_check(hits==_total(),"cooldown or distant source")
	sound.actor_cue("death",at,"snake")
	sound.dispatch()
	_check(_total()==hits+1,"hurt suppressed death")
	g.now+=.15
	sound.actor_cue("hurt",at,"snake")
	_check(sound._pending.is_empty(),"same family repeated before cooldown")
	sound.actor_cue("hurt",at,"insect")
	sound.dispatch()
	_check(_total()==hits+2,"another family blocked after shared cooldown")

func _limits(at: Vector2) -> void:
	sound.dispatch()
	_creature_routes(at)
	_crowd(at)
	var hits := _total()
	g.now+=2.0
	_burst(at,0)
	_check(sound._pending.size()==3 and sound._pending.has_all(["mob_hurt","mob_land","mob_death"]),"crowd reaction cap")
	g.events.append({"kind":"levelUp"})
	sound.dispatch()
	_check(_total()-hits==sound.BURST and sound.counts.has("level"),"launch cap and level priority")
	_check(sound.voices.size()==16 and sound.voices[3].node is AudioStreamPlayer3D,"fixed pool")
	for slot in sound.voices:
		if not slot.alert and slot.has("group"):
			_check(slot.node.max_db<=slot.node.volume_db+2.01,"near-camera loudness")
	var saved: int=sound.levels.nature
	sound.set_level("nature",0)
	sound._offer(["brush",at,1])
	_check(sound._pending.is_empty() and sound.ambience.layers[0].volume_db<=-80,"outdoor trim")
	sound.set_level("nature",saved)
	sound.actor_cue("death",at,"hero")
	hits=_total()
	sound.toggle()
	g.events.append({"kind":"rewardChosen"})
	sound.toggle()
	sound.dispatch()
	g._set_play_focus(false)
	sound.actor_cue("attack",at,"hero")
	sound.dispatch()
	_check(sound.ambience.silent,"focus lost")
	g._set_play_focus(true)
	sound.dispatch()
	_check(not sound.ambience.silent and hits==_total(),"stale events on resume")
	for element in sound.ENEMY_SHOTS:
		for kind in ["bestiaryLaunch","bestiaryImpact"]:
			var cue: Array=sound._cue({"kind":kind,"element":element,"hit":true,"at":at,"origin":at},false)
			_check(not cue.is_empty() and sound.samples.has(cue[0]),element)
	for power in sound.RALLIES:
		_check(sound.samples.has(sound._cue({"kind":"bossGrant","power":power,"origin":at},false)[0]),power)
	for impact in ["orcArrowImpact","hexImpact"]:
		var placed: Array=sound._cue({"kind":impact,"hit":true,"at":at},false)
		_check(placed[1]==at and sound.samples.has(placed[0]),impact)
	g.siege.phase="lose"
	sound.tick(.02)
	_check(sound.ambience.silent,"sound after loss")
	sound.set_focused(false)
	sound.set_focused(true)
	_check(sound.ambience.silent,"focus restored after loss")

func _mix(at: Vector2) -> void:
	var capture := AudioEffectCapture.new()
	capture.buffer_length=24.0
	var bus := AudioServer.get_bus_index(sound._bus)
	_check(bus>0 and AudioServer.get_bus_effect_count(bus)==2,"dynamics chain")
	AudioServer.add_bus_effect(bus,capture)
	var sounds := ["hero_step","hero_step","hero_attack","mob_orc_hurt","ballista_plain","bolt_hit",
		"catapult_plain","stone_hit","cannon_plain","shell_hit","frost","storm","venom","arcane",
		"build_stone","boost_damage","tree_fall","mob_metal_land","mob_snake_death"]
	var peak_active:=0
	var cue: int=-1
	var check_wave := false
	var t:=0.0
	var next:=.8
	var id:=0
	var last:=Time.get_ticks_usec()
	while t<12.0:
		await process_frame
		var now:=Time.get_ticks_usec()
		var dt:=minf(.1,(now-last)*.000001)
		last=now
		t+=dt
		g.now+=dt
		if t>3.0 and cue<0:
			cue=sound.music.index
			_check(sound.music.playing and sound.music.beat<.01,"calm theme")
			g.siege.phase="wave"
		if t>6.0 and not check_wave:
			check_wave=true
			_check(sound.music.index==cue and sound.music.get_playback_position()>4.5 and
				sound.music.beat>.45,"continuous music and combat rhythm")
			g.siege.phase="prep"
		if t>=next and t<11.15:
			if id<sounds.size():
				var offset:=Vector2.ZERO if id<4 else Vector2(5 if id%2 else -5,0)
				sound._offer([sounds[id],at+offset,3,1.0,-2.0])
				next+=.45
			else:
				_burst(at,id)
				if id%6==0: sound.actor_cue("hurt",at,"hero")
				next+=.065
			id+=1
		sound.tick(dt)
		var playing:=0
		for slot in sound.voices:
			if slot.node.playing: playing+=1
		peak_active=maxi(peak_active,playing)
	var frames:=capture.get_buffer(capture.get_frames_available())
	_check(sound.music.beat<.01 and sound.music.index==cue,"calm return")
	_check(capture.get_discarded_frames()==0 and frames.size()>AudioServer.get_mix_rate()*10,"capture underrun")
	var output:=AudioStreamWAV.new()
	output.mix_rate=roundi(AudioServer.get_mix_rate())
	output.format=AudioStreamWAV.FORMAT_16_BITS
	output.stereo=true
	var bytes:=PackedByteArray()
	bytes.resize(frames.size()*4)
	var peak:=0.0
	var difference:=0.0
	var energy:=0.0
	for i in frames.size():
		var pair:=frames[i]
		peak=maxf(peak,maxf(absf(pair.x),absf(pair.y)))
		energy+=pair.length_squared()
		difference+=absf(pair.x-pair.y)
		bytes.encode_s16(i*4,roundi(clampf(pair.x,-1,1)*32767))
		bytes.encode_s16(i*4+2,roundi(clampf(pair.y,-1,1)*32767))
	_check(peak>.03 and peak<.99 and difference>2.0 and peak_active>=5,"stereo and peak headroom")
	print("STEREO frames=",frames.size()," peak dB=",linear_to_db(peak)," RMS dB=",
		linear_to_db(sqrt(energy/maxi(2,2*frames.size())))," active=",peak_active," bursts=",id-sounds.size())
	output.data=bytes
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not dir.is_empty(): _check(output.save_to_wav(dir.path_join("mix.wav"))==OK,"file write")

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	var buses:=AudioServer.bus_count
	fort._open_live()
	g=fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	g._update_view(.016,true)
	sound=g.siege_audio
	var saved: Dictionary=sound.levels.duplicate()
	for group in saved: sound.set_level(group,80 if group=="music" else 100)
	_bank()
	_creature_bank()
	_tower_bank()
	if OS.get_cmdline_user_args().has("--mix-audio"): await _mix(g.position_xz)
	_limits(g.position_xz)
	_salvos(g.position_xz)
	for group in saved: sound.set_level(group,saved[group])
	fort._leave_live()
	await process_frame
	_check(buses==AudioServer.bus_count,"bus leaked after leaving")
	await fort.menu.stop_music_for_exit()
	print("FRONTIER SOUND failures=",failures)
	quit(0 if failures==0 else 1)
