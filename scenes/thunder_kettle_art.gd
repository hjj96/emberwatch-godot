extends "res://scenes/valhalla_salute_art.gd"
## A bronze feast-kettle struck like a war drum, carried on granite ram feet.
func shell(a:Vector3,b:Vector3,r0:float,r1:float,col:Color,inside:=false)->void:
	var up:=(b-a).normalized()
	var x:=Vector3.RIGHT
	var y:=up.cross(x).normalized()
	for i in 12:
		var s:=TAU*i/12+PI/12
		var e:=TAU*(i+1)/12+PI/12
		var u:=x*cos(s)+y*sin(s);var v:=x*cos(e)+y*sin(e)
		var a0:=a+u*r0;var a1:=a+v*r0;var b0:=b+u*r1;var b1:=b+v*r1
		var shade:=col.lightened(.025) if i%4==0 else col
		if inside:_face(a0,b1,b0,shade);_face(a0,a1,b1,shade)
		else:_face(a0,b0,b1,shade);_face(a0,b1,a1,shade)
func make()->Node3D:
	var root:=Node3D.new()
	root.name="ThunderKettle"
	paint=StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo=true
	paint.vertex_color_is_srgb=true
	_begin()
	for side in [-1,1]:
		var x:=float(side)*.71
		var rail:=PackedVector2Array([Vector2(-1.06,.27),Vector2(-.82,.38),Vector2(.68,.35),Vector2(.91,.42),Vector2(1.02,.29),Vector2(.81,.11),Vector2(-.85,.10)])
		carving(rail,.15,Color("#795542"),TAR,x)
		tube(Vector3(x,.14,-.83),Vector3(x,.14,.77),.21,.21,5,IRON)
		tube(Vector3(x,.19,-.60),Vector3(x*.88,.74,-.23),.19,.17,6,OAK)
		tube(Vector3(x,.19,.59),Vector3(x*.88,.74,.18),.19,.17,6,WOOD)
	tube(Vector3(0,.27,0),Vector3(0,.58,0),.81,.73,10,IRON)
	tube(Vector3(0,.52,0),Vector3(0,.64,0),.80,.77,10,BRASS)
	_piece(root,"Runners")
	_begin()
	var a:=Vector3(0,1.0,.62)
	var z:=Vector3(0,1.30,-.69)
	# Solid silhouette outside, genuinely hollow cast bell inside. There is
	# no disc stretched across its mouth: the runic heart sits well inside.
	var axis:=(z-a).normalized()
	var rim:=z+axis*.105
	tube(a,a.lerp(z,.06),.44,.44,12,IRON)
	shell(a,a.lerp(z,.32),.43,.67,IRON)
	shell(a.lerp(z,.32),a.lerp(z,.66),.67,.82,Color("#8e604d"))
	shell(a.lerp(z,.65),z,.82,.86,Color("#ae7750"))
	shell(a.lerp(z,.77),a.lerp(z,.88),.855,.90,Color("#84634c"))
	shell(a.lerp(z,.88),rim,.90,.925,Color("#c19861"))
	shell(rim,rim+axis*.04,.925,.887,Color("#d2ab75"))
	shell(rim+axis*.04,rim+axis*.042,.887,.718,Color("#ad8050"))
	shell(rim+axis*.042,rim-axis*.08,.718,.690,Color("#654b3f"),true)
	shell(rim-axis*.08,a.lerp(z,.40),.690,.419,Color("#343c41"),true)
	shell(a.lerp(z,.40),a.lerp(z,.22),.419,.28,Color("#3b4347"),true)
	# Three cast thunder marks on the lip, separated by open bronze and real air.
	var rad_y:=axis.cross(Vector3.RIGHT).normalized()
	for angle in [PI*.19,PI*.79,PI*1.50]:
		var d:=Vector3.RIGHT*cos(angle)+rad_y*sin(angle)
		var v:Vector3=axis.cross(d).normalized()
		var p:Vector3=rim+axis*.052+d*.817
		tube(p-v*.069+d*.030,p-d*.037,.031,.028,5,Color("#597775"))
		tube(p-d*.037,p+v*.061+d*.030,.028,.030,5,Color("#769791"))
	for k in 12:
		var theta:=TAU*k/12
		var d:=Vector3(cos(theta),sin(theta)*.96,sin(theta)*.22)
		tube(a.lerp(z,.22)+d*.61,a.lerp(z,.78)+d*.846,.040,.053,5,EDGE)
	for sg in [-1,1]:
		var x:=float(sg)
		var prev:=Vector3(x*.62,.84,.17)
		var horn:=[Vector3(x*.89,.92,.28),Vector3(x*1.10,1.10,.33),Vector3(x*1.19,1.36,.32),Vector3(x*1.14,1.57,.28),Vector3(x*1.01,1.72,.20),Vector3(x*.84,1.76,.11),Vector3(x*.76,1.68,.04)]
		for j in horn.size():
			var p:Vector3=horn[j]
			tube(prev,p,.16-j*.019,.144-j*.019,7,Color("#966e51") if j<3 else Color("#bc9c71"))
			if j in [1,3]:tube(prev.lerp(p,.37),prev.lerp(p,.57),.170-j*.019,.167-j*.019,7,Color("#78604f"))
			prev=p
		var hub:=Vector3(x*.715,.90,.04)
		tube(hub,hub+Vector3(x*.10,0,0),.21,.19,8,IRON)
		tube(hub+Vector3(x*.101,0,0),hub+Vector3(x*.15,0,0),.096,.076,6,BRASS)
	_piece(root,"Horns")
	_begin()
	var c:=a.lerp(z,.31)
	tube(c,c+axis*.045,.365,.346,12,Color("#344348"))
	tube(c+axis*.047,c+axis*.055,.246,.230,8,Color("#567b7b"))
	var edge:=axis*.071
	for pair in [[Vector2(.00,.211),Vector2(-.113,.016)],[Vector2(-.113,.016),Vector2(.088,.032)],[Vector2(.088,.032),Vector2(-.02,-.20)]]:
		var v:Vector2=pair[0];var w:Vector2=pair[1]
		tube(c+Vector3(v.x,v.y,v.y*.24)+edge,c+Vector3(w.x,w.y,w.y*.24)+edge,.043,.039,5,Color("#acd8cd"))
	_piece(root,"Loaded")
	return root
