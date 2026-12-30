extends SceneTree
## Measure the travel of actual skinned vertices near the ground in a
## straight approach, turns, and stops. Checking the root alone misses skating.
const Actor = preload("res://scenes/bestiary/bestiary_actor.gd")
const Roster = preload("res://scenes/bestiary/threat_roster.gd")
const SUPPORT := ["Foot","Boot","Shoe","Paw","RearPaw","FrontPaw","Tibia","Roots","Hock","Hoof","Pillar","Knee","Spike","Armrest"]
const STEP := 1.0/60.0
var errors := 0
var walkers := 0
var wheels := 0
var total := 0.0
var worst := 0.0
var arc_total := 0.0
var arc_worst := 0.0
var checks := 0
var returns := 0
var highest := 0.0
var first_step := 0.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	errors+=1
	push_error(why)

func supporting(name: String) -> bool:
	for prefix in SUPPORT:
		if name.begins_with(prefix): return true
	return false

# Find each sole from the bind mesh independently of the stride profiles.
func soles(model: Node3D) -> Dictionary:
	var mesh: MeshInstance3D=model._mesh
	var skin:=mesh.skin
	var data:=mesh.mesh.surface_get_arrays(0)
	var xyz: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var slots: PackedInt32Array=data[Mesh.ARRAY_BONES]
	var joints:={}
	var lowest:={}
	for j in skin.get_bind_count():
		var joint:=skin.get_bind_name(j)
		if supporting(joint):
			joints[j]=model.rig.find_bone(joint)
			lowest[j]=INF
	for i in xyz.size():
		var j:=slots[4*i]
		if joints.has(j): lowest[j]=minf(lowest[j],xyz[i].y)
	var centres:={}
	var counts:={}
	for i in xyz.size():
		var j:=slots[4*i]
		if not joints.has(j) or lowest[j]*model.body_scale>.23 or xyz[i].y>=lowest[j]+.03: continue
		var b: int=joints[j]
		centres[b]=centres.get(b,Vector3.ZERO)+skin.get_bind_pose(j)*xyz[i]
		counts[b]=counts.get(b,0)+1
	for b in centres: centres[b]/=float(counts[b])
	return centres

# Stop at different phases, keeping an aim as in a packed formation.
# Test the soles rather than pivots, including the end of each leg chain.
func brake(model: Actor, points: Dictionary, speed: float, foe: Dictionary) -> float:
	var now:=4.6
	for stop in 6:
		for i in 28+stop:
			model.position.z-=speed*STEP
			now+=STEP
			model.pose(foe,Vector2.UP,speed*STEP,STEP,now)
		var phase:=model._stride
		for i in 36:
			now+=STEP
			model.pose(foe,Vector2.UP,0.,STEP,now)
		check(model._stride==phase,model._species+" advanced while queued")
		var planted:={}
		for b in points:
			var p:Vector3=model.rig.global_transform*(model.rig.get_bone_global_pose(b)*points[b])
			highest=maxf(highest,absf(p.y))
			check(absf(p.y)<.04,"%s held a foot %.3f m above ground"%[model._species,p.y])
			planted[b]=p
			checks+=1
		model.position.z-=speed*STEP
		now+=STEP
		model.pose(foe,Vector2.UP,speed*STEP,STEP,now)
		for b in points:
			var p:Vector3=model.rig.global_transform*(model.rig.get_bone_global_pose(b)*points[b])
			first_step=maxf(first_step,p.distance_to(planted[b]))
			check(p.distance_to(planted[b])<.08,model._species+" snapped back to moving pose")
	return now

# Keep the approach speed, changing only the heading. Measure horizontal
# slip as a fraction of path length while the same sole is down.
func corner(model: Actor, points: Dictionary, speed: float, foe: Dictionary, now: float) -> void:
	var previous:={}
	var slip:=0.0
	var distance:=0.0
	var height:=.034*maxf(1.0,model.body_scale)
	var dt:=1.0/40.0
	for i in 200:
		var heading:=Vector2.UP.rotated(1.48*sin(i*dt*1.6))
		model.position+=Vector3(heading.x,0,heading.y)*speed*dt
		now+=dt
		model.pose(foe,heading,speed*dt,dt,now)
		for b in points:
			var p:Vector3=model.rig.global_transform*(model.rig.get_bone_global_pose(b)*points[b])
			if previous.has(b) and maxf(p.y,previous[b].y)<height:
				var delta:Vector3=p-previous[b]
				slip+=Vector2(delta.x,delta.z).length()
				distance+=speed*dt
			previous[b]=p
	var fraction:=slip/maxf(.001,distance)
	arc_total+=fraction
	arc_worst=maxf(arc_worst,fraction)
	check(distance>.2 and fraction<.50,"%s support slip on bend %.3f over %.2f m"%[model._species,fraction,distance])

