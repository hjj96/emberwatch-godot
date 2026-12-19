extends Node3D
## Values are accepted HP deltas; the bounded pool owns presentation only.
## Labels live in 3D and leave depth testing on, including overhead mode.
const FACE: Font = preload("res://assets/ember-hewn.ttf")
const NUMERALS: Font = preload("res://assets/ember-pop.ttf")
const CROWN_CLEARANCE := .66
const INK_WIDTH := 10
const LIMIT := 24
const EMBERS := 6
const FONT_SIZE := 68
const LANES := [0.0,-1.0,1.0,-1.8,1.8]
const STRIKE := &"strike"
const HEAVY := &"heavy"
const SUPPORT := &"support"
const INCOMING := &"incoming"
const CRUSH := &"crush"
const IVORY := Color("#fff3d5")
const AMBER := Color("#ffcc68")
const DROP := Color("#efa79a")
const GRIT := Color("#2b1721")
const STAMP_FLASH := Color("#fff9e7")
const CHIP_LIFE := .31

class Slug:
	var mark: Label3D
	var target: StringName
	var mode: StringName
	var anchor: Vector3
	var first := -20.0
	var last := -20.0
	var until := -20.0
	var amount := 0
	var rank := 0
	var ordinal := 0
	var splay := 0.0
	var tier := 0.0

class Chisel:
	var mark: Label3D
	var index := -1
	var ordinal := -1
	var birth := -20.0
	var turn := 1.0

var slugs: Array[Slug]=[]
var chips: Array[Chisel]=[]
var by_target: Dictionary={}
var ordinal := 0

func setup() -> void:
	for i in LIMIT:
		var s:=Slug.new()
		s.mark=_glyph(NUMERALS,FONT_SIZE,INK_WIDTH)
		slugs.append(s)
	for i in EMBERS:
		var c:=Chisel.new()
		c.mark=_glyph(FACE,54,4)
		c.mark.text="✦"
		chips.append(c)

func _glyph(face:Font, size: int, stroke: int) -> Label3D:
	var word:=Label3D.new()
	word.name="CarvedGlyph"
	word.font=face
	word.font_size=size
	word.outline_size=stroke
	word.billboard=BaseMaterial3D.BILLBOARD_DISABLED
	word.no_depth_test=false
	word.shaded=false
	word.double_sided=false
	word.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	word.pixel_size=.007
	word.hide()
	add_child(word)
	return word

func clear() -> void:
	for s in slugs:
		s.until=-20.0
		s.mark.hide()
	for c in chips:
		c.index=-1
		c.mark.hide()
	by_target.clear()

static func _rank(mode: StringName) -> int:
	match mode:
		CRUSH,INCOMING: return 5
		HEAVY: return 4
		STRIKE: return 3
		_: return 1

static func _heavy(mode: StringName) -> bool:
	return mode==HEAVY or mode==CRUSH

static func _mergeable(a: StringName, b: StringName) -> bool:
	return a==b or ((a==STRIKE or a==SUPPORT) and (b==STRIKE or b==SUPPORT))

static func _color(mode: StringName) -> Color:
	if mode==INCOMING or mode==CRUSH: return DROP
	return AMBER if mode==HEAVY else IVORY

static func _life(mode: StringName) -> float:
	return .94 if _heavy(mode) else .71 if mode==SUPPORT else .82

func _vacate(s: Slug, index: int) -> void:
	if int(by_target.get(s.target,-1))==index: by_target.erase(s.target)
	s.until=-20.0
	s.mark.hide()

func _slot(now: float, rank: int) -> int:
	var found:=-1
	var worst:=-INF
	for i in slugs.size():
		var s:=slugs[i]
		if s.until<=now: return i
		var age:=now-s.first
		# Protect readable direct/received hits from a background volley.
		if rank<s.rank or (s.rank==rank and age<.19) or age<.06: continue
		var score:=age+(rank-s.rank)*1.25
		if score>worst:
			worst=score
			found=i
	return found

func _etch(index: int, now: float) -> void:
	for c in chips:
		if c.index>=0 and now-c.birth<CHIP_LIFE: continue
		c.index=index
		c.ordinal=slugs[index].ordinal
		c.birth=now
		c.turn=-1.0 if c.ordinal%2==0 else 1.0
		c.mark.hide()
		return

