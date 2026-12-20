extends Node3D
## Journey arrivals use the existing camp rigs. Only the two sentries enter
## the combat roster. The smith and villagers never reserve build locations.
const CAST := preload("res://assets/garrison-v430.glb")
const AllyPose = preload("res://scenes/ally_performance.gd")
const VILLAGERS := ["bruna","oskar","harth","sigrun"]
var g: Node3D
var post := -1
var sentries: Array[Dictionary] = []
var residents: Array[Dictionary] = []
var last_dawn := 0

func setup(live: Node3D) -> void:
	g=live

func dawn(number: int) -> void:
	if number<=last_dawn or number>3: return
	last_dawn=number
	var models: Node3D=CAST.instantiate()
	match number:
		1:
			var bench: Dictionary=g.data.meta.workbench
			var workbench:=Vector2(bench.x,bench.z)
			_resident(models,"ulf",workbench+Vector2(-1.75,-.4),workbench,true)
		2:
			# Wait on the same side of camp as the two possible posts.
			for i in 2:
				var id: String=["roald","sigrun"][i]
				var art: Node3D=models.find_child("Watch_"+id,true,false).duplicate(0)
				var at:=Vector2(-2.8,-1) if i==0 else Vector2(-1.1,-2.8)
				var route: Array[Vector2]=[at,at+at.normalized()*.65,at]
				var row: Dictionary=g.garrison.add_guard(art,id,"Дозорный","axe",at,route)
				_shield(row.parts.HandL[0])
				sentries.append(row)
		3:
			for i in VILLAGERS.size():
				var seat:=Vector2.RIGHT.rotated(-2.9+float(i)*.88)*3.1
				_resident(models,VILLAGERS[i],seat,Vector2.ZERO,false)
	models.free()
	g.events.append({"kind":"clanReturn","night":number,"members":sentries.size()+residents.size()})

func assign_post(index: int) -> void:
	if index not in [0,1] or index==post or sentries.size()!=2: return
	post=index
	var gate: Dictionary=g.data.meta.portals[index]
	var axis:=Vector2(gate.x,gate.z).normalized()
	for i in 2:
		var row: Dictionary=sentries[i]
		var side:=axis.orthogonal()*(1.0 if i==index else -1.0)
		var center:=axis*5.6+side*1.35
		var point: Vector2=g.garrison._clear_spawn(center,axis*4.5)
		var patrol: Array[Vector2]=[point,point+axis*1.45,point+side*.85,point-axis*1.15]
		row.sentry=true
		row.post=point
		row.route=patrol
		row.index=0
		row.watch=0.0
		row.wait=0.0
		row.curve=Vector2.INF
		row.target={}
		row.swing={}
		row.march=g.crew._route(row.at,point,20.0)
	g.events.append({"kind":"clanPost","portal":index})

func _shield(hand: Node3D) -> void:
	# Round shields let the player pick the two reinforcements out of the
	# other axe fighters even when the post is crowded.
	var shield:=Node3D.new()
	hand.add_child(shield)
	shield.position=Vector3(.1,.05,.32)
	shield.rotation=Vector3(PI*.5,.55,0)
	for layer in [[.48,.0,"#dfac68"],[.42,.05,"#397579"],[.13,.1,"#e8c175"]]:
		var part:=MeshInstance3D.new()
		var disc:=CylinderMesh.new()
		disc.top_radius=layer[0]
		disc.bottom_radius=layer[0]
		disc.height=.09
		disc.radial_segments=12
		part.mesh=disc
		var paint:=StandardMaterial3D.new()
		paint.albedo_color=Color(layer[2])
		part.material_override=paint
		shield.add_child(part)
		part.position.y=layer[1]

func _resident(models: Node3D,source: String,goal: Vector2,focus: Vector2,smith: bool) -> void:
	var model: Node3D=models.find_child("Watch_"+source,true,false).duplicate(0)
	add_child(model)
	if smith:
		var label:=Label3D.new()
		label.text="Кузнец"
		label.position.y=2.3
		label.font_size=42
		label.outline_size=8
		label.pixel_size=.007
		label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate=Color("#ffe3a2")
		model.add_child(label)
	else:
		# The palm holds either the axe or an unnamed hammer mesh.
		var palm: Node3D=model.find_child("PalmR*",true,false)
		if palm: palm.hide()
	var parts: Dictionary={}
	for key in ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]:
		var joint: Node3D=model.find_child(key+"*",true,false)
		if joint: parts[key]=[joint,joint.position,joint.rotation]
	var rig:=AllyPose.new()
	rig.setup(model,parts,57+residents.size()*17,{},smith)
	var seat: Vector2=g.garrison._clear_spawn(goal,focus)
	var outside:=seat+focus.direction_to(seat)*(1.55 if smith else 1.15)
	var at: Vector2=g.garrison._clear_spawn(outside,seat)
	if not g.crew._clear(at,seat): at=seat
	var person: Dictionary={"node":model,"at":at,"seat":seat,"focus":focus,"smith":smith,"anim":rig,
		"arrival":g.now+.23*residents.size(),"pace":1.12+.09*residents.size()}
	residents.append(person)
	_animate(person,0.0)

func tick(dt: float) -> void:
	for person in residents: _animate(person,dt)

func _animate(person: Dictionary,dt: float) -> void:
	var age: float=g.now-person.arrival
	var model: Node3D=person.node
	var at: Vector2=person.at
	var rig: AllyPose=person.anim
	var goal: Vector2=person.seat
	if age>0.0 and at!=goal:
		var step:=at.move_toward(goal,person.pace*dt)
		if g._blocked(at,step,0.0): person.seat=at
		else: at=step
		person.at=at
	model.position=Vector3(at.x,g.ground(at),at.y)
	model.visible=at.distance_squared_to(g.position_xz)<34.0*34.0
	if not model.visible:
		rig.invalidate()
		return
	var face:=at.direction_to(person.focus)
	var gaze:=at.direction_to(g.position_xz) if at.distance_squared_to(g.position_xz)<12 else face
	rig.update(g,at,face,gaze,dt)
	if age<1.6 or not rig.joints.has("HandR"): return
	# Staggered greetings at the fire. The smith keeps working at the bench.
	var hand: Node3D=rig.joints.HandR[0]
	if person.smith:
		var beat:=fmod(age,2.4)
		var lift:=smoothstep(.0,.68,beat)*(1.0-smoothstep(.68,.87,beat))
		hand.position.y+=lift*.48
		hand.rotation.x+=lift*.84
		hand.position.z+=(1.0-lift)*.26
	elif age<5.0:
		var greeting:=smoothstep(1.6,2.15,age)*(1.0-smoothstep(4.4,5.0,age))
		hand.position.y+=greeting*(1.03+.09*sin(age*7))
		hand.position.x+=greeting*.27*sin(age*6)
