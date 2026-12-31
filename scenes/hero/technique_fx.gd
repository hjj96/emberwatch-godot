extends RefCounted
## World-space accents, batched into the existing melee mesh. Keep the last
## strike independent of the current weapon, including during a quick swap.
const T = preload("res://scenes/hero/techniques.gd")
const SIZE := preload("res://scenes/main_mode.gd").ACTOR_SCALE
const LIGHT := Color("fffbea")
const DUST := Color("e6b678")
const TRAIL_LIFE := .188
const LIMIT := 14
var track:Array[Vector3]=[]
var times:Array[float]=[]
var tint:=Color.WHITE
var at:=-10.
var weapon:=0
var finish:=false
var charged:=false
var origin:=Vector3.ZERO
var contact:=Vector3.ZERO
var forward:=Vector3.FORWARD
var side:=Vector3.RIGHT
var along:=0.
var half_angle:=0.
var extent:=0.

func clear() -> void:
	track.clear()
	times.clear()
	at=-10.

func step(stamp:float,p:Vector3,id:int) -> void:
	if not track.is_empty():
		if stamp-times[-1]>TRAIL_LIFE or track[-1].distance_squared_to(p)>4.:
			track.clear()
			times.clear()
		elif stamp-times[-1]<.011 or track[-1].distance_squared_to(p)<.0016:
			return
	if track.size()>=LIMIT:
		track.pop_front()
		times.pop_front()
	tint=T.TINT[id]
	track.append(p)
	times.append(stamp)

func hit(g:Node3D,impact:Dictionary) -> void:
	at=g.now
	weapon=g.hero_kit.weapon
	var move:Dictionary=g.hero_kit.move
	finish=move.get("last",false)
	along=move.reach
	half_angle=acos(float(move.get("cone",1.)))
	extent=move.get("width",move.get("radius",0.))
	charged=move.get("charged",false)
	var dir:=Vector2.UP.rotated(-g.hero_motion.strike_yaw)
	forward=Vector3(dir.x,0,dir.y)
	side=forward.cross(Vector3.UP)
	origin=Vector3(g.position_xz.x,g.ground(g.position_xz)+g.air,g.position_xz.y)
	var p:Vector2=impact.at
	contact=Vector3(p.x,g.ground(p)+impact.height,p.y)
	if finish and weapon==T.MAUL:
		p=g.position_xz+dir*float(move.center)
		contact=Vector3(p.x,g.ground(p)+.095,p.y)

func active(time:float) -> bool:
	while not times.is_empty() and time-times[0]>=TRAIL_LIFE:
		track.pop_front()
		times.pop_front()
	return track.size()>1 or (time>=at and time-at<_duration())

func _duration() -> float:
	if finish: return [.355,.308,.23,.49][weapon]
	return .195

