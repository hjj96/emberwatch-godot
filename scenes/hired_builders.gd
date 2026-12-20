extends Node3D
## Camp recruits carry actual reserved inventory from storage to a build.
const CAP := 3
const COST := 8
const REACH := 4.4
const SPEED := 4.1
const FOOT := .27
const AllyPose = preload("res://scenes/ally_performance.gd")
const NAMES := ["Эйнар", "Торвальд", "Бьёрн"]
const KEYS := ["wood", "stone", "shard"]
var g: Node3D
var camp: Vector2
var stash: Vector2
var team: Array[Dictionary] = []

func setup(live: Node3D) -> void:
	g=live
	camp=Vector2(g.data.meta.camp.x,g.data.meta.camp.z)
	stash=Vector2(g.data.meta.chest.x,g.data.meta.chest.z)

func in_range() -> bool:
	return g.position_xz.distance_to(camp)<=REACH

func hint() -> String:
	if not in_range() or g.siege.phase!="prep": return ""
	if g.journey and g.siege.wave==1 and not team.is_empty() and g.progress.coins<COST: return ""
	if team.size()>=CAP: return "Строители: %d/%d"%[team.size(),CAP]
	if g.creator: return "K · Нанять викинга бесплатно (%d/%d)"%[team.size(),CAP]
	return "K · Первый строитель бесплатно" if team.is_empty() else "K · Нанять викинга: %d монет (%d/%d)"%[COST,team.size(),CAP]

func hire() -> bool:
	if not in_range() or g.siege.phase!="prep" or g.hp<=0: return false
	if team.size()>=CAP:
		g._say("Все три строителя уже в отряде")
		return false
	var price:=0 if team.is_empty() or g.creator else COST
	if int(g.progress.coins)<price:
		g._say("Нужно %d монет. Защити костёр до рассвета."%COST if g.journey else "Нужно %d монет. Монеты дают за врагов."%COST)
		return false
	var spawn:=_clear_spot(camp,team.size(),2.3)
	if spawn==Vector2.INF:
		g._say("Освободи проход у костра")
		return false
	var model: Node3D=g.companion.duplicate(0)
	add_child(model)
	model.name="HiredViking_%d"%team.size()
	var parts: Dictionary={}
	for key in ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]:
		var joint: Node3D=model.find_child(key+"*",true,false)
		var original: Node3D=g.companion.find_child(key+"*",true,false)
		if joint and original and g.crew.parts.has(key):
			parts[key]=[joint,g.crew.parts[key][1],g.crew.parts[key][2]]
	var label:=Label3D.new()
	label.text=NAMES[team.size()]
	label.position=Vector3.UP*2.35
	label.font_size=42
	label.pixel_size=.007 if g.journey else .011
	label.outline_size=9
	label.modulate=Color("#ffe3a2")
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	model.add_child(label)
	var hand:=Node3D.new()
	model.add_child(hand)
	hand.position=Vector3(0,1.10,-.62)
	hand.hide()
	var row: Dictionary={"name":NAMES[team.size()],"lane":team.size(),"model":model,"parts":parts,"at":spawn,"home":spawn,"goal":"","route":[],"cargo":{},"due":0.0,"gait":0.0,"look":Vector2.UP,"load":hand,"label":label}
	var rig:=AllyPose.new()
	rig.setup(model,parts,53+team.size()*31,g.crew.anim.face)
	row.anim=rig
	team.append(row)
	_pose(row,0.0,.07)
	g.progress.coins-=price
	g.events.append({"kind":"builderHired","name":row.name,"cost":price})
	g._say("%s присоединился. Он будет носить ресурсы из сундука."%row.name)
	return true

func _clear_spot(p: Vector2, order: int, radius: float) -> Vector2:
	for i in 8:
		var at:=p+Vector2.RIGHT.rotated(TAU*float((i+order*2)%8)/8.0)*radius
		if not g._blocked(at,at,0.0,FOOT,"",false): return at
	return Vector2.INF

func _plan(worker: Dictionary, p: Vector2, radius: float) -> bool:
	var from: Vector2=worker.at
	var angle:=p.angle_to_point(from)+(float(worker.lane)-1.0)*.24
	for step in [0,1,-1,2,-2,3,-3,4]:
		var aim:=p+Vector2.RIGHT.rotated(angle+float(step)*PI*.25)*radius
		if absf(aim.x)>float(g.data.meta.limit) or absf(aim.y)>float(g.data.meta.limit): continue
		var route: Array=g.crew._route(from,aim,60.0)
		if not route.is_empty():
			worker.route=route
			return true
	return false

func _available(blueprint: String, worker: Dictionary) -> Dictionary:
	var need: Dictionary=g.build.blueprint_remaining(blueprint)
	var supplies: Dictionary={}
	for k in KEYS:
		var reserved:=0
		for other in team:
			if other.name!=worker.name and other.goal==blueprint: reserved+=int(other.cargo.get(k,0))
		var available: int=int(g.stock.get(k,0))
		var units:=mini(2,mini(available,int(need.get(k,0))-reserved))
		if units>0: supplies[k]=units
	return supplies

