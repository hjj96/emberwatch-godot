extends SceneTree
## Check the deformed skin, including the four cuffs and the two pieces
## of the trunk. Coordinates are local to the unscaled glacier skeleton.
const Actor = preload("res://scenes/bestiary/bestiary_actor.gd")
const MAIN = preload("res://scenes/main_mode.gd")
const ID := "B09-glacier"
const STEP := 1./60.
var actor: Actor
var rig: Skeleton3D
var vertices: Dictionary
var errors:=0
var clearance:=INF
var spread:=INF
var hits:=0
var frames:=0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	errors+=1
	push_error("Glacier / "+why)

func read_skin() -> void:
	var mesh:=actor._mesh
	var data:=mesh.mesh.surface_get_arrays(0)
	var xyz: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var slots: PackedInt32Array=data[Mesh.ARRAY_BONES]
	for slot in mesh.skin.get_bind_count():
		var points:=PackedVector3Array()
		var bind:=mesh.skin.get_bind_pose(slot)
		for i in xyz.size():
			if slots[i*4]==slot: points.append(bind*xyz[i])
		vertices[mesh.skin.get_bind_name(slot)]=points

func bounds(joint: StringName) -> AABB:
	var m:=rig.get_bone_global_pose(rig.find_bone(joint))
	var points: PackedVector3Array=m*vertices[joint]
	var box:=AABB(points[0],Vector3.ZERO)
	for p in points: box=box.expand(p)
	return box

func foot(i: int) -> AABB:
	return bounds("Thigh"+str(i)).merge(bounds("Pillar"+str(i)))

func living() -> void:
	var lifted:={}
	var reach:=-INF
	var peak:=-1.
	for clip in [&"Move",&"Hurt",&"Skill",&"Attack"]:
		var length:=actor.player.get_animation(clip).length
		for i in roundi(length/STEP)+1:
			var t:=minf(i*STEP,length)
			actor._sample(clip,t,frames*STEP)
			frames+=1
			var belly:=bounds(&"Avalanche").position.y
			var supports:=0
			for j in 4:
				var boot:=foot(j)
				check(boot.position.y>-.01,"buried foot in "+String(clip))
				clearance=minf(clearance,belly-boot.end.y)
				if boot.position.y<.055: supports+=1
				if clip==&"Move" and boot.position.y>.23: lifted[j]=true
			check(supports>=2,"no planted pair in "+String(clip))
			var tip:=bounds(&"Trumpet")
			if clip==&"Skill" and i==66:
				check(supports==4 and tip.end.y>6.,"frost grant without trumpet and stamp")
			if clip!=&"Attack": continue
			if -tip.position.z>reach:
				reach=-tip.position.z
				peak=t
			if i==16:
				check(foot(1).position.y>.3 and foot(3).position.y>.3,"missing wind-up")
			if is_equal_approx(t,actor._impact):
				check(supports==4 and tip.position.y*actor.body_scale<1.25,"unplanted trunk hit")
	check(lifted.size()==4 and clearance>.04,"boots joined to body or skipped a step")
	check(is_equal_approx(peak,actor._impact),"rim crossed target before or after damage")
	check(absf(reach*actor.body_scale-4.16*MAIN.ACTOR_SCALE)<.05,"trunk reach")

func landed() -> void:
	hits+=1
	check(bounds(&"Avalanche").position.y<.035,"landing sound out of phase")

func collapse() -> void:
	# Interrupt the raised forefeet, just as a lethal axe hit would.
	actor._sample(&"Attack",.27,9.)
	var tween:=create_tween()
	tween.pause()
	Actor.FallMotion.new().play(tween,actor,landed,null)
	var chest:=rig.find_bone(&"Avalanche")
	var starts:=PackedFloat32Array()
	for j in 4: starts.append(foot(j).get_center().x)
	var first:=-1
	var all_down:=-1
	for i in 110:
		if not tween.custom_step(STEP): break
		frames+=1
		var belly:=bounds(&"Avalanche")
		check(belly.position.y>-.015 and bounds(&"Trumpet").position.y>-.015,"floor penetration")
		check(rig.get_bone_global_pose(chest).basis.y.y>.92,"rolled onto back")
		if first<0 and belly.position.y<.035: first=i
		if all_down<0 and bounds(&"Trumpet").position.y<.04: all_down=i
		for j in 4:
			var boot:=foot(j)
			check(boot.position.y>-.01 and (i<11 or boot.position.y<.035),"unsupported boot")
			if i==first:
				var dx:=boot.get_center().x-starts[j]
				spread=minf(spread,dx*signf(starts[j]))
	check(hits==1 and first>0 and spread>1.1,"missing outward slide before landing")
	check(all_down>first+6,"trunk should settle after chest")
	check(bounds(&"Avalanche").position.y<.04 and bounds(&"Mammoth").position.y<.06,"floating final pose")
	tween.kill()

func run() -> void:
	actor=Actor.new(ID,4)
	root.add_child(actor)
	rig=actor.rig
	for i in 4:
		var leg:=rig.find_bone("Thigh"+str(i))
		check(rig.get_bone_parent(leg)==rig.find_bone(&"Motion"),"foot inherits torso")
	read_skin()
	living()
	collapse()
	print("GLACIER frames=",frames," min gap=",clearance*actor.body_scale," min slide=",spread*actor.body_scale," landings=",hits," errors=",errors)
	actor.free()
	quit(1 if errors else 0)
