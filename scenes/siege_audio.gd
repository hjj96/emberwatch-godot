extends Node3D
## Short effects from the original web version. No allocations of players mid-wave.
const NAMES := ["waveOpen","waveWind","wallBreak","wallRepair","thunderOn","runeSeat","runeArc","axeContact","woodCut","stoneChip","coinCatch","torsion","lever","stoneSettle","emberKick","emberScatter","socketLatch","siegeBreath","siegeHeld"]
const GAP := {"waveOpen":.90,"waveWind":1.1,"wallBreak":.33,"wallRepair":.20,"axeContact":.09,"heroContact":.13,"torsion":.12,"emberKick":.20,"emberScatter":.20,"stoneSettle":.18,"coinCatch":.16}
var g: Node3D
var samples: Dictionary={}
var voices: Array[Dictionary]=[]
var last_at: Dictionary={}
var counts: Dictionary={}
var cursor := 0
static var muted_for_run := false
var muted := false
var ambience: Node

func setup(live: Node3D) -> void:
	g=live
	muted=muted_for_run
	for key in NAMES:
		var stream:=load("res://assets/siege_audio/%s.wav"%key) as AudioStream
		if stream: samples[key]=stream
	if g.journey:
		samples["watchHorn"]=_watch_horn()
	for index in 8:
		var node: Node
		if index<2:
			node=AudioStreamPlayer.new()
		else:
			var spot:=AudioStreamPlayer3D.new()
			spot.unit_size=8.0
			spot.max_distance=42.0
			spot.panning_strength=.72
			node=spot
		add_child(node)
		voices.append({"node":node,"until":-1.0,"priority":0,"alert":index<2})

	ambience=preload("res://scenes/siege_ambience.gd").new()
	add_child(ambience)
	ambience.setup(g,muted)

# A rising fifth on a low horn. Generate the mono sample once at load,
# then route both warnings through the usual mute, focus and voice logic.
static func _watch_horn() -> AudioStreamWAV:
	var horn:=AudioStreamWAV.new()
	horn.format=AudioStreamWAV.FORMAT_16_BITS
	horn.mix_rate=22050
	var frames:=int(horn.mix_rate*1.35)
	var data:=PackedByteArray()
	data.resize(frames*2)
	var angle:=0.0
	for i in frames:
		var t:=float(i)/horn.mix_rate
		var pitch:=lerpf(116.54,174.61,smoothstep(.33,.42,t))
		angle+=TAU*(pitch+sin(t*30.0)*.95)/horn.mix_rate
		var tone:=sin(angle)+.48*sin(2*angle)+.25*sin(3*angle)+.1*sin(4*angle)
		var gain:=smoothstep(0,.07,t)*(1.0-smoothstep(.74,1.35,t))
		data.encode_s16(i*2,roundi(tone*gain*13100.0))
	horn.data=data
	return horn

func tick(dt: float) -> void:
	ambience.tick(dt)
	dispatch()

func set_focused(value: bool) -> void:
	ambience.set_silenced(not value or muted)
	for slot in voices:
		slot.node.stream_paused=not value

func toggle() -> void:
	muted=not muted
	muted_for_run=muted
	ambience.set_silenced(muted or not g.play_focused)
	if muted:
		cursor=g.events.size()
		for slot in voices:
			slot.node.stop()
			slot.until=-1.0
	else: cursor=g.events.size()
	g._say("Звуки выключены · F5" if muted else "Звуки включены · F5")

func _rigat(id: String) -> Vector2:
	var row: Dictionary=g.build.records.get(id,{})
	return g.position_xz if row.is_empty() else Vector2(row.x,row.z)