func _refund(worker: Dictionary) -> void:
	for key in worker.cargo:
		g.stock[key]=int(g.stock.get(key,0))+int(worker.cargo[key])
	worker.cargo.clear()
	worker.load.hide()

func _cargo_model(worker: Dictionary) -> void:
	var holder: Node3D=worker.load
	for node in holder.get_children():
		holder.remove_child(node)
		node.queue_free()
	for key in worker.cargo:
		for i in range(int(worker.cargo[key])):
			var part:=MeshInstance3D.new()
			var mat:=StandardMaterial3D.new()
			mat.albedo_color=Color("#9a5c2e") if key=="wood" else Color("#768a8f") if key=="stone" else Color("#e6bc57")
			mat.roughness=.84
			var mesh:=BoxMesh.new()
			mesh.size=Vector3(.58,.14,.15) if key=="wood" else Vector3(.26,.22,.21)
			mesh.material=mat
			part.mesh=mesh
			part.position=Vector3(float(holder.get_child_count()%2)*.24-.12,floorf(float(holder.get_child_count())*.5)*.12,float(i)*.07)
			part.rotation.y=float(i)*.34
			holder.add_child(part)
	holder.show()

func _dispatch(worker: Dictionary) -> void:
	if not worker.cargo.is_empty(): return
	if g.siege.phase!="prep" or g.build.blueprints.is_empty():
		worker.goal=""
		if Vector2(worker.at).distance_to(worker.home)>.25 and worker.route.is_empty():
			worker.route=g.crew._route(worker.at,worker.home,60.0)
		return
	var near_stash:=Vector2(worker.at).distance_to(stash)<=2.15
	for id in g.build.blueprints:
		var available:=_available(id,worker)
		if available.is_empty(): continue
		if not near_stash:
			if worker.goal=="@stash" and not worker.route.is_empty(): return
			if _plan(worker,stash,1.52): worker.goal="@stash"
			return
		var target: Dictionary=g.build.blueprints[id]
		if not _plan(worker,Vector2(target.x,target.z),1.25): continue
		for k in available:
			g.stock[k]-=int(available[k])
		worker.cargo=available
		worker.goal=id
		_cargo_model(worker)
		g.events.append({"kind":"builderPickup","name":worker.name,"id":id,"cargo":available.duplicate()})
		return
	if worker.goal!="@stash": worker.route=[]
	worker.goal=""

func tick(dt: float) -> void:
	for worker in team:
		var before: Vector2=worker.at
		var id: String=worker.goal
		if not worker.cargo.is_empty() and (not g.build.blueprints.has(id) or g.siege.phase!="prep"):
			_refund(worker)
			worker.goal=""
			worker.route=[]
		if g.now>=float(worker.due):
			worker.due=g.now+.55
			if worker.cargo.is_empty(): _dispatch(worker)
			elif worker.route.is_empty():
				var target: Dictionary=g.build.blueprints.get(id,{})
				if not target.is_empty() and before.distance_to(Vector2(target.x,target.z))<=1.42:
					var units: int=g.build.contribute_blueprint(id,worker.cargo,8,true)
					if units>0: g.events.append({"kind":"builderDelivery","name":worker.name,"id":id,"units":units})
					_refund(worker)
					worker.goal=""
				elif target.is_empty() or not _plan(worker,Vector2(target.x,target.z),1.25):
					_refund(worker)
					worker.goal=""
		if not worker.route.is_empty():
			var aim: Vector2=worker.route[0]
			var next:=before.move_toward(aim,SPEED*dt)
			if not g._blocked(before,next,0.0,FOOT):
				worker.at=next
				if next.distance_to(aim)<.035: worker.route.pop_front()
			else: worker.route=[]
		var delta: Vector2=Vector2(worker.at)-before
		if delta.length_squared()>.000001: worker.look=delta.normalized()
		_pose(worker,delta.length()/maxf(dt,.001),dt)

func _pose(worker: Dictionary,_speed: float,dt: float) -> void:
	var model:Node3D=worker.model
	var at:Vector2=worker.at
	var look:Vector2=worker.look
	model.position=Vector3(at.x,g.ground(at),at.y)
	model.rotation.z=0.0
	var carry:bool=not worker.cargo.is_empty()
	var rig:AllyPose=worker.anim
	rig.update(g,at,look,look if carry else Vector2.ZERO,dt,.18 if carry else .0,carry)
	var label:Label3D=worker.label
	if g.journey: label.visible=g.siege.phase=="prep" and g.siege.wave<=3
	var caption:String=worker.name+" · несёт груз" if carry else worker.name
	if label.text!=caption: label.text=caption
	if carry and worker.parts.has("HandL") and worker.parts.has("HandR"):
		var left:Node3D=worker.parts.HandL[0]
		var right:Node3D=worker.parts.HandR[0]
		(worker.load as Node3D).global_position=left.global_position.lerp(right.global_position,.5)+model.global_basis*Vector3(0,.085,-.14)
