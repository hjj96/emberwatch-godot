extends Node3D
## Cosmetic resource/impact debris. Match the old eleven pieces, RNG order,
## colour, spin and lifetime, but upload to an instanced mesh per material.
const CHIPS := 11
# 60 single-material impacts/s × 11 pieces × 0.56 s maximum life = 370.
# Extra bursts replace a visual slot only; nothing here affects hit logic.
const CAPACITY := 384
const SPIN := Vector3(6.0,5.0,2.0)

class Batch:
	var mesh:=MultiMesh.new()
	var positions:=PackedVector3Array()
	var speeds:=PackedVector3Array()
	var remaining:=PackedFloat32Array()
	var age:=PackedFloat32Array()
	var count:=0
	var recycle:=0
	func _init():
		positions.resize(CAPACITY)
		speeds.resize(CAPACITY)
		remaining.resize(CAPACITY)
		age.resize(CAPACITY)
	func next_slot()->int:
		if count<CAPACITY:
			count+=1
			return count-1
		var slot:=recycle
		recycle=(recycle+1)%CAPACITY
		return slot
	func advance(dt:float)->void:
		var i:=0
		while i<count:
			remaining[i]-=dt
			if remaining[i]<=0.0:
				count-=1
				if i<count:
					positions[i]=positions[count]
					speeds[i]=speeds[count]
					remaining[i]=remaining[count]
					age[i]=age[count]
				continue
			var v:=speeds[i]
			v.y-=12.0*dt
			speeds[i]=v
			positions[i]+=v*dt
			age[i]+=dt
			mesh.set_instance_transform(i,Transform3D(Basis.from_euler(SPIN*age[i]),positions[i]))
			i+=1
		mesh.visible_instance_count=count

var batches:Dictionary={}

func _batch(key:String)->Batch:
	if batches.has(key): return batches[key]
	var material:=StandardMaterial3D.new()
	material.albedo_color=Color("#c28949") if key=="wood" else Color("#abb0af")
	var block:=BoxMesh.new()
	block.size=Vector3(.085,.044,.14)
	block.material=material
	var group:=Batch.new()
	group.mesh.transform_format=MultiMesh.TRANSFORM_3D
	group.mesh.mesh=block
	group.mesh.instance_count=CAPACITY
	group.mesh.visible_instance_count=0
	var instance:=MultiMeshInstance3D.new()
	instance.name="Chips_"+key
	instance.multimesh=group.mesh
	add_child(instance)
	batches[key]=group
	return group

func burst(at:Vector2,hero_at:Vector2,height:float,key:String,rng:RandomNumberGenerator)->void:
	var group:=_batch("wood" if key=="wood" else "stone")
	var delta:Vector2=(hero_at-at).normalized()
	var y:=height+(1.02 if key=="wood" else .49)
	for i in CHIPS:
		var away:=delta.rotated(rng.randf_range(-1.38,1.38))
		var pos:=Vector3(at.x+away.x*.43,y,at.y+away.y*.43)
		var push:=rng.randf_range(1.25,4.35)
		var slot:=group.next_slot()
		group.positions[slot]=pos
		group.speeds[slot]=Vector3(away.x*push,rng.randf_range(1.0,3.8),away.y*push)
		group.remaining[slot]=rng.randf_range(.24,.56)
		group.age[slot]=0
		group.mesh.set_instance_transform(slot,Transform3D(Basis.IDENTITY,pos))
	group.mesh.visible_instance_count=group.count

func advance(dt:float)->void:
	for group:Batch in batches.values():
		if group.count: group.advance(dt)

func clear()->void:
	for group:Batch in batches.values():
		group.count=0
		group.recycle=0
		group.mesh.visible_instance_count=0