func _cue(ev: Dictionary, wave_open: bool) -> Array:
	match ev.kind:
		"waveOpen": return ["waveOpen",null,5]
		"flankWarning":
			if g.journey: return ["watchHorn",null,6]
		"hearthAlarm": return ["watchHorn",null,7,1.25,1.5]
		"portalOpen":
			if not wave_open: return ["waveWind",null,4]
		"waveCleared": return ["siegeBreath",null,6]
		"fortTestResult":
			return ["siegeHeld" if ev.result=="victory" else "wallBreak",null,6]
		"breach": return ["wallBreak",null,5]
		"rebuildBreach","repaired": return ["wallRepair",_rigat(ev.id),2]
		"reloaded": return ["socketLatch",_rigat(ev.target),2]
		"shoot": return ["torsion",_rigat(ev.source),1]
		"artilleryLaunch": return ["emberKick" if ev.item=="cannon" else "lever",_rigat(ev.source),3]
		"artilleryImpact": return ["emberScatter" if ev.item=="cannon" else "stoneSettle",ev.get("at",_rigat(ev.source)),3]
		"axeHit":
			var contact: Vector2=ev.get("at",g.position_xz)
			match StringName(ev.get("style","")):
				&"overhead": return ["axeContact",contact,2,.81,1.8]
				&"rising": return ["axeContact",contact,2,1.13,0.0]
				_: return ["axeContact",contact,2,.99,0.0]
		"heroContact":
			var hit: Vector3=ev.at
			var contact:=Vector2(hit.x,hit.z)
			match ev.style:
				&"overhead": return ["heroContact",contact,4,.72,2.1,hit.y]
				&"rising": return ["heroContact",contact,4,1.03,.4,hit.y]
				_: return ["heroContact",contact,4,.87,1.0,hit.y]
		"localVikingHit": return ["axeContact",g.crew.at,2]
		"runeLaunch","runeTurn": return ["runeArc",ev.at,2]
		"runeCatch": return ["runeSeat",ev.at,3]
		"thunderBegin": return ["thunderOn",null,6]
		"harvest":
			var row: Dictionary=g.resources.get(ev.target,{})
			if not row.is_empty(): return ["woodCut" if row.type=="tree" else "stoneChip",Vector2(row.x,row.z),2]
		"coinPickup": return ["coinCatch",g.position_xz,2]
	return []

func dispatch() -> void:
	if g.events.size()<cursor: cursor=0
	if g.events.size()==cursor: return
	var first:=cursor
	cursor=g.events.size()
	if muted: return
	var intro:=false
	for i in range(first,cursor):
		if g.events[i].kind=="waveOpen": intro=true
	var candidates:Array=[]
	for i in range(first,cursor):
		var cue:=_cue(g.events[i],intro)
		if not cue.is_empty(): candidates.append(cue)
	candidates.sort_custom(func(a,b): return a[2]>b[2])
	var played:=0
	for cue in candidates:
		if _play(cue): played+=1
		if played>=4: break

func _play(cue: Array) -> bool:
	var key: String=cue[0]
	var place: Variant=cue[1]
	var priority: int=cue[2]
	# Reuse the stock thud but keep its cooldown distinct from harvesting.
	var sample_key: String="woodCut" if key=="heroContact" else key
	if not samples.has(sample_key) or g.now-float(last_at.get(key,-50.0))<float(GAP.get(key,.11)): return false
	if place!=null and Vector2(place).distance_squared_to(g.position_xz)>38.0*38.0:
		if not g.crew.local_player or Vector2(place).distance_squared_to(g.crew.at)>38.0*38.0: return false
	var choice: Dictionary={}
	for slot in voices:
		if bool(slot.alert)!=(place==null): continue
		if g.now>=slot.until:
			choice=slot
			break
		if priority>int(slot.priority) and (choice.is_empty() or int(slot.priority)<int(choice.priority)):
			choice=slot
	if choice.is_empty(): return false
	var node=choice.node
	var stream: AudioStream=samples[sample_key]
	node.stream=stream
	var pitch: float=float(cue[3]) if cue.size()>3 else 1.0
	var gain: float=float(cue[4]) if cue.size()>4 else 0.0
	node.pitch_scale=pitch
	node.volume_db=(-5.0 if place==null else -7.5)+gain
	if place!=null:
		var height: float=float(cue[5]) if cue.size()>5 else g.ground(place)+.72
		node.position=Vector3(place.x,height,place.y)
	if DisplayServer.get_name()!="headless": node.play()
	choice.until=g.now+stream.get_length()/pitch
	choice.priority=priority
	last_at[key]=g.now
	counts[key]=int(counts.get(key,0))+1
	return true
