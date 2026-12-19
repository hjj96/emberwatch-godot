extends Node
## Original v430 wind, hearth and Frontier water, separate from transient voices.
const KEYS := ["wind","embers","creek"]
const TAU_SECONDS := [.34,.27,.29]
var g: Node3D
var layers: Array[AudioStreamPlayer]=[]
var gains := Vector3.ZERO
var silent := false

func setup(live: Node3D, muted: bool) -> void:
	g=live
	for key in KEYS:
		var player:=AudioStreamPlayer.new()
		var stream:=load("res://assets/siege_ambience/%s.wav"%key) as AudioStreamWAV
		stream=stream.duplicate() as AudioStreamWAV
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin=0
		stream.loop_end=roundi(stream.get_length()*stream.mix_rate)
		player.stream=stream
		player.volume_db=-80.0
		add_child(player)
		layers.append(player)
		if DisplayServer.get_name()!="headless": player.play()
	set_silenced(muted or not g.play_focused)

func set_silenced(value: bool) -> void:
	silent=value
	if value: gains=Vector3.ZERO
	for player in layers:
		if value: player.volume_db=-80.0
		player.stream_paused=value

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
		distance=minf(distance,Vector2(maxf(0.0,absf(at.x-center)-width*.78),at.y-z).length())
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
	var wind:=(.010 if wave else .015)*(1.0+.27*clampf(fire_distance/32.0,0.0,1.0))*(1.0-.61*warning)*return_wind*(1.0-.33*creek)
	var embers:=.027*fire_ratio*pow(1.0-clampf(fire_distance/18.0,0.0,1.0),2.0)*hearth
	return Vector3(wind,embers,.079*creek*(.46 if wave else 1.0) if creek>.002 else 0.0)

func tick(dt: float) -> void:
	if silent: return
	var target:=target_mix()
	for i in layers.size():
		gains[i]=lerpf(gains[i],target[i],1.0-exp(-dt/float(TAU_SECONDS[i])))
		layers[i].volume_db=linear_to_db(maxf(.0001,gains[i]))
