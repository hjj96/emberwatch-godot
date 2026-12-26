extends Node
## Stable air bed, positional hearth and water, and sparse local accents.
const KEYS := ["wind","embers","creek"]
const TAU_SECONDS := [.34,.27,.29]
var g: Node3D
var layers: Array[Node]=[]
var gains := Vector3.ZERO
var silent := false
var eclipse_left := 0.0
var _rng := RandomNumberGenerator.new()
var _pops := .45
var _brush := 1.45
var _bird := 4.1
var _clock := 0.0
var _creek := Vector2(38,60)

func setup(live: Node3D, muted: bool) -> void:
	g=live
	_rng.randomize()
	for key in KEYS:
		var player: Node
		if key=="wind":
			player=AudioStreamPlayer.new()
		else:
			var spot:=AudioStreamPlayer3D.new()
			spot.unit_size=10
			spot.max_distance=34
			spot.panning_strength=.72
			spot.max_db=0
			player=spot
			if key=="embers":
				var camp: Dictionary=g.data.meta.camp
				spot.position=Vector3(camp.x,g.ground(Vector2(camp.x,camp.z))+.62,camp.z)
		var stream:=load("res://assets/frontier_audio/%s.wav"%key) as AudioStreamWAV
		stream=stream.duplicate() as AudioStreamWAV
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin=0
		stream.loop_end=roundi(stream.get_length()*stream.mix_rate)
		player.stream=stream
		player.volume_db=-80.0
		add_child(player)
		layers.append(player)
		if DisplayServer.get_name()!="headless" or OS.get_cmdline_user_args().has("--mix-audio"):
			player.play(_rng.randf_range(0.0,stream.get_length()*.9))
	set_silenced(muted or not g.play_focused)

func set_silenced(value: bool) -> void:
	value=value or g.siege.phase=="lose"
	silent=value
	if value: gains=Vector3.ZERO
	for player in layers:
		if value: player.volume_db=-80.0
		player.stream_paused=value or get_tree().paused

func _ease(from: float,to: float,val: float) -> float:
	var t:=clampf((val-from)/(to-from),0.0,1.0)
	return t*t*(3.0-2.0*t)

func creek_presence(at: Vector2) -> float:
	if g.map_id!="frontier" or at.x<18.0 or at.x>59.0 or at.y<43.0 or at.y>94.0: return 0.0
	var distance:=99.0
	for dz in [-5.0,-2.0,0.0,2.0,5.0]:
		var z:=clampf(at.y+float(dz),55.0,83.0)
		var t:=z-60.0
		var center:=38.0-.43*t+1.50*sin(t*.135)+1.55*sin(t*.054)
		var width:=(2.12+.38*cos(t*.111)+.73*exp(-pow(z-69.0,2.0)/73.0))*minf(_ease(52.6,59.0,z),1.0-_ease(77.0,85.0,z))
		var gap:=Vector2(maxf(0.0,absf(at.x-center)-width*.78),at.y-z).length()
		if gap<distance:
			distance=gap
			_creek=Vector2(center,z)
	return pow(clampf(1.0-distance/13.0,0.0,1.0),2.25)*(1.0 if absf(at.x-38.0)<4.65 and absf(at.y-60.0)<1.55 else .82)

func target_mix() -> Vector3:
	var raid: Node3D=g.siege
	if silent or raid.phase not in ["prep","wave"]: return Vector3.ZERO
	var wave: bool=raid.phase=="wave"
	var camp: Dictionary=g.data.meta.camp
	var fire_distance: float=g.position_xz.distance_to(Vector2(camp.x,camp.z))
	var fire_ratio:=clampf(float(raid.fire)/maxf(1.0,float(raid.campaign.maxFire)),0.0,1.0)
	var warning:=0.0
	if wave and not raid.opening.queue.is_empty() and raid.elapsed<6.6:
		var index:=int(raid.opening.queue[0].portal)
		if raid.active_portals.has(index):
			var portal: Dictionary=g.data.meta.portals[index]
			var p:=Vector2(portal.x,portal.z)
			warning=(1.0-_ease(3.7,6.6,raid.elapsed))*_ease(2.0,18.0,p.length()-p.distance_to(g.position_xz))
	var age: float=g.now-float(raid.last_clear.get("at",-100.0))
	var breath:=not wave and age>=0.0 and age<3.2
	var return_wind:=.14+.86*pow(clampf((age-.47)/2.30,0.0,1.0),1.35) if breath else 1.0
	var hearth:=1.0+.25*(1.0-clampf(age/3.2,0.0,1.0)) if breath else 1.0
	var creek:=creek_presence(g.position_xz)
	var wind:=(.017 if wave else .025)*(1.0+.27*clampf(fire_distance/32.0,0.0,1.0))*(1.0-.61*warning)*return_wind*(1.0-.33*creek)
	var embers:=.105*fire_ratio*pow(1.0-clampf(fire_distance/18.0,0.0,1.0),1.35)*hearth
	return Vector3(wind,embers,.144*creek*(.58 if wave else 1.0) if creek>.002 else 0.0)

func _accents(dt: float, near_fire: bool) -> void:
	_pops-=dt
	_brush-=dt
	_bird-=dt
	if _pops<=0:
		_pops=_rng.randf_range(1.4,4.2)
		if near_fire:
			var camp: Dictionary=g.data.meta.camp
			g.siege_audio._offer(["ember_pop",Vector2(camp.x,camp.z),1,_rng.randf_range(.74,1.16),-18.0,.62])
	if _brush<=0 or _bird<=0:
		var bird := _bird<=0
		if bird: _bird=_rng.randf_range(14.0,32.0)
		else: _brush=_rng.randf_range(2.4,6.1)
		if g.siege.enemies.size()>32: return
		var at: Vector2=g.position_xz+Vector2.RIGHT.rotated(_rng.randf_range(0.0,TAU))*_rng.randf_range(6.5,11.0)
		g.siege_audio._offer(["finch" if bird else "brush",at,1,_rng.randf_range(.78,1.12),-19.0 if bird else -16.5,g.ground(at)+3.6])

func tick(dt: float) -> void:
	if silent: return
	if g.siege.phase=="lose":
		set_silenced(true)
		return
	_clock+=dt
	var target:=target_mix()
	if eclipse_left>0.0:
		eclipse_left=maxf(0.0,eclipse_left-dt)
		target*=1.0-.65*_ease(0.0,.38,eclipse_left)
	if target!=Vector3.ZERO: _accents(dt,target.y>.008)
	target.x*=1.0+.17*sin(_clock*.73)+.08*sin(_clock*1.12)
	target.y*=1.0+.14*sin(_clock*3.71)
	if target.z>0.0:
		var at:=Vector3(_creek.x,g.ground(_creek)+.20,_creek.y)
		layers[2].position=at if gains.z<.0002 else layers[2].position.lerp(at,1.0-exp(-dt*5.0))
	for i in layers.size():
		gains[i]=lerpf(gains[i],target[i],1.0-exp(-dt/float(TAU_SECONDS[i])))
	update_volume()

func update_volume() -> void:
	var trim: float=g.siege_audio.group_gain("nature")
	for i in layers.size():
		layers[i].volume_db=trim+linear_to_db(maxf(.0001,gains[i]))
		if i>0: layers[i].max_db=layers[i].volume_db+2.0
