extends "res://tests/verify_mob_combat.gd"
## Follow boot pivots and the spider's lower legs in world space. On every
## step at least half the feet should stay planted, including during a turn.
const DT := 1.0/60
const TYPES := ["runner","orc","champion","mage","bone","guardian","brute"]

func _exercise(kind: String) -> void:
	var unit:={"type":"runner" if kind in ["bone","mage"] else kind,"bone":kind=="bone","mage":kind=="mage","lab_tag":1}
	var foe:=_spawn(unit,Vector2(0,-26))
	var model: Node3D=foe.node
	var feet: Array[Node3D]=[]
	if kind=="guardian":
		model.player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for side in ["L","R"]: feet.append(model.actor.find_child("Boot_"+side,true,false))
	elif kind=="brute":
		for i in 8: feet.append(foe.parts["Leg%d"%i][0])
	else:
		for side in ["L","R"]: feet.append(foe.parts["Foot"+side][0])
	model.rotation.y=0.0 if kind=="guardian" else PI
	var last:=PackedVector3Array()
	last.resize(feet.size())
	var samples:=[]
	for speed: float in [1.32,.36,0.0,1.52]:
		var drift:=0.0
		var highest:=0.0
		var travel:=0.0
		for frame in 100:
			raid.elapsed+=DT
			var heading:=Vector2.DOWN.rotated(.016*frame if speed>1.5 else 0.0)
			foe.at+=heading*speed*DT
			raid._pose(foe,heading,speed*DT,DT)
			if kind=="guardian": model.player.advance(DT)
			var slides: Array[float]=[]
			for i in feet.size():
				var point:=feet[i].global_position
				if kind=="brute":
					point=feet[i].to_global(Vector3(signf(feet[i].position.x)*.69,-.46,0))
				var shift:=point-last[i]
				slides.append(Vector2(shift.x,shift.z).length())
				last[i]=point
				if frame>=60: highest=maxf(highest,shift.length())
			if frame>=24:
				slides.sort()
				drift+=slides[feet.size()/2-1]
				travel+=speed*DT
		var label:="%s speed %.2f drift %.4f" % [kind,speed,drift]
		_check(drift<.003+travel*.10,label+" planted feet slide")
		if speed==0: _check(highest<.003,label+" still stepping at rest")
		elif speed>1: _check(highest>speed*DT*1.25,label+" no swinging feet")
		samples.append(snappedf(drift,.001))
	print("FOOTING ",kind," support drift m ",samples)

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	_open()
	raid.begin()
	g.arcade_horde.auto_spawn=false
	g.position_xz=Vector2(12,5)
	for kind in TYPES: _exercise(kind)
	_clear_actors()
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("LEGACY FOOTING errors=",errors.size())
	quit(0 if errors.is_empty() else 1)
