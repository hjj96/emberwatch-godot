extends "res://scenes/valhalla_salute_art.gd"
## Hanging woven crown on a tilting longship frame. Only three drawables.
func make() -> Node3D:
	var root:=Node3D.new()
	root.name="WaspJarl"
	paint=StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo=true
	paint.vertex_color_is_srgb=true
	_begin()
	for side in [-1,1]:
		var x:=float(side)*.57
		tube(Vector3(x,.16,-.72),Vector3(x,.16,.68),.16,.19,6,TAR)
		tube(Vector3(x,.16,-.65),Vector3(x,1.19,.05),.13,.14,6,OAK)
		tube(Vector3(x,.16,.58),Vector3(x,1.19,.05),.14,.11,6,WOOD)
		tube(Vector3(x,1.00,-.05),Vector3(x,1.20,.05),.17,.16,6,IRON)
		tube(Vector3(x,.75,.30),Vector3(x*1.52,1.31,.51),.21,.06,4,ICE,PI/4)
		tube(Vector3(x,.65,.23),Vector3(x*1.38,.96,.80),.16,.045,4,Color("#8eaaa0"),PI/4)
	tube(Vector3(-.69,.55,.09),Vector3(.69,.55,.09),.18,.18,4,WOOD)
	tube(Vector3(-.77,1.17,.06),Vector3(.77,1.17,.06),.16,.16,8,BRASS)
	_piece(root,"Runners")
	_begin()
	tube(Vector3(0,.66,.80),Vector3(0,1.50,-.49),.17,.12,6,TAR)
	tube(Vector3(0,.67,.91),Vector3(0,.62,.56),.28,.31,8,IRON)
	for side in [-1,1]:
		var x:=float(side)
		tube(Vector3(0,1.45,-.43),Vector3(x*.43,1.65,-.69),.10,.09,6,WOOD)
		tube(Vector3(x*.43,1.65,-.69),Vector3(x*.47,1.88,-.75),.11,.055,6,BRASS)
	_piece(root,"Horns")
	_begin()
	var z:=-.63
	var h:=1.52
	var radii:=[.22,.42,.49,.48,.41,.26,.13]
	for i in 6:
		var y:=h+i*.115
		var m:=Color("#ce9d45") if i%2==0 else Color("#e8bf66")
		tube(Vector3(0,y,z),Vector3(0,y+.115,z),radii[i],radii[i+1],10,m,PI/10)
		tube(Vector3(0,y+.07,z),Vector3(0,y+.10,z),lerpf(radii[i],radii[i+1],.62)+.012,lerpf(radii[i],radii[i+1],.84)+.012,10,Color("#a57338"),PI/10)
	tube(Vector3(0,1.79,-1.03),Vector3(0,1.79,-1.12),.155,.146,6,TAR)
	tube(Vector3(0,1.79,-1.12),Vector3(0,1.79,-1.126),.079,.077,6,Color("#e4be66"))
	for k in 3:
		var a:=TAU*k/3+.21
		var p:=Vector3(cos(a)*.21,2.13,z+sin(a)*.21)
		tube(p,p+Vector3(cos(a)*.15,.23,sin(a)*.15),.075,.012,4,BRASS)
	_piece(root,"Loaded")
	return root