## Travel/damage are settled by the caller before entering this method.
## A rare large volley may be suppressed by design; it never invents or
## modifies numbers already accepted.
func push(target: StringName, p: Vector3, dealt: int, mode: StringName, now: float,
		observer: Vector2, camera: Camera3D) -> bool:
	if dealt<=0 or target==&"" or not p.is_finite() or not is_instance_valid(camera): return false
	var far:=maxf(23.0,camera.size*.72) if camera.projection==Camera3D.PROJECTION_ORTHOGONAL else 24.0
	if _rank(mode)==1: far*=.75
	if observer.distance_squared_to(Vector2(p.x,p.z))>far*far: return false
	if camera.is_position_behind(p): return false
	var screen:=camera.get_viewport().get_visible_rect()
	var pad:=clampf(screen.size.y*.12,28.0,98.0)
	if not screen.grow(pad).has_point(camera.unproject_position(p)): return false
	var rank:=_rank(mode)
	var existing:=int(by_target.get(target,-1))
	if existing>=0:
		var s:=slugs[existing]
		if s.until>now and _mergeable(s.mode,mode) and now-s.last<=.147 and now-s.first<=.30 and p.distance_squared_to(s.anchor)<5.0:
			s.amount+=dealt
			s.last=now
			if rank>s.rank:
				s.rank=rank
				s.mode=mode
			s.until=maxf(s.until,now+_life(s.mode)*.67)
			s.mark.text=str(s.amount)
			return true
	var i:=_slot(now,rank)
	if i<0: return false
	var s:=slugs[i]
	_vacate(s,i)
	s.target=target
	s.mode=mode
	s.anchor=p
	s.amount=dealt
	s.rank=rank
	s.first=now
	s.last=now
	s.until=now+_life(mode)
	s.ordinal=ordinal
	ordinal+=1
	_place(s,now,camera)
	if _heavy(mode): _etch(i,now)
	s.mark.text=str(dealt)
	by_target[target]=i
	return true

static func _size(mode: StringName) -> float:
	return 43.0 if _heavy(mode) else 34.0 if mode!=SUPPORT else 24.0

static func _rise(s:Slug,now:float)->float:
	var phase:=clampf((now-s.first)/maxf(.1,s.until-s.first),0,1)
	var age:=maxf(0.0,now-s.first)
	var lift:=.12 if s.mode==SUPPORT else .40 if _heavy(s.mode) else .25
	return .05+lift*smoothstep(.018,.19,age)+.56*smoothstep(.32,1.0,phase)

# Squash -> spring -> rest. With both axes explicit, no wobble persists
# into the reading phase. Adding another pip only gives a tiny pulse.
static func _stamp(mode: StringName, age: float, update_age: float) -> Vector2:
	var strength:=1.0 if _heavy(mode) else .34 if mode==SUPPORT else .62
	var press:=1.0-smoothstep(0.0,.052,age)
	var spring:=smoothstep(.025,.077,age)*(1.0-smoothstep(.084,.195,age))
	var tick:=.055*(1.0-smoothstep(0.0,.105,update_age))
	return Vector2(1.0+strength*(.20*press+.10*spring)+tick,
		1.0+strength*(-.49*press+.25*spring)+tick)

static func _character_basis(view: Basis, stretch: Vector2, tilt: float) -> Basis:
	return view * Basis(Vector3.BACK, tilt) * Basis.from_scale(Vector3(stretch.x,stretch.y,1.0))

# Start well above the hit, even when the tactical camera looks straight down.
# Move in world space (never in front of geometry), compensating only when
# projection would put the digits back on top of the victim's silhouette.
func _seat(s:Slug,camera:Camera3D)->Vector3:
	var up:=camera.global_basis.y
	var min_gap:=_world_pixel(camera,s.anchor)*_size(s.mode)*.70
	return s.anchor+Vector3.UP*CROWN_CLEARANCE+up*maxf(0.0,min_gap-up.y*CROWN_CLEARANCE)

func _place(s:Slug,now:float,camera:Camera3D)->void:
	# Bounded emission-only parking. Project each neighboring claim at
	# most once, then reserve one of five positions beside the strike.
	# In the absence of another number, p stays directly above its target.
	var screen:=camera.unproject_position(_seat(s,camera)+Vector3.UP*_rise(s,now+.12))
	var right:=camera.global_basis.x
	var unit:=_world_pixel(camera,s.anchor)
	var stride:=_size(s.mode)*.92
	var half:=_size(s.mode)*.31*str(s.amount).length()+3.0
	var mask:=0
	var stack:=0
	var side:=1.0 if s.ordinal%2==0 else -1.0
	for other in slugs:
		if other==s or other.until<=now or other.anchor.distance_squared_to(s.anchor)>3.24: continue
		var place:=_seat(other,camera)+Vector3.UP*(_rise(other,now+.12)+other.tier)+right*other.splay
		var offset:=camera.unproject_position(place)-screen
		var their_size:=_size(other.mode)
		if absf(offset.y)>(their_size+_size(s.mode))*.39: continue
		var their_half:=their_size*.31*str(other.amount).length()
		for q in LANES.size():
			if absf(offset.x-float(LANES[q])*stride*side)<half+their_half+5.0:
				mask|=(1<<q)
		stack+=1
	s.splay=0.0
	s.tier=0.0
	for q in LANES.size():
		if not mask&(1<<q):
			s.splay=clampf(float(LANES[q])*stride*side*unit,-.63,.63)
			return
	s.tier=clampf(float(stack)*.069+.16,.17,.42)
	s.splay=side*.20

