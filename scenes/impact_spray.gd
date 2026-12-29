extends RefCounted
## The same physical cues for the two sides. Debris is part of its existing
## impact clip, so a volley allocates no particle nodes, timers or RNG calls.
const FX = preload("res://scenes/forge_fx_canvas.gd")
const Shape = FX.Shape
const UP := Vector3.UP

# The core narrows towards the tail. Both endpoints are samples from the
# flight path so the glow cannot extend through the target or behind a wall.
static func tracer(fx: FX, head: Vector3, tail: Vector3, width: float, tint: Color) -> void:
	if fx.crowded:
		fx._streak(head,tail,width*.72,tint,.72)
		return
	var mid := head.lerp(tail,.44)
	fx._streak(head,mid,width,tint,.93)
	fx._streak(mid.lerp(head,.12),tail,width*.54,tint,.59)
	fx._streak(head,head.lerp(mid,.72),width*.34,FX.PEARL,.81)

# A short, coloured reflection on the ground and nearby actors. All hits
# compete for the same one impact light, even in the middle of a barrage.
static func flash(fx: FX, p: Vector3, tint: Color, sec: float, size: float) -> void:
	if sec>=.16: return
	var heat:=1.-smoothstep(.012,.16,sec)
	fx._illuminate(FX.LightSlot.IMPACT,p+UP*.47,tint,1.96*size*heat,3.35*size)
	if fx.crowded: return
	var center:=p+fx.view.z*.19
	var ray:=fx.view.x.rotated(fx.view.z,.24)*size*(.58+sec*4.)
	fx._ribbon(center-ray,center+ray,.44*size,tint,.95*heat)
	fx._streak(center-ray*.47,center+ray*.47,.13*size,FX.PEARL,heat)

# Fast splinters spin away from contact, followed by a single low bounce.
# The moving skirt of dust is emitted on the first landing, not in mid-air.
static func stone(fx: FX, p: Vector3, ground: Vector3, size: float, t: float) -> void:
	var n:=2 if fx.crowded else 6
	var seed:=p.x*.73+p.z*.47
	for i in n:
		var dir:=fx._dir(seed+i*2.4)
		var beat:=.54+.08*(i%4)
		var u:=minf(1.,t/beat)
		var bounce:=clampf((t-beat)/.21,0.,1.)
		var lift:=size*(u*(1.-u)*(2.6+.81*(i%3))+.62*bounce*(1.-bounce))
		var dist:=size*(.89+.27*(i%3))
		var tip:=p+dir*dist*(.15+.85*u+.19*bounce)+UP*lift
		var landed:=p.y-ground.y<1.65
		tip.y+=((ground.y-p.y)*u*u if landed else -1.66*t*t)
		var chip:=size*(.9+.26*(i%2))*(1.-smoothstep(.65,1.,t))
		var axis:=Basis(dir,t*9.+i)*Basis(UP,2.4*i)
		var tint:=Color("786356") if i%2 else Color("bca189")
		fx._draw_part(Shape.BLOCK,tip,Vector3(.16,.11,.29)*chip,tint,axis)
		if fx.crowded: continue
		if u<1.:
			fx._streak(tip,tip-(dir*.33+UP*(.51-u))*size,.12,Color("efd7a6"),.6*(1.-u))
		elif landed:
			var dust:=ground+dir*dist+UP*(.06+.25*bounce)
			fx._mist(dust,size*(.39+.81*bounce),Color("d7b592"),.68*sin(PI*bounce))

# A drop points along the tangent of its parabola, then breaks into a small
# ripple on the ground. Elevated targets shed falling beads instead.
static func venom(fx: FX, p: Vector3, ground: Vector3, tint: Color, size: float, t: float) -> void:
	var n:=2 if fx.crowded else 5
	for i in n:
		var dir:=fx._dir(i*2.4+p.x*.73)
		var dist:=size*(.93+.26*(i%3))
		var u:=t/(.62+.077*(i%4))
		var height:=size*(2.63+.7*(i%3))
		var landed:=p.y-ground.y<1.65
		var drop:=ground.y-p.y if landed else -1.84
		var tip:=p+dir*dist*u+UP*(height*u*(1.-u)+drop*u*u)
		if landed and u>=1.:
			var ripple:=clampf((u-1.)*2.5,0.,1.)
			fx._wave(ground+dir*dist,size*(.06+.27*ripple),tint,.81*(1.-ripple))
			continue
		if tip.y<ground.y: continue
		var v:=(dir*dist+UP*(height*(1.-2.*u)+2.*drop*u)).normalized()
		var bead:=size*(.14+.063*(i%3))*(1.-smoothstep(.69,1.,t))
		fx._rod(tip-v*bead*1.36,tip+v*bead*.52,bead,tint,Shape.DROPLET)
		if not fx.crowded:
			fx._orb(tip+fx.view.z*bead*.45,bead*.29,FX.PEARL)
			fx._streak(tip,tip-v*bead*2.42,bead*1.48,tint,.72)

# A second, shorter fork leaves the first flash. The arc endpoints stay
# local to the struck unit, never suggesting another chain-damage victim.
static func discharge(fx: FX, p: Vector3, tint: Color, size: float, sec: float) -> void:
	if sec>=.26: return
	var fade:=1.-smoothstep(.06,.26,sec)
	var phase:=floorf(sec*17.)
	for i in (1 if fx.crowded else 3):
		var ray:=fx._dir(p.z*.48+i*2.09+phase*.23)
		var tip:=p+(ray+UP*(.47-.36*i))*size*(.52+minf(sec,.11)*5.1)
		fx._arc(p,tip,.067*fade,tint,sec)
		fx._streak(p,tip,.26*size,tint,.67*fade)
		if not fx.crowded:
			var fork:=tip+(ray.cross(UP)*.38+UP*.21)*size
			fx._rod(tip.lerp(p,.32),fork,.034*fade,FX.PEARL,Shape.CONE)
			fx._orb(tip,.1*fade,FX.PEARL)
