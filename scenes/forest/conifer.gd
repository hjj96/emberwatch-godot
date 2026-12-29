extends "res://scenes/forest/wood_mesh.gd"
## Folded groups of needles, with breaks between the whorls. Shape and
## pigment are chosen once per mesh. The shader varies each planted copy.
enum Form { SPRUCE, FIR, CROOKED, SAPLING }
# Height of the skirt, length and number of boughs.
const TIERS := [
	[[.21,.86,5],[.315,1.,6],[.406,.94,5],[.517,.78,5],[.627,.67,4],[.74,.47,4],[.834,.34,3]],
	[[.305,.97,5],[.399,.91,5],[.502,1.,5],[.606,.815,5],[.719,.625,4],[.823,.48,4],[.894,.30,3]],
	[[.32,.71,4],[.475,.92,6],[.581,1.,6],[.663,.84,5],[.773,.625,5],[.847,.51,4]],
	[[.235,.66,5],[.345,1.,6],[.48,.86,5],[.61,.71,5],[.737,.555,4],[.837,.38,4]],
]
# The notches between the two side sprays and the hanging centre tip
# are deliberately deeper in plan, so they read from the overhead camera.
const LOBE := [
	Vector3(.02,.99,0.),
	Vector3(.58,.035,-.56),
	Vector3(.565,.16,-.32),Vector3(.85,-.017,-.385),
	Vector3(.754,.081,-.169),Vector3(1.,-.095,0.),
	Vector3(.74,.11,.152),Vector3(.805,.009,.38),
	Vector3(.515,.165,.343),Vector3(.581,.032,.58),
]
const LOBE_FAR := [0,1,3,5,7,9]
var form:Form
var crown:float
var curve:Vector3

func configure(h:float,radius:float,pattern:Form,key:int) -> void:
	height=h
	crown=radius
	form=pattern
	rng.seed=18038+key*413
	curve=ray(rng.randf()*TAU)*(.285 if form==Form.CROOKED else .11)*radius

func spine(u:float) -> Vector3:
	var t:=smoothstep(.2,.92,u)
	return Vector3.UP*height*u+curve*(t*1.41-.42*sin(t*PI*1.56))

func trunk(radius:float,roots:=true,leader:=false) -> void:
	var start:=_points.size()
	const N:=8
	var profiles: Array=[[.38,.54],[.6,.41],[.81,.18],[.975,.05]] if leader else [
		[soil/height,1.58],[.045,1.32],[.166,1.04],[.356,.878],[.669,.54],[.969,.057]]
	var tones: Array=[.49,.809,.976,1.07,.89,.76]
	var bark:=Color("#8b5838") if form==Form.CROOKED else Color("#825039")
	for j in profiles.size():
		var u:float=profiles[j][0]
		var at:=spine(u)
		if j==0 and not leader:at.y=soil
		for i in N+1:
			var a:=TAU*float(i)/N
			var d:=ray(a+.22*u+.07*sin(8.*u))
			var r:float=profiles[j][1]*radius*(1.+.059*sin(a*3.+1.1))
			if j<2 and not leader:r+=.06*maxf(0.,cos(4.*a))
			var sap:=smoothstep(.05,.95,absf(sin(a*2.7+.26)))
			var col:=bark.lerp(Color("#bb7645"),sap*.62)*float(tones[j])
			if j<3 and not leader:
				col=col.lerp(Color("#566139"),smoothstep(.1,.8,d.z)*(.8-.22*j))
			point(at+d*r,d+Vector3.UP*(.33 if j<2 else .06),col,Vector2(float(i)/N,fposmod(.08+.89*u,.999)),BARK)
			if i==0 or j==0: continue
			var k:=start+j*(N+1)+i
			tri(k-N-2,k-N-1,k)
			tri(k-N-2,k,k-1)
	if leader:return
	if roots: _foot(radius)
	# Dry forks emerge below the living crown. The low contact zone stays clear.
	var a:=rng.randf()*TAU
	for i in (4 if form==Form.FIR else 2):
		var u:=float(TIERS[form][0][0])+.016+.034*i
		var d:=ray(a+2.32*i)
		var pin:=spine(u)
		var end:=pin+d*crown*rng.randf_range(.41,.69)+Vector3.UP*.135
		limb(pin,end,.072,.036,bark,true)
		if i==0:limb(pin.lerp(end,.69),end+Vector3.UP*.18-d*.044,.045,.02,bark,true)

func _foot(r:float) -> void:
	for i in 5:
		var arm:=ray(i*TAU/5.+.14*sin(i*8.))
		var toe:=arm*(r*rng.randf_range(2.07,2.7))
		limb(arm*r*.63+Vector3.UP*.21,toe-Vector3.UP*.043,r*.75,.04,Color("#714331"))
		if i%2==0:
			tuft(toe*.69+Vector3.UP*.07,Vector3(.196,.105,.164),Color("#849947"),MOSS,6)
		if i%3==0:
			var fringe:=Vector3(arm.z,0.,-arm.x)
			spray(arm*.249+Vector3.UP*.075,arm*.35+Vector3.UP*.25,fringe*.4,
					arm*.25+Vector3.UP,Color("#88ab55"),SPRIG,.18)
	# Bracket fungi on the shady side of some trunks.
	if rng.randf()<.47:
		var shelf:=rng.randf()*TAU
		for i in 3:
			var s:=.116-.023*i
			var d:=ray(shelf+.48*i)
			var p:=d*(r*1.17+.036)+Vector3.UP*(.43+.094*i)
			tuft(p,Vector3(s,.039,s),Color("#eb9947"),CONE,6)

