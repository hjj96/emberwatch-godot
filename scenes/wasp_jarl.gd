extends Node3D
## An enchanted hive lobs a swarm which disrupts at most three ranged enemies.
## It deals zero HP damage. All visuals are pooled independently of simulation.
const PIVOT:=Vector3(0,1.12,.10)
const NEST:=Vector3(0,1.96,-.63)
const KIND:="waspJarl"
const COST:={"wood":9,"stone":3,"shard":2}
const BASE:="catapult"
const FX=preload("res://scenes/wasp_jarl_swarm.gd")
const RANGE:=12.5
const SWARM_CAP:=3
const COOLDOWN:=8.5
var b:Node3D
var g:Node3D
var live_shots:Array=[]
var pools:Array=[]
var probe:=0.0
var phase:=""
var wave:=-1
func setup(build:Node3D,game:Node3D)->void:
	b=build
	g=game

func _eligible(e:Dictionary,now:float)->bool:
	return e.hp>0 and (e.family=="mage" or e.get("thrower",false) or e.get("carries_bow",false)) and float(e.get("wasp_safe",-1))<=now
func _danger(e:Dictionary)->int:
	return 5 if e.hex_end>=0 or e.has("throw_order") else 3 if e.family=="mage" else 2 if e.get("thrower",false) else 1
func _weight(e:Dictionary,at:Vector2)->float:
	return 200.0*_danger(e)-at.distance_squared_to(e.at)
func targets(row:Dictionary)->Array:
	var at:=Vector2(row.x,row.z)
	var choices:Array=[]
	for e:Dictionary in g.siege.enemies:
		if _eligible(e,g.siege.elapsed) and at.distance_squared_to(e.at)<=RANGE*RANGE: choices.append(e)
	choices.sort_custom(func(a,c): return _weight(a,at)>_weight(c,at))
	if choices.size()>3: choices.resize(3)
	return choices
func _new_fx()->int:
	if DisplayServer.get_name()=="headless": return -1
	for i in pools.size():
		if not pools[i].visible: return i
	var swarm:=FX.new()
	add_child(swarm)
	swarm.setup()
	pools.append(swarm)
	return pools.size()-1
func _point(e:Dictionary)->Vector3:
	var p:Vector2=e.at
	if e.parts.has("HandR") and is_instance_valid(e.parts.HandR[0]):
		var hand:Vector3=e.parts.HandR[0].global_position
		if Vector2(hand.x,hand.z).distance_squared_to(p)<2.25:
			var side:Vector2=p.direction_to(Vector2(hand.x,hand.z))
			if side.length_squared()<.2: side=Vector2.LEFT.rotated(-e.node.rotation.y)
			var ground:float=g.ground(p)+e.lift
			return Vector3(p.x+side.x*.61,clampf(hand.y+.27,ground+.91,ground+1.65),p.y+side.y*.61)
	return Vector3(p.x+.34,g.ground(p)+1.0+e.lift,p.y)
func _release(row:Dictionary,foes:Array)->void:
	var origin:Vector3=row.node.to_global(NEST)
	row.wasp_ready=g.siege.elapsed+COOLDOWN
	for e:Dictionary in foes:
		e.wasp_safe=g.siege.elapsed+4.0
	var pool:=_new_fx()
	if pool>=0:
		pools[pool].load_crown(row.node.get_node("Loaded").mesh)
		pools[pool].show()
	live_shots.append({"row":row,"targets":foes,"age":0.0,"landed":false,"origin":origin,"pool":pool})
	g.events.append({"kind":"waspCast","rig":row.id,"targets":foes.size()})
func _interrupt(s:Dictionary)->void:
	for e:Dictionary in s.targets:
		if e.hp<=0 or not is_instance_valid(e.node): continue
		var p:Vector2=e.at
		if p.distance_to(Vector2(s.row.x,s.row.z))>RANGE+1.25: continue
		g.siege.interrupt_hex(e)
		g.siege._interrupt_orc(e)
		if e.has("throw_order"): g.siege.throwers.abort(e,"runic wasps")
		var until:float=g.siege.elapsed+1.65
		e.hex_next=maxf(float(e.hex_next),until)
		e.throw_ready=maxf(float(e.get("throw_ready",0)),until)
		e.next=maxf(float(e.next),until)
		e.slow_until=maxf(float(e.get("slow_until",0)),until)
		e.stun=maxf(e.stun,.23)
		g.events.append({"kind":"waspDisrupt","foe":e.id,"rig":s.row.id})
func tick(dt:float)->void:
	var sg:Node3D=g.siege
	if phase!=sg.phase or wave!=int(sg.wave):
		phase=sg.phase
		wave=int(sg.wave)
		probe=0
		for s:Dictionary in live_shots:
			if s.pool>=0: pools[s.pool].hide()
		live_shots.clear()
		for row:Dictionary in b.records.values():
			if row.type==KIND:
				row.erase("wasp_ready")
				if is_instance_valid(row.node):
					row.node.get_node("Horns").transform=Transform3D.IDENTITY
					row.node.get_node("Loaded").transform=Transform3D.IDENTITY
					row.node.get_node("Loaded").show()
	if phase!="wave": return
	probe-=dt
	if probe<=0:
		probe=.24
		for row:Dictionary in b.records.values():
			if row.type!=KIND or row.hp<=0 or not is_instance_valid(row.node): continue
			var ready:bool=sg.elapsed>=float(row.get("wasp_ready",-1.0))
			if ready:
				row.node.get_node("Horns").transform=Transform3D.IDENTITY
				row.node.get_node("Loaded").transform=Transform3D.IDENTITY
				row.node.get_node("Loaded").show()
			if not ready or live_shots.size()>=SWARM_CAP: continue
			var chosen:=targets(row)
			if not chosen.is_empty(): _release(row,chosen)
	for i in range(live_shots.size()-1,-1,-1):
		var s:Dictionary=live_shots[i]
		var row:Dictionary=s.row
		var cancel:bool=row.hp<=0 or not is_instance_valid(row.node) or not b.records.has(row.id)
		s.age+=dt
		if not cancel:
			var lever:Node3D=row.node.get_node("Horns")
			var t:float=s.age
			var turn:float=-.115*smoothstep(0,.110,t)+.86*smoothstep(.110,.235,t)-.67*smoothstep(.235,.52,t)+.10*smoothstep(.52,.73,t)-.175*smoothstep(.73,1.0,t)
			var rot:=Basis(Vector3.RIGHT,turn)
			lever.transform=Transform3D(rot,PIVOT-rot*PIVOT)
			var nest:Node3D=row.node.get_node("Loaded")
			nest.transform=lever.transform if t<.125 else Transform3D.IDENTITY
			nest.visible=t<.125
			if s.age>=.48 and not s.landed:
				s.landed=true
				_interrupt(s)
			if s.pool>=0:
				var points:Array[Vector3]=[]
				for e:Dictionary in s.targets:
					if e.hp>0 and is_instance_valid(e.node): points.append(_point(e))
				pools[s.pool].pose(s.origin,points,s.age)
		if cancel or s.age>1.91:
			if s.pool>=0: pools[s.pool].hide()
			live_shots.remove_at(i)
