extends SceneTree
## Add --audio-driver Dummy --max-fps 60 before --script and -- --mix-audio
## after it to record the actual Frontier bus (no microphone / OS mixer).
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
		"coin","card","level","fuse","boost_damage","boost_rate","boost_range","axeContact",
		"heroContact","chitter","carapace"])
	for row in sound.WEAPON.VOICES.values():
		expected.append_array(row.slice(0,2))
		if row.size()>4: expected.append(row[4])
	for pair in sound.ENEMY_SHOTS.values(): expected.append_array(pair)
	for key in expected: _check(sound.samples.has(key),"missing "+key)
	var count := 0
	for key in sound.samples:
		var list: Array=sound.samples[key]
		_check(not list.is_empty(),key)
		for clip in list:
			count+=1
			_check(clip!=null and clip.get_length()>.04,key+" duration")
	print("BANK types=",sound.samples.size()," takes=",count)

func _burst(at: Vector2,step: int) -> void:
	for i in 300:
		var p := at+Vector2.RIGHT.rotated(i*.27)*float(3+i%15)
		g.events.append({"kind":"forgeLaunch" if i%2==0 else "forgeImpact",
			"at":p,"hits":1,"tower":1+(i+step)%65})
		sound.actor_cue("hurt",p,"orc")

func _total() -> int:
	var result := 0
	for n in sound.counts.values(): result+=n
	return result

func _limits(at: Vector2) -> void:
	sound.dispatch()
	g.now+=2.0
	for i in 300:
		sound.actor_cue("hurt",at+Vector2.RIGHT*(3+(299-i)%14),"orc")
	_check(sound._pending.size()==1,"coalesce hurt")
	_check(sound._pending.foe_hurt.cue[1].distance_to(at)<3.1,"nearest sound")
	sound.dispatch()
	var hits := _total()
	sound.actor_cue("hurt",at,"orc")
	sound.actor_cue("attack",at+Vector2(80,0),"orc")
	sound.dispatch()
	_check(hits==_total(),"cooldown or distant source")
	g.now+=2.0
	_burst(at,0)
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
	var timbres: Dictionary={"19-hornet":"carapace","55-grinder":"collapse_stone",
		"56-ballista":"collapse_wood","25-wraith":"swarm","52-slime":"acid_hit"}
	for species in timbres:
		g.now+=2.0
		sound.actors.event({"kind":"foeDown","bestiary":species,"family":"orc","at":at})
		_check(sound._pending.has(timbres[species]),species+" death")
		sound.dispatch()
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
	var sounds := ["hero_step","hero_step","hero_attack","foe_hurt","ballista","bolt_hit",
		"catapult","stone_hit","cannon","shell_hit","frost","storm","venom","arcane",
		"build_stone","boost_damage","tree_fall","foe_death"]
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
	if OS.get_cmdline_user_args().has("--mix-audio"): await _mix(g.position_xz)
	_limits(g.position_xz)
	for group in saved: sound.set_level(group,saved[group])
	fort._leave_live()
	await process_frame
	_check(buses==AudioServer.bus_count,"bus leaked after leaving")
	await fort.menu.stop_music_for_exit()
	print("FRONTIER SOUND failures=",failures)
	quit(0 if failures==0 else 1)