func crown_mesh() -> void:
	var table:Array=TIERS[form]
	var offset:=rng.randf()*TAU
	var lower:=Color("#174443")
	var upper:=Color("#53a36d")
	if form==Form.FIR:
		lower=Color("#234760")
		upper=Color("#57a795")
	elif form==Form.CROOKED or form==Form.SAPLING:
		lower=Color("#214838")
		upper=Color("#89ad57")
	for level in table.size():
		var row:Array=table[level]
		var u:float=row[0]
		var n:int=row[2]
		var radius:=crown*float(row[1])
		var length:=height*float(table[level+1][0]-u) if level+1<table.size() else height*(.974-u)
		var apex:=length*1.39 if level+1<table.size() else length
		offset+=rng.randf_range(1.48,2.755)
		var stain:=lower.lerp(upper,smoothstep(.04,1.,u))
		for j in n:
			var a:=offset+(float(j)+rng.randf_range(-.145,.145))*TAU/n
			var h:=u+rng.randf_range(-.036,.037)
			var base:=spine(h)
			var r:=radius*rng.randf_range(.795,1.13)
			var stagger:=.82+.37*rng.randf()
			if form==Form.CROOKED:
				r*=.98+.27*sin(a+1.63*level)
				base+=curve*.36*sin(1.44*level)
			var tip:=Vector3.UP*(apex*stagger)
			if level==table.size()-1:tip=spine(.971)-base
			else:tip.y=minf(tip.y,height*.968-base.y)
			var accent:=rng.randf_range(.86,1.17)
			var width:=radius*(1.025+.68*(6./n-.88))
			var cones:=j==0 and level<3 and rng.randf()<.48
			_spray(base,tip,ray(a),r,width,stain*accent,cones)
	_leader(upper)

func _spray(base:Vector3,tip:Vector3,d:Vector3,r:float,w:float,pigment:Color,cones:bool) -> void:
	var across:=Vector3(-d.z,0.,d.x)
	var bend:=rng.randf_range(-.18,.18)
	var spread:=rng.randf_range(.8,1.14)*w
	var bow:=rng.randf_range(.032,.16)
	if form==Form.FIR: bow+=.147
	elif form==Form.SPRUCE:bow-=.054
	var ridge:=base+tip*.44+d*.407*r+across*bend*r*.48
	var normal:=(Vector3.UP*r+d*tip.y).normalized()
	var kind:=NEEDLES if rng.randf()>.35 else NEW_GROWTH
	var hub:=point(ridge,normal,pigment*1.04,Vector2(.417,.5),kind,.24)
	var low:=point(base+d*.35*r-tip*.115,Vector3.DOWN,pigment*.48,Vector2(.37,.5),kind,.23)
	var points:=PackedInt32Array()
	for i in LOBE.size():
		var l:Vector3=LOBE[i]
		var end:=i%2==1
		var edge:=absf(l.z)*1.43
		var p:=base+tip*l.y+d*l.x*r+across*(l.z*spread+l.x*bend*r)
		p.y+=r*(bow*l.x*l.x+rng.randf_range(-.053,.052)*l.x)
		if i==0:p=base+tip
		var ink:=pigment*(.715+.435*l.x-.105*edge)
		var face:=normal+across*l.z*1.45
		if end:
			ink=ink.lerp(Color("#a2d575"),.115+.07*rng.randf())
			face+=d*.34
		var uv:=Vector2(l.x,.5+l.z*.84)
		var flex:=l.x*l.x
		points.append(point(p,face,ink,uv,kind,flex))
		point(p,(p-base).normalized()*.44-Vector3.UP*.95,ink*.796,uv,kind,flex)
		if i==5 and cones:
			var head:=ridge.lerp(p,.59)
			spray(head,p-head+d*.142-Vector3.UP*.172,across*w*.48,normal,pigment,SPRIG,.95)
			for j in 2:
				var pos:=p-d*.134+across*(.065 if j==0 else -.052)
				pos.y-=.013+.034*j
				tuft(pos,Vector3(.059,.124,.063),Color("#aa6639"),CONE,4,.79)
	for i in LOBE.size():
		var a:=points[i]
		var b:=points[(i+1)%LOBE.size()]
		tri(hub,a,b,false)
		tri(low,b+1,a+1,false)
	for i in LOBE_FAR.size():
		var a:=points[LOBE_FAR[i]]
		var b:=points[LOBE_FAR[(i+1)%LOBE_FAR.size()]]
		reduced(hub,a,b)
		reduced(low,b+1,a+1)

func _leader(color:Color) -> void:
	var top:=point(spine(1.),Vector3.UP,color.lerp(Color("#c5db74"),.4),Vector2(.99,.5),NEW_GROWTH,1.)
	var bottom:=point(spine(.817),Vector3.DOWN,color*.56,Vector2(.3,.5),NEEDLES)
	for i in 10:
		var d:=ray(TAU*i/10.)
		var notch:=float(i%2)
		var p:=spine(.866+notch*.048)+d*crown*(.21-.11*notch)
		point(p,d+Vector3.UP*.35,color*(1.015-.23*notch),Vector2(.15,notch),NEW_GROWTH,.62)
	for i in 10:
		var j:=bottom+1+i
		var k:=bottom+1+(i+1)%10
		tri(top,j,k)
		tri(bottom,k,j)