func draw(fx:Node3D,time:float) -> void:
	if track.size()>1: _stream(fx,time)
	var t:float=(time-at)/_duration()
	if t<0. or t>=1.: return
	var color:Color=T.TINT[weapon]
	var fade:=(1.-t)*(1. if finish else .69)
	if weapon==T.SPEAR:
		# Keep the wake within the actual thrust lane.
		var to:=origin+forward*along+Vector3.UP*(.94*SIZE)
		var width:=extent*(.25+.65*t)
		for s:float in [-1.,1.]:
			var edge:=to-forward*((1.15+.77*t)*SIZE)+side*width*s
			_slash(fx,to,edge,Vector3.UP*((.052+.05*float(finish))*SIZE),color,fade)
		_slash(fx,to,origin+Vector3.UP*(.96*SIZE),side*(.075*SIZE),color,fade)
		_wake(fx,to,t,color,fade)
	elif weapon==T.SWORD and finish:
		for i in 3:
			_arc(fx,origin+Vector3.UP*((.48+i*.19)*SIZE),along*(.65+.25*t+i*.04),
				i*TAU/3.+t*2.08,1.97-.87*t,(.20-.11*t)*SIZE,color,fade)
	elif weapon==T.MAUL and finish:
		# A broken annulus starts at the hammer head, not at the hero's feet.
		var radius:=extent*(1.-.8*pow(1.-t,3.))
		var strength:=1.-smoothstep(.19,1.,t)
		_arc(fx,contact,radius,t*.40,TAU,(.36-.29*t)*SIZE,color,strength)
		_arc(fx,contact+Vector3.UP*(.17*SIZE),radius*(1.-.18*t),-.26,TAU,.16*SIZE,color,strength*.76)
		_outburst(fx,t,color,strength)
		for i in 9:
			var a:=i*TAU/9.
			var out:=forward.rotated(Vector3.UP,a)
			var tangent:=side.rotated(Vector3.UP,a)
			var p:=contact+out*radius*.86
			_slash(fx,p,p+(tangent*.193-out*(.49-.26*t))*SIZE,tangent*(.091*SIZE),color,fade)
			var q:=p+Vector3.UP*(sin(PI*t)*(.32+.45*absf(sin(i*3.74)))*SIZE)
			var h:=.14*(1.-t*.71)*SIZE
			var top:=q+Vector3.UP*h
			var base:=q-Vector3.UP*h
			fx._quad(q-tangent*h,top,q+tangent*h,base,Color(color,fade),
				Color(LIGHT,fade),Color(color,fade),Color(T.DARK[weapon],fade))
	else:
		# The axe blade ends about one metre ahead. Carry the cut from
		# the blade to the contact, within this particular strike's cone.
		var blade:=origin+Vector3.UP*(SIZE if not finish else .12)
		var reach:=clampf((contact-origin).dot(forward),.5*along,along)
		_arc(fx,blade,lerpf(reach,along,t),-half_angle,2.*half_angle,.12,color,fade*.76)
		if weapon==T.AXE:
			_slash(fx,contact,origin+(forward*1.6+Vector3.UP)*SIZE,side*.07,color,fade)
		if finish:
			var tip:=Vector3(contact.x,origin.y+.11,contact.z)
			for i in range(-2,3):
				var s:=forward.rotated(Vector3.UP,i*.5*half_angle)
				var high:=tip+(Vector3.UP*(1.71+absf(cos(i*1.4))*.95)+s*t*.64)*SIZE
				_slash(fx,high,tip+s*(.31*SIZE),side*(.139*SIZE),color,fade*.9)
		for i in range(-2,3):
			var dir:=forward.rotated(Vector3.UP,i*.5*half_angle)
			var tip:=contact+(dir*(.41+1.03*t)+Vector3.UP*(.27+.54*sin(i*8.14))*t)*SIZE
			_slash(fx,tip,contact+dir*(.22*SIZE),Vector3.UP*((.067 if finish else .038)*SIZE),color,fade)
	if charged:
		_arc(fx,origin+Vector3.UP*(.16*SIZE),(.79+t*1.38)*SIZE,-1.23,2.46,.17*SIZE,Color("ffb849"),fade)

# Elongated pressure waves around the moving point, open in the middle so
# the actual weapon and direction of the thrust stay legible in a line.
func _wake(fx:Node3D,to:Vector3,t:float,color:Color,fade:float) -> void:
	var size:=extent*.87
	var start:=origin+(forward*.74+Vector3.UP*1.05)*SIZE
	for k in 2:
		var last:=start
		var prev:=Vector3.ZERO
		for i in range(1,21):
			var u:=float(i)/20.
			var out:=side.rotated(forward,PI*k+TAU*(u*.96-.28*t))
			var curve:=sin(PI*u)*size
			var p:=start.lerp(to,u)+out*curve*(.78+t*.25)+Vector3.UP*.36*curve
			var edge:=out*curve*.26
			fx._quad(last-prev,p-edge,p,last,Color(color,0.),Color(color,0.),Color(color,fade),Color(color,fade))
			fx._quad(last,p,p+edge*.34,last+prev*.34,Color(LIGHT,fade),Color(LIGHT,fade),Color(color,fade*.66),Color(color,fade*.66))
			last=p
			prev=edge

