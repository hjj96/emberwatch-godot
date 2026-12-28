extends RefCounted
## The existing orbit owns aim and clearance. This layer only adds a small
## framing lead, a change of shot size and a short contact response.
var lead:=Vector2.ZERO
var zoom:=0.
var shift:=Vector3.ZERO
var roll:=0.
var impulse:=-10.
var energy:=0.
var direction:=Vector2.ZERO
var sign_side:=1.
var pitch_lift:=0.
var _nearby:=0.
var _last_check:=-1.

# In the shoulder view a close mob can fill the bottom of the frame.
# As a pack closes in, look down over it. Don't steer the player's aim.
func _pressure(g:Node3D) -> float:
	if g.now>=_last_check and g.now-_last_check<.10: return _nearby
	_last_check=g.now
	var count:=0.
	for enemy:Dictionary in g.siege.enemies:
		if enemy.hp<=0: continue
		var d:float=g.position_xz.distance_squared_to(enemy.at)
		if d<49.: count+=1.-smoothstep(8.,49.,d)
		if count>=5.: break
	_nearby=smoothstep(.72,5.,count)
	return _nearby

func close_frame(g:Node3D) -> float:
	# Leave vertical room for the card ribbon at close wheel settings.
	# Tie the height to the manual zoom, not to the start of placement.
	# Switching to a card must not move the ray through the reticle.
	if g.crew.local_player: return 0.
	return .96*(1.-smoothstep(4.5,g.DEFAULT_DISTANCE,g.distance))


func impact(g:Node3D) -> void:
	var kit:RefCounted=g.hero_kit
	impulse=g.now
	energy=[.65,.43,.58,.96][kit.weapon]
	if kit.move.get("last",false): energy*=1.33
	if kit.move.get("charged",false): energy*=1.15
	direction=Vector2.UP.rotated(-g.hero_motion.strike_yaw)
	sign_side=-1. if g.hero_motion.strike_style==&"rising" else 1.

func sample(g:Node3D,dt:float,snap:bool) -> void:
	var kit:RefCounted=g.hero_kit
	if snap or not kit.dynamic_camera or g.build.selected!="" or g.crew.local_player or g.hp<=0 or not g.watchtower.climb.is_empty():
		lead=Vector2.ZERO
		shift=Vector3.ZERO
		zoom=0.
		roll=0.
		pitch_lift=0.
		_last_check=-1.
		impulse=-10.
		return
	var travel:Vector2=g.pace
	var drive:=smoothstep(g.HERO_WALK_SPEED*g.arcade_horde.SPEED+.04,g.HERO_RUN_SPEED*g.arcade_horde.SPEED,travel.length())
	var pack:=0. if g.overhead else _pressure(g)
	var high:=minf(.30,maxf(0.,.86-float(g.pitch)))*pack
	pitch_lift=lerpf(pitch_lift,high,1.-exp(-dt*(6.8 if high>pitch_lift else 3.25)))
	var framing:=0. if g.overhead else close_frame(g)
	var target:=travel*(.047*drive if g.overhead else .076-.039*framing)
	var dash_age:float=g.now-kit.dash_start
	var surge:=smoothstep(.0,.055,dash_age)*(1.-smoothstep(.14,.46,dash_age))
	target+=kit.dash_direction*surge*.74
	var m:RefCounted=g.hero_motion
	var prepare:=0.
	if g.now<m.strike_end and not m.heavy:
		prepare=smoothstep(m.strike_from,m.strike_contact,g.now)*(1.-smoothstep(m.strike_contact,m.strike_end,g.now))
		prepare*=[.76,.46,.65,1.08][kit.weapon]
		target+=Vector2.UP.rotated(-m.strike_yaw)*prepare*.23
	var t:float=g.now-impulse
	var hit:=0.
	if t>=0. and t<.34:
		hit=energy*exp(-t*15.)*sin(t*38.+.87)
	var land_age:float=g.now-m.landing_at
	var land:float=m.landing_force*sin(clampf(land_age/.24,0.,1.)*PI)
	lead=lead.lerp(target,1.-exp(-dt*8.6))
	# Keep manual zoom and the automatic pack zoom independent. These are
	# additive over the base, never fed back into their own damping input.
	var wide:=.084*drive+.112*pack if not g.overhead else .0
	# A focal pulse on landing preserves the overhead build ray.
	var wanted:=wide+.083*surge-.052*prepare+.069*hit-.019*land
	zoom=lerpf(zoom,wanted,1.-exp(-dt*20.))
	var kick:=direction*(-.102*hit)+direction.orthogonal()*(.061*hit*sign_side)
	var settle:=0. if g.overhead else -.053*land
	shift=Vector3(lead.x+kick.x,settle+.068*hit-.14*framing*surge,lead.y+kick.y)
	var drift:float=m.bank*.039*drive
	roll=clampf(drift+.012*hit*sign_side+.011*kit.dash_direction.rotated(g.yaw).x*surge,-.021,.021)
