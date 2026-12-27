extends MeshInstance3D
## Faceted circlet in the champion's HeadPivot space. The animated crowd
## rig still owns that joint. No edits to the shared enemy mesh or hitbox.
var _ink:=ShaderMaterial.new()

func build() -> void:
	name="EclipseCrown"
	var pen:=SurfaceTool.new()
	pen.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(pen,[Vector3.UP*.243,Vector3.UP*.278,Vector3.UP*.393,Vector3.UP*.46,
		Vector3.UP*.505],[.34,.425,.412,.311,.002],16,0.)
	for side:float in [-1.,1.]:
		var bend:=Vector3.RIGHT*side
		_tube(pen,[bend*.29+Vector3.UP*.328,bend*.47+Vector3.UP*.329,
			bend*.67+Vector3.UP*.394,bend*.784+Vector3.UP*.566,
			bend*.807+Vector3.UP*.755,bend*.739+Vector3.UP*.965],
			[.164,.176,.144,.115,.069,.004],7,1.)
	for i in 6:
		var ray:=Vector3.BACK.rotated(Vector3.UP,i*TAU/6.)
		var p:=ray*.326+Vector3.UP*.363
		var point:=.31 if i%3==0 else .19
		_tube(pen,[p,p+Vector3.UP*.101,p+ray*.074+Vector3.UP*point],[.112,.089,.002],5,2.)
	mesh=pen.commit()
	_ink.shader=preload("res://scenes/warlord_crown.gdshader")
	material_override=_ink
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _tube(pen:SurfaceTool,path:Array[Vector3],radii:Array[float],sides:int,kind:float) -> void:
	var last:=path.size()-1
	var prev:=PackedVector3Array()
	for j in path.size():
		var ring:=PackedVector3Array()
		var axis:=path[mini(last,j+1)]-path[maxi(0,j-1)]
		var spoke:=axis.cross(Vector3.BACK).normalized()
		for i in sides:
			var angle:=TAU*(i+.5)/sides
			ring.append(path[j]+radii[j]*(spoke*sin(angle)+Vector3.BACK*cos(angle)))
		if j>0:
			for i in sides:
				var k:=(i+1)%sides
				var quad:=[prev[i],prev[k],ring[k],ring[i]]
				for v:int in [0,1,2,0,2,3]:
					pen.set_uv(Vector2(kind,float(j-int(v<2))/last))
					pen.add_vertex(quad[v])
		prev=ring

func sample(joint:Node3D,clock:float,fury:float) -> void:
	global_transform=joint.global_transform
	_ink.set_shader_parameter("clock",clock)
	_ink.set_shader_parameter("fury",fury)