# Catch the single frame that used to show a raised running boot on the
# transition back from an attack, even during a stationary siege.
func recover(model: Actor, points: Dictionary, foe: Dictionary, now: float) -> float:
	var phase:=model._stride
	foe.wall_order={"start":now,"contact":now+24*STEP}
	var struck:=false
	for i in 65:
		now+=STEP
		if i==23:
			foe.erase("wall_order")
			foe.strike=now
		model.pose(foe,Vector2.UP,0.,STEP,now)
		if model.player.current_animation==&"Attack":
			struck=true
		elif struck and model.player.current_animation==&"Move":
			check(model._stride==phase,model._species+" advanced while attacking")
			for b in points:
				var p:Vector3=model.rig.global_transform*(model.rig.get_bone_global_pose(b)*points[b])
				check(absf(p.y)<.04,"%s raised a foot %.3f m after strike"%[model._species,p.y])
			returns+=1
			break
	return now

func examine(id: String) -> void:
	var model:=Actor.new(id,0)
	root.add_child(model)
	var rig:=model.rig
	var points:=soles(model)
	var prev:={}
	var slip:=0.0
	var distance:=0.0
	var foe:={"strike":-8.0,"march_id":0}
	var speed: float=Roster.UNITS[id].speed
	var height:=.034*maxf(1.0,model.body_scale)
	var wheel:=rig.find_bone("Wheel0" if id=="55-grinder" else "Wheel-1Z-1")
	var radius:=(.245 if id=="55-grinder" else .303)*model.body_scale
	var rotation_sum:=0.0
	var advance:=0.0
	for i in 240:
		var d:=speed*STEP*(.55 if i>=120 and i<180 else 1.0)
		var prev_angle:=rig.get_bone_pose_rotation(wheel) if wheel>=0 else Quaternion.IDENTITY
		model.position.z-=d
		model.pose(foe,Vector2.UP,d,STEP,i*STEP)
		advance+=d
		if wheel>=0:
			rotation_sum+=prev_angle.angle_to(rig.get_bone_pose_rotation(wheel))
		for b in points:
			var p: Vector3=rig.global_transform*(rig.get_bone_global_pose(b)*points[b])
			if prev.has(b) and maxf(p.y,prev[b].y)<height:
				slip+=Vector2(p.x,p.z).distance_to(Vector2(prev[b].x,prev[b].z))
				distance+=d
			prev[b]=p
	if not points.is_empty():
		walkers+=1
		var fraction:=slip/maxf(.001,distance)
		total+=fraction
		worst=maxf(worst,fraction)
		check(distance>.2 and fraction<.21,"%s support slip %.3f over %.2f m"%[id,fraction,distance])
	if wheel>=0:
		wheels+=1
		check(absf(rotation_sum*radius-advance)<advance*.03,id+" wheel slip")
	var stopped:=model._stride
	model.pose(foe,Vector2.ZERO,0.0,STEP,4.0)
	check(stopped==model._stride,id+" stepping in place")
	model.hurt(4.0)
	check(model.player.current_animation==&"Hurt",id+" flinch")
	model.pose(foe,Vector2.ZERO,0.0,STEP,4.6)
	check(model.player.current_animation==&"Move" and model._stride==stopped,id+" lost gait phase after hit")
	if not points.is_empty():
		var now:=brake(model,points,speed,foe)
		now=recover(model,points,foe,now)
		corner(model,points,speed,foe,now)
	model.free()

func run() -> void:
	for id in Roster.UNITS: examine(id)
	check(walkers==46 and wheels==2,"support coverage changed")
	check(returns==walkers,"missing attack recovery")
	check(arc_total/maxi(1,walkers)<.14,"sliding on turns")
	print("BESTIARY CORNER mean=",arc_total/maxi(1,walkers)," worst=",arc_worst)
	print("BESTIARY BRAKE samples=",checks," attack_returns=",returns," highest=",highest," restart=",first_step)
	print("BESTIARY STRIDE walkers=",walkers," wheeled=",wheels," mean_slip=",total/maxi(1,walkers)," max_slip=",worst," errors=",errors)
	quit(1 if errors else 0)
