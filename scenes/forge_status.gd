extends Node3D
## World-space status silhouettes. A shared, vertex-coloured mesh per effect
## keeps an entire raid of burning or poisoned enemies to one draw per status.
const TIMERS := [&"forge_burn",&"forge_poison",&"forge_shell",&"forge_mark",&"forge_horns",&"slow_until"]
const KINDS := [&"flame",&"venom",&"shell",&"mark",&"horns",&"frost"]
var battle: Node3D
var batches := {}
var transforms := {}
var sheep := {}
var orb := SphereMesh.new()
var spike := CylinderMesh.new()
var surface: SurfaceTool
var paint := StandardMaterial3D.new()

func setup(siege: Node3D) -> void:
	battle = siege
	orb.radial_segments=7
	orb.rings=3
	spike.top_radius=0
	spike.bottom_radius=.5
	spike.height=1.0
	spike.radial_segments=5
	paint.vertex_color_use_as_albedo=true
	paint.roughness=.76
	for key in KINDS + [&"sheep"]:
		var shape := MultiMesh.new()
		shape.transform_format=MultiMesh.TRANSFORM_3D
		shape.mesh=_shape(key)
		shape.instance_count=64
		shape.visible_instance_count=0
		var draw := MultiMeshInstance3D.new()
		draw.multimesh=shape
		draw.name=String(key).capitalize()
		draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key==&"sheep" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(draw)
		batches[key]=shape
		transforms[key]=[]

func _part(p: Vector3, size: Vector3, tint: Color, cone:=false, tilt:=0.0) -> void:
	var shape: PrimitiveMesh=spike if cone else orb
	var src:=shape.surface_get_arrays(0)
	var pos: PackedVector3Array=src[Mesh.ARRAY_VERTEX]
	var basis:=Basis(Vector3.BACK,tilt)*Basis.from_scale(size)
	for i in src[Mesh.ARRAY_INDEX]:
		surface.set_color(tint)
		surface.add_vertex(p+basis*pos[i])

func _shape(key: StringName) -> Mesh:
	surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var pale:=Color("#fff3cd")
	var wool:=Color("#f5ead5")
	var dark:=Color("#382b33")
	match key:
		&"sheep":
			_part(Vector3(0,.64,0),Vector3(.96,.84,1.20),wool)
			_part(Vector3(0,.76,-.55),Vector3(.60,.59,.56),dark)
			_part(Vector3(0,1.02,-.48),Vector3(.65,.32,.5),pale)
			_part(Vector3(0,.66,.61),Vector3.ONE*.28,pale)
			for side in [-1,1]:
				for end in [-1,1]:
					_part(Vector3(side*.24,.25,end*.30),Vector3(.20,.51,.21),dark)
				_part(Vector3(side*.32,.86,-.51),Vector3(.27,.15,.17),dark,false,.32*side)
				_part(Vector3(side*.119,.81,-.797),Vector3(.102,.12,.08),Color.WHITE)
				_part(Vector3(side*.119,.81,-.835),Vector3.ONE*.058,dark)
		&"horns":
			for side in [-1,1]:
				_part(Vector3(side*.36,.02,0),Vector3(.24,.57,.24),Color("#ffcc64"),true,-side*.61)
				_part(Vector3(side*.23,-.16,0),Vector3(.32,.23,.32),Color("#7e4124"))
		&"mark":
			_part(Vector3(0,.06,0),Vector3(.59,.43,.59),Color("#ff582d"),true,PI)
			_part(Vector3(0,.32,0),Vector3(.42,.18,.42),pale)
		&"venom":
			for i in 3:
				var p:=Vector3(.62*cos(i*TAU/3),i*.21,.62*sin(i*TAU/3))
				_part(p,Vector3.ONE*(.22-.027*i),Color("#8fc32d"))
				_part(p+Vector3(.02,.07,.045),Vector3.ONE*.095,Color("#dcff69"))
		&"flame":
			for side in [-1,0,1]:
				_part(Vector3(side*.19,.15,0),Vector3(.32,.76-.17*absf(side),.33),Color("#ff4919"),true,-side*.28)
			_part(Vector3(0,.10,.08),Vector3(.32,.53,.31),Color("#ffe863"),true)
		&"shell",&"frost":
			var count:=7 if key==&"shell" else 4
			for i in count:
				var a:=i*TAU/count
				var h:float=(.82+.28*(i%2)) if key==&"shell" else .36+.12*(i%2)
				_part(Vector3(.43*cos(a),h*.39,.43*sin(a)),Vector3(.32,h,.29),Color("#7bdeff") if i%2 else Color("#dcfbff"),true,-cos(a)*.35)
	var material:=paint
	if key not in [&"sheep",&"horns"]:
		material=paint.duplicate()
		material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.set_material(material)
	surface.generate_normals()
	surface.index()
	var mesh := surface.commit()
	surface=null
	return mesh

func _process(_dt:float) -> void:
	var t:float=battle.elapsed
	for key in transforms: transforms[key].clear()
	for key in sheep.keys():
		var victim:Dictionary=sheep[key]
		if not is_instance_valid(victim.node) or victim.hp<=0 or float(victim.get("forge_sheep",0))<=t or battle.phase!="wave":
			if is_instance_valid(victim.node): victim.node.show()
			sheep.erase(key)
	if battle.phase=="wave":
		for foe in battle.enemies:
			if foe.hp<=0: continue
			if foe.has("forge_sheep") and foe.forge_sheep>t:
				var model:Node3D=foe.node
				if model.visible:
					sheep[model.get_instance_id()]=foe
					model.hide()
				var body:=Transform3D(Basis(Vector3.UP,model.rotation.y),model.position)
				body.origin.y+=.104*absf(sin(foe.stride))
				transforms.sheep.append(body)
			for i in TIMERS.size():
				if not foe.has(TIMERS[i]) or foe[TIMERS[i]]<=t: continue
				if i==5 and (foe.get("forge_shell",0)>t or foe.get("forge_time",0)>t): continue
				_show_status(foe,KINDS[i],t)
	for key in batches:
		var list:Array=transforms[key]
		var mesh:MultiMesh=batches[key]
		if list.size()>mesh.instance_count: mesh.instance_count=ceili(list.size()/64.0)*64
		if mesh.visible_instance_count!=list.size(): mesh.visible_instance_count=list.size()
		for i in list.size(): mesh.set_instance_transform(i,list[i])

func _show_status(foe:Dictionary,key:StringName,t:float) -> void:
	var model:Node3D=foe.node
	var pose:=Transform3D(Basis.IDENTITY,model.position)
	var phase:=t+float(foe.march_id)
	var crown:=1.92 if foe.family=="champion" else 1.15 if foe.family=="brute" else .70 if foe.family=="flyer" else 1.53
	match key:
		&"flame":
			pose.origin+=Vector3(.03,crown*.88,.45)
			pose.basis=Basis(Vector3.UP,phase*1.6).scaled(Vector3(1,1+.21*sin(phase*17),1))
		&"venom":
			pose.origin.y+=crown*.77+.16*sin(phase*4)
			pose.basis=Basis(Vector3.UP,phase*3)
		&"horns":
			pose.origin.y+=crown
			pose.basis=Basis(Vector3.UP,model.rotation.y)
		&"mark": pose.origin.y+=crown+.41+.08*sin(phase*6)
	transforms[key].append(pose)