static func _world_pixel(camera: Camera3D, at: Vector3) -> float:
	var view:=camera.get_viewport().get_visible_rect().size
	var across:=camera.keep_aspect==Camera3D.KEEP_WIDTH
	var measured:=view.x if across else view.y
	if camera.projection==Camera3D.PROJECTION_ORTHOGONAL: return camera.size/maxf(1.0,measured)
	var depth:=maxf(1.25,-camera.to_local(at).z)
	return 2.0*depth*tan(deg_to_rad(camera.fov)*.5)/maxf(1.0,measured)

func draw_at(now: float,camera: Camera3D) -> void:
	if not is_instance_valid(camera): return
	var view:=camera.global_basis.orthonormalized()
	var right:=view.x
	for i in slugs.size():
		var s:=slugs[i]
		if now>=s.until:
			if s.until>0: _vacate(s,i)
			continue
		var age:=maxf(0.0,now-s.first)
		var total:=maxf(.1,s.until-s.first)
		var u:=clampf(age/total,0.0,1.0)
		var draw_p:=_seat(s,camera)+Vector3.UP*(_rise(s,now)+s.tier)+right*s.splay*(.96+.12*u)
		if camera.is_position_behind(draw_p):
			s.mark.hide()
			continue
		var heavy:=_heavy(s.mode)
		var side:=1.0 if s.ordinal%2==0 else -1.0
		var up:=view.y
		var pixel_world:=_world_pixel(camera,draw_p)
		# A fast screen-space kick works even looking straight down.
		var kick:=smoothstep(.016,.095,age)*(1.0-smoothstep(.115,.29,age))
		draw_p+=up*pixel_world*(8.0 if heavy else 3.0)*kick
		var stretch:=_stamp(s.mode,age,now-s.last if s.last>s.first else 1.0)
		var tilt:=side*(.10 if heavy else .034)*(1.0-smoothstep(.04,.23,age))
		s.mark.pixel_size=clampf(pixel_world*_size(s.mode)/float(FONT_SIZE),.0024,.049)
		s.mark.global_transform=Transform3D(_character_basis(view,stretch,tilt),draw_p)
		var ink:=_color(s.mode)
		if heavy: ink=ink.lerp(STAMP_FLASH,.74*(1.0-smoothstep(.019,.087,age)))
		var alpha:=smoothstep(0,.015,age)*(1.0-smoothstep(.65,1.0,u))
		var density:=.79 if s.mode==SUPPORT else 1.0
		s.mark.modulate=Color(ink,alpha*density)
		s.mark.outline_modulate=Color(GRIT,alpha*density)
		s.mark.visible=alpha>.025
	for c in chips:
		if c.index<0: continue
		var s:=slugs[c.index]
		var phase:=clampf((now-c.birth)/CHIP_LIFE,0,1)
		if phase>=1.0 or s.ordinal!=c.ordinal or not s.mark.visible:
			c.mark.hide()
			if phase>=1.0 or s.ordinal!=c.ordinal: c.index=-1
			continue
		var glow:=smoothstep(.02,.16,phase)*(1.0-smoothstep(.23,1.0,phase))
		var travel:=1.0-pow(1.0-phase,2.4)
		var unit:=_world_pixel(camera,s.mark.global_position)
		var width:=_size(s.mode)*(.31*str(s.amount).length()+.25)
		var spot:=s.mark.global_position+right*c.turn*unit*(width+14.0*travel)+view.y*unit*(5.0+10.0*travel)
		var stretch:=Vector2(1.0+travel*.29,1.0-travel*.28)
		c.mark.global_transform=Transform3D(_character_basis(view,stretch,c.turn*(.12+travel*.44)),spot)
		c.mark.pixel_size=s.mark.pixel_size*(.40+.25*glow)
		c.mark.modulate=Color(_color(s.mode).lerp(STAMP_FLASH,.58),glow)
		c.mark.outline_modulate=Color(GRIT,glow*.75)
		c.mark.visible=glow>.045
