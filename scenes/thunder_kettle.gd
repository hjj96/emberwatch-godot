extends Node3D
## A lane-clearing war drum. Three ground foes must line up before it fires.
const KIND:="thunderKettle"
const BASE:="cannon"
const COST:={"wood":7,"stone":9,"shard":3}
const FX=preload("res://scenes/thunder_kettle_fx.gd")
const REACH:=11.73
const WIDTH:=1.95
const WINDUP:=.64
const DURATION:=1.20
const MAX_FIRE:=3
var g:Node3D
var b:Node3D
var shots:Array=[]
var pools:Array=[]
var cooldown:=0.0
var cursor:=0
var key:=""
func setup(build:Node3D,game:Node3D)->void:
	b=build
	g=game
func lane(row:Dictionary)->Vector2:
	var here:=Vector2(row.x,row.z)
	var votes:=PackedInt32Array()
	votes.resize(16)
	for e:Dictionary in g.siege.enemies:
		if e.hp<=0 or e.family=="flyer": continue
		var d:Vector2=e.at-here
		if d.length_squared()>REACH*REACH or d.length_squared()<1.60: continue
		var bin:=int(round(d.angle()*16.0/TAU))
		for k in range(bin-1,bin+2):
			var f:=Vector2.from_angle(k*TAU/16.0)
			if absf(f.cross(d))<WIDTH and f.dot(d)>.75: votes[posmod(k,16)]+=1
	var best:=0
	for k in 16:
		if votes[k]>votes[best]: best=k
	if votes[best]<3: return Vector2.ZERO
	return Vector2.from_angle(best*TAU/16)
func reset()->void:
	for s:Dictionary in shots:
		if s.pool>=0:pools[s.pool].hide()
	shots.clear()
	for row:Dictionary in b.records.values():
		if row.type==KIND:
			row.erase("kettle_ready")
			if is_instance_valid(row.node):row.node.get_node("Loaded").show()
	cooldown=0.0
	cursor=0
func acquire()->int:
	if DisplayServer.get_name()=="headless":return -1
	for i in pools.size():
		if not pools[i].visible:return i
	var effect:=FX.new()
	add_child(effect)
	effect.setup()
	pools.append(effect)
	return pools.size()-1
func start(row:Dictionary,f:Vector2)->void:
	var pool:=acquire()
	if pool>=0:pools[pool].show()
	row.kettle_ready=g.siege.elapsed+9.4
	shots.append({"row":row,"at":Vector2(row.x,row.z),"front":f,"pool":pool,"age":0.0,"seen":{},"yaw":row.node.get_node("Horns").rotation.y})
	g.events.append({"kind":"kettleWindup","rig":row.id})
func strike(s:Dictionary,lo:float,hi:float)->void:
	var f:Vector2=s.front
	for e:Dictionary in g.siege.enemies:
		if e.hp<=0 or e.family=="flyer" or s.seen.has(e.id):continue
		var d:Vector2=e.at-s.at
		var along:=f.dot(d)
		if along<lo-.32 or along>hi+.32 or absf(f.cross(d))>WIDTH:continue
		s.seen[e.id]=true
		g.siege._damage(e,27,s.at,false)
		if e.hp>0:
			e.push=f*(2.3 if e.family=="champion" else 5.3)
			e.stun=maxf(e.stun,.16 if e.family=="champion" else .45)
		g.events.append({"kind":"kettleHit","rig":s.row.id,"foe":e.id})
func tick(dt:float)->void:
	var sg:Node3D=g.siege
	var state:=str(sg.wave)+":"+str(sg.phase)
	if state!=key:
		key=state
		reset()
	if sg.phase!="wave":return
	cooldown-=dt
	if cooldown<=0:
		cooldown=.30
		var rs:Array=[]
		for row:Dictionary in b.records.values():
			if row.type==KIND and row.hp>0 and is_instance_valid(row.node):rs.append(row)
		# With many emplacements, four of them per staggered scan; idle plots are cheap.
		for j in mini(4,rs.size()):
			var r:Dictionary=rs[posmod(cursor+j,rs.size())]
			var ready:bool=sg.elapsed>=float(r.get("kettle_ready",-1))
			if ready:r.node.get_node("Loaded").show()
			if not ready or shots.size()>=MAX_FIRE:continue
			var f:=lane(r)
			if not f.is_zero_approx():start(r,f)
		cursor+=mini(4,rs.size())
	for i in range(shots.size()-1,-1,-1):
		var s:Dictionary=shots[i]
		var row:Dictionary=s.row
		var old:float=s.age
		s.age+=dt
		var gone:bool=row.hp<=0 or not b.records.has(row.id) or not is_instance_valid(row.node)
		if not gone:
			var f:Vector2=s.front
			var target_yaw:float=atan2(-f.x,-f.y)-row.node.rotation.y
			var rot:=lerp_angle(float(s.yaw),target_yaw,smoothstep(0,.42,s.age))
			var horn:Node3D=row.node.get_node("Horns")
			var face:Node3D=row.node.get_node("Loaded")
			horn.rotation.y=rot
			face.rotation.y=rot
			var kick:float=sin(clampf((s.age-WINDUP)/.30,0,1)*PI)*.22
			horn.position=Vector3(-f.x*kick,0,-f.y*kick).rotated(Vector3.UP,-row.node.rotation.y)
			face.position=horn.position
			if old<WINDUP and s.age>=WINDUP:g.events.append({"kind":"kettleRelease","rig":row.id})
			if s.age>=WINDUP:
				var lo:=.93+clampf((old-WINDUP)/DURATION,0,1)*10.8
				var hi:=.93+clampf((s.age-WINDUP)/DURATION,0,1)*10.8
				strike(s,lo,hi)
			if s.pool>=0:pools[s.pool].pose(s,g)
		if gone or s.age>=WINDUP+DURATION:
			if s.pool>=0:pools[s.pool].hide()
			shots.remove_at(i)