# Tall, short-lived faults mark the slam even when the head is hidden
# behind the front rank. Shards fan out and fall on a parabolic arc.
func _outburst(fx:Node3D,t:float,color:Color,alpha:float) -> void:
	var rise:=4.*t*(1.-t)
	for i in 12:
		var a:=TAU*i/12.+.19
		var out:=forward.rotated(Vector3.UP,a)
		var across:=side.rotated(Vector3.UP,a)
		var high:=(1.52+.96*absf(sin(i*3.888)))*SIZE
		var small:=contact+out*(.4*SIZE)
		var edge:=contact+out*(extent*(.30+t*.65))+Vector3.UP*high*rise
		var shard:=(.17-.09*t)*(.81+.22*sin(i*1.75))*SIZE
		var tip:=edge+out*shard+Vector3.UP*(shard*2.1)
		var base:=edge-out*shard-Vector3.UP*(shard*1.54)
		var width:=across*shard
		var wash:=Color(T.DARK[T.MAUL],alpha*.75)
		fx._quad(edge-width,tip,edge+width,base,wash,Color(LIGHT,alpha),Color(color,alpha),wash)
		fx._feather(tip,edge+width,base,Color(LIGHT,alpha),Color(color,alpha))
		if t<.69:
			_slash(fx,tip,small,width*1.12,color,alpha*.76*(1.-smoothstep(.41,.69,t)))
		if i%2==0 and t<.44:
			var charge:=1.-smoothstep(.11,.44,t)
			var knee:=small+(out*.45+Vector3.UP*.85-across*.27)*SIZE
			var shoulder:=knee+(Vector3.UP*.33+across*.42)*SIZE
			var end:=shoulder+Vector3.UP*(high*.7)+(out*(.49+t)+across*.15)*SIZE
			_slash(fx,small,knee,width*.57,color,charge)
			_slash(fx,knee,shoulder,Vector3.UP*(.093*SIZE),color,charge)
			_slash(fx,shoulder,end,width*.65,color,charge)

func _stream(fx:Node3D,time:float) -> void:
	for i in range(1,track.size()):
		var p:=track[i-1]
		var q:=track[i]
		var a:=1.-(time-times[i-1])/TRAIL_LIFE
		var b:=1.-(time-times[i])/TRAIL_LIFE
		var across:=(q-p).normalized().cross(Vector3.UP)
		for sign_side:float in [-1.,1.]:
			var left:=p+across*(.53+.45*(1.-a))*sign_side+Vector3.UP*(.19+.23*a)
			var right:=q+across*(.53+.45*(1.-b))*sign_side+Vector3.UP*(.19+.23*b)
			var rise:=Vector3.UP*.28
			fx._quad(left,right,right+rise*b,left+rise*a,Color(tint,a*.76),Color(tint,b*.76),Color(tint,0),Color(tint,0))
			var lip:=across*sign_side*.12
			fx._quad(left-lip*a,right-lip*b,right,left,Color(tint,0),Color(tint,0),Color(LIGHT,b),Color(LIGHT,a))
		var toe:=across*.25
		fx._quad(p+toe,q+toe,q-toe,p-toe,Color(DUST,a*.29),Color(LIGHT,b*.39),Color(DUST,b*.29),Color(DUST,0))
		var side_step:=across*(.48 if i%2==0 else -.42)
		var fleck:=p+side_step*1.55+Vector3.UP*(1.-a)*.74
		_slash(fx,fleck,p+side_step,across*.084,DUST,a*.88)

func _slash(fx:Node3D,tip:Vector3,tail:Vector3,width:Vector3,ink:Color,alpha:float) -> void:
	var p:=tail.lerp(tip,.68)
	fx._quad(tail,p+width,tip,p-width,Color(ink,0),Color(ink,alpha*.8),Color(LIGHT,alpha),Color(ink,alpha*.7))

func _arc(fx:Node3D,p:Vector3,r:float,start:float,sweep:float,w:float,ink:Color,alpha:float) -> void:
	var n:=ceili(sweep*7.)
	var a:=forward.rotated(Vector3.UP,start)
	var previous:=0.
	for i in range(1,n+1):
		var u:=float(i)/n
		var b:=forward.rotated(Vector3.UP,start+sweep*u)
		var strength:=alpha if sweep>=TAU else alpha*sin(PI*u)
		var core:=Color(ink,0)
		fx._quad(p+a*(r-w),p+b*(r-w),p+b*r,p+a*r,core,core,Color(ink,strength),Color(ink,previous))
		fx._quad(p+a*r,p+b*r,p+b*(r+.048),p+a*(r+.048),Color(LIGHT,previous),Color(LIGHT,strength),core,core)
		a=b
		previous=strength
