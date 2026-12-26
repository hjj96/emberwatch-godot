extends MeshInstance3D
## Short wool mantle on the Stoneborn rig. BodyPivot faces local +Z.
## Only the lower pleats are free. The first rows always hug the shoulders.
const CLOTH = preload("res://scenes/hero_mantle.gdshader")
const COLS := 17
const ROWS := 13
const YOKE := [Vector3(0,.52,-.12),Vector3(0,.467,-.302),Vector3(0,.372,-.438),Vector3(0,.246,-.518)]
const LINKS := ROWS - 4
const LENGTH := .108
var _root: Node3D
var _body: Node3D
var _last_position: Vector3
var _last_back: Vector3
var _clock := 0.0
var _bend := PackedVector2Array()
var _rate := PackedVector2Array()
var _points := PackedVector3Array()
var _fabric := ArrayMesh.new()

func fit(model: Node3D, body: Node3D, guest := false) -> void:
	name="RuneMantle"
	_root=model
	_body=body
	body.add_child(self)
	_clock=2.2 if guest else 0.0
	_bend.resize(LINKS)
	_rate.resize(LINKS)
	_points.resize(ROWS*COLS)
	var uv:=PackedVector2Array()
	var faces:=PackedInt32Array()
	for row in ROWS:
		for col in COLS:
			uv.append(Vector2(float(col)/(COLS-1),float(row)/(ROWS-1)))
			if col==0 or row==0: continue
			var i:=row*COLS+col
			faces.append_array([i-COLS-1,i-COLS,i,i,i-1,i-COLS-1])
	_reset()
	_drape(0.0)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_points
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=faces
	_fabric.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	mesh=_fabric
	custom_aabb=AABB(Vector3(-1.5,-1,-1.7),Vector3(3,2.4,2.1))
	var wool:=ShaderMaterial.new()
	wool.shader=CLOTH
	var dye:=Color("11747a") if guest else Color("b32930")
	wool.set_shader_parameter("wool",dye)
	_fasten(dye)
	material_override=wool

func _reset() -> void:
	_bend.fill(Vector2(.16,0))
	_rate.fill(Vector2.ZERO)
	_last_position=_root.global_position
	_last_back=-_body.global_basis.z.normalized()

func follow(dt:float) -> void:
	var moved:=_root.global_position-_last_position
	if dt>.15 or moved.length_squared()>4.0:
		_reset()
		_drape(0.0)
	elif dt<=.00001:
		return
	else:
		var back:=-_body.global_basis.z.normalized()
		var turn:=clampf(_last_back.cross(back).y/dt,-11.0,11.0)
		var velocity:=moved/dt
		var drive:=smoothstep(.2,11.2,Vector2(velocity.x,velocity.z).length())
		var across:=-velocity.dot(_body.global_basis.x.normalized())
		var twist:=clampf(.072*turn+.065*across,-.95,.95)
		var lift:=.14+drive*.82-clampf(velocity.y*.075,-.69,.55)+absf(twist)*.42
		_last_back=back
		_last_position=_root.global_position
		# Bounded substeps keep a dropped frame from whipping the hem through
		# the player. A change of load reaches the loose tips last.
		var count:=ceili(dt*90.0)
		var step:=dt/count
		for j in count:
			_clock+=step
			for i in LINKS:
				var s:=float(i+1)/LINKS
				var wave:=sin(_clock*4.3-s*4.1)*.063+drive*sin(19.0*_clock-s*6.7)*.23
				var target:=Vector2(lift+wave*s,twist+sin(_clock*2.35-s*3.2)*.10*s)
				var stiffness:=lerpf(33.0,13.5,s)
				var accel:=(target-_bend[i])*stiffness*stiffness-_rate[i]*stiffness*1.14
				_rate[i]+=accel*step
				_bend[i]+=_rate[i]*step
		_drape(drive)
	# Positions are the sole vertex stream. UVs, topology and material stay
	# resident, including when a second player joins or leaves.
	_fabric.surface_update_vertex_region(0,0,_points.to_byte_array())

func _drape(drive:float) -> void:
	var centre:=Vector3.ZERO
	for row in ROWS:
		var u:=float(row)/(ROWS-1)
		var s:=maxf(0.0,float(row-YOKE.size()+1)/LINKS)
		var fall:=Vector3.DOWN
		var sway:=0.0
		if row<YOKE.size():
			centre=YOKE[row]
		else:
			var bend:=_bend[row-YOKE.size()]
			var angle:=clampf(bend.x,.065,1.56)
			sway=clampf(bend.y,-.92,.92)*s
			fall=Vector3(sway,-cos(angle),-sin(angle)).normalized()
			centre+=fall*LENGTH
		var span:=Vector3(1,.21*sway,.48*sway).normalized()
		var width:=.428+.089*smoothstep(0,.48,u)+.063*s
		var normal:=span.cross(fall).normalized()
		for col in COLS:
			var x:=float(col)*2.0/(COLS-1)-1.0
			var edge:=absf(x)
			var curl:=cos(x*PI*3.0+s*.48)*(.014+.035*s)
			var ripple:=s*s*(.029+.049*drive)*sin(11*_clock+x*3.5-s*6.2)
			var p:=centre+span*(width*x)+normal*(curl+ripple)
			p.z+=edge*edge*(.136-.078*s)
			p.y-=edge*edge*.135*(1.0-u)
			# Cut the hem into a pair of tapered pennants.
			p-=fall*(maxf(0.0,1.0-edge*3.5)*.165+edge*edge*.079)*smoothstep(.66,1.0,u)
			_points[row*COLS+col]=p

# Two folded shoulder tabs and brass pins. They share the torso transform,
# so a fast turn cannot open a gap at the collar.
func _fasten(dye:Color) -> void:
	var tab:=SphereMesh.new()
	tab.radial_segments=12
	tab.rings=6
	tab.material=_finish(dye.darkened(.13),.95)
	var pin:=SphereMesh.new()
	pin.radial_segments=10
	pin.rings=4
	pin.material=_finish(Color("e5a749"),.43)
	for side in [-1.0,1.0]:
		var shoulder:=MeshInstance3D.new()
		add_child(shoulder)
		shoulder.mesh=tab
		shoulder.position=Vector3(side*.417,.370,-.047)
		shoulder.rotation.z=-side*.71
		shoulder.scale=Vector3(.442,.163,.633)
		var clasp:=MeshInstance3D.new()
		add_child(clasp)
		clasp.mesh=pin
		clasp.position=Vector3(side*.469,.369,.166)
		clasp.rotation=Vector3(.72,0,-side*.71)
		clasp.scale=Vector3(.243,.091,.243)

func _finish(dye:Color, rough:float) -> StandardMaterial3D:
	var finish:=StandardMaterial3D.new()
	finish.albedo_color=dye
	finish.roughness=rough
	return finish
