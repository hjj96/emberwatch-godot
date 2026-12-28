extends RefCounted
## Short readable signatures on the recipients of a boss ability. Start on
## bossGrant, even if the caster is killed before the next rendered frame.
const Canvas = preload("res://scenes/forge_fx_canvas.gd")
const Shape = Canvas.Shape
const UP := Vector3.UP
const WHITE := Color("fff8df")
var fx: Canvas

func receive(battle: Node3D, source: Vector3, target: Dictionary, power: Array) -> void:
	if not battle.g.battle_forge: return
	fx=battle.g.battle_forge.combat.fx
	if not fx.visible_fx: return
	var tower: bool=power[0]=="eclipse"
	var where: Vector3=battle._muzzle(target,1.3) if tower else battle._world(target.at,1.)
	fx._cue(Canvas.Layer.AREA,_paint,.78,{"src":source+UP*1.3,"at":where,"actor":null if tower else target.node,
		"tone":power[3],"kind":power[0]})

func _paint(c: Dictionary, u: float, sec: float) -> void:
	var p: Vector3=c.at
	if is_instance_valid(c.actor): p=c.actor.global_position+UP
	var tint: Color=c.tone
	var ground:=fx._ground(p)
	var fade:=1.-smoothstep(.32,1.,u)
	var open:=1.-pow(1.-u,3.)
	var hot:=tint.lerp(WHITE,.6*fade)
	# A brief arc identifies the caster. The seal stays on a moving ally.
	if u<.29:
		var middle:=p.lerp(c.src,.5)+UP*.45
		var light:=.66*(1.-u/.29)
		fx._streak(c.src,middle,.13,tint,light)
		fx._streak(middle,p,.13,tint,light)
	fx._halo(p,2.12,tint,.48*fade)
	fx._wave(ground,.48+.67*open,tint,fade)
	if fx.crowded: return
	match c.kind:
		"rebirth":
			# Ghost lights spiral upward into a second halo.
			for i in 3:
				var axis:=fx._dir(6.*u+i*TAU/3.)
				var tip:=ground+UP*(.24+2.*u)+axis*(.74-.42*open)
				fx._ribbon(tip-UP*.69+axis.rotated(UP,.78)*.36,tip,.31,tint,fade)
				fx._orb(tip,.16*fade,hot)
			fx._wave(ground+UP*(.24+2.*u),.73-.3*open,tint,fade)
		"shell":
			for i in 6:
				var axis:=fx._dir(i*TAU/6.+sec*.75)
				var plate:=p+axis*(.96-.23*open)
				var face:=Basis(Quaternion(Vector3.BACK,axis))
				fx._draw_part(Shape.GEM,plate,Vector3(.41,.72,.15)*fade,tint,face)
				fx._streak(plate+UP*.38,plate-UP*.12,.084,WHITE,fade)
		"sap":
			for i in 5:
				var axis:=fx._dir(i*TAU/5.-sec)
				var root:=ground+axis*.46
				var tip:=root+UP*(1.44+.5*sin(i*4.))*open+axis*.38*open
				fx._rod(root,tip,.052*fade,tint)
				fx._rod(tip,tip+(.31*axis+.29*UP)*fade,.22*fade,hot,Shape.GEM)
		"eclipse":
			var disk:=p+UP*(.68+.75*open)
			var size:=(.24+.39*open)*fade
			fx._orb(disk,1.77*size,Color("201634"))
			fx._wave(disk,size,tint,fade,fx.view.z)
			fx._halo(disk+fx.view.x*size,1.05,hot,fade)
		"tide":
			for i in 3:
				var t:=fposmod(u+i/3.,1.)
				fx._wave(ground+UP*(1.35*t),1.05-.46*t,hot,fade*sin(PI*t))
			fx._mist(ground+UP*.16,2.26,tint,.58*fade)
		"charge":
			var d:=Vector3(p.x,0,p.z).direction_to(Vector3.ZERO)
			if d.is_zero_approx(): d=Vector3.FORWARD
			for i in 3:
				var tip:=ground+d*(1.2*open-.52*i)
				for side in [-1,1]:
					fx._streak(tip,tip-d*.46+d.cross(UP)*.61*side,.15,hot,fade)
		"frost":
			for i in 7:
				var axis:=fx._dir(i*TAU/7.)
				var root:=ground+axis*.66
				var shard:=root+axis*.34+UP*(1.4+.52*sin(i*5.))*open*fade
				fx._rod(root,shard,.42*fade,tint,Shape.CRYSTAL)
				fx._halo(shard,.38,hot,fade)
		"embers":
			for i in 5:
				var axis:=fx._dir(i*TAU/5.+sec)
				var fire:=ground+axis*.58
				var tongue:=fire+UP*(1.45+.57*sin(i*5.+sec*6.))*fade+axis*.18
				fx._rod(fire,tongue,.58*fade,tint,Shape.FLAME_JET)
				fx._streak(tongue,tongue+UP*.32,.072,hot,fade)
