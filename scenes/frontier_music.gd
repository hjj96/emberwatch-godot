extends AudioStreamPlayer
## Each air and its optional rhythm are parts of one sample-locked stream.
## Nothing in this player consumes game randomness or changes the wave clock.
const PIECES := ["lantern","ferry","bramble","watch"]
const ROOT := "res://assets/frontier_music/"
const BASE_DB := -21.0
const WAVE_BEAT := .49
var mixer: Node3D
var tracks: Array[AudioStreamSynchronized] = []
var bag: Array[int] = []
var index := -1
var rest := .3
var beat := 0.0
var duck := 0.0
var gain_db := -6.0
var _rng := RandomNumberGenerator.new()
static var _last := -1

func setup(audio: Node3D) -> void:
	mixer = audio
	_rng.randomize()
	for piece in PIECES:
		var pair := AudioStreamSynchronized.new()
		pair.stream_count = 2
		pair.set_sync_stream(0,load(ROOT+piece+".ogg"))
		pair.set_sync_stream(1,load(ROOT+piece+"beat.ogg"))
		pair.set_sync_stream_volume(1,-80.0)
		tracks.append(pair)
	finished.connect(_rest)
	if mixer._audible: bus = mixer._bus
	set_process(mixer._audible)

func _take() -> int:
	if bag.is_empty():
		for n in PIECES.size(): bag.append(n)
	var pick := _rng.randi_range(0,bag.size()-1)
	if bag.size()>1 and bag[pick]==_last: pick=(pick+1)%bag.size()
	_last=bag.pop_at(pick)
	return _last

func _rest() -> void:
	# Leave room for the camp, especially between assaults.
	rest = _rng.randf_range(3.0,7.0) if mixer.g.siege.phase=="wave" else _rng.randf_range(6.0,14.0)

func refresh() -> void:
	volume_db=BASE_DB+mixer.group_gain("music")+gain_db
	stream_paused=mixer.muted or not mixer._focused or mixer.levels.music==0

func _process(dt: float) -> void:
	if mixer.muted or not mixer._focused or mixer.levels.music==0: return
	var phase: String=mixer.g.siege.phase
	var ended := phase=="lose"
	var combat := phase=="wave" and not get_tree().paused
	if not playing:
		if ended or get_tree().paused: return
		rest-=dt
		if rest>0: return
		index=_take()
		stream=tracks[index]
		gain_db=-4.5
		beat=0.0
		tracks[index].set_sync_stream_volume(1,-80.0)
		refresh()
		play()
	duck=maxf(0.0,duck-dt)
	var target := -2.0 if combat else 0.0
	if duck>0: target-=4.2
	if get_tree().paused: target-=7.0
	if ended: target=-72.0
	gain_db=lerpf(gain_db,target,1.0-exp(-dt*(1.9 if ended else 12.0 if gain_db>target else 1.65)))
	volume_db=BASE_DB+mixer.group_gain("music")+gain_db
	var pulse := WAVE_BEAT if combat else 0.0
	beat=lerpf(beat,pulse,1.0-exp(-dt*1.35))
	tracks[index].set_sync_stream_volume(1,linear_to_db(maxf(.0001,beat)))
	if ended and gain_db< -65.0: stop()
