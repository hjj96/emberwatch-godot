extends RefCounted
## A short glance, a hold, then a different point of interest. All timing
## comes from the siege clock. No wall clock, shared oscillator or RNG.
enum { SCOUT, HUNTER, SAGE, BRAWLER, ANCIENT, SKITTISH }
# Scan rate, idle aperture (negative opens the eye), blink spacing and length.
const HABITS := [
	Vector4(1.11, -.12, 3.40, .162),
	Vector4(.86, .32, 4.12, .174),
	Vector4(.81, .10, 4.54, .203),
	Vector4(.94, .22, 3.61, .184),
	Vector4(.73, .19, 5.18, .229),
	Vector4(1.38, -.23, 2.92, .147),
]
const CHANNEL := &"expression"
const EYE := preload("res://scenes/orcs/raider_eye.gdshader")
const FEATURES := preload("res://scenes/orcs/raider_skin.gdshader")
const EQUIPMENT := preload("res://scenes/orcs/raider_gear.gdshader")

var habit: Vector4
var seed_value: float
var delay: float
var space: float
var duration: float
var tension := 0.
var gaze := Vector2.ZERO
var frame := Vector4.ZERO
var surfaces: Array[MeshInstance3D] = []

static func character(id: String) -> int:
	match id.get_slice("-",0):
		"01","02","03","05","08","19","24","25","34","40","46","53","flyer","runner": return SKITTISH
		"04","11","14","17","20","22","23","26","33","36","49","51","54","55","B02","B10","brute","archer": return HUNTER
		"09","12","27","31","32","43","44","45","47","48","58","B03","B06","mage","bone": return SAGE
		"07","10","21","29","38","41","50","59","B01","B08","champion","orc","thrower": return BRAWLER
		"16","28","30","35","37","39","42","56","60","B04","B05","B07","B09","guardian": return ANCIENT
	return SCOUT

func _init(id: String, serial: int) -> void:
	habit = HABITS[character(id)]
	# A stable species offset also separates actors spawned together by F3.
	seed_value = serial*.7937 + float(id.hash()%2048)*.047
	var roll := fposmod(seed_value*.75487766,1.)
	delay = fposmod(seed_value*.56984,1.)
	space = habit.z*(.85+.30*roll)
	duration = habit.w*(.914+.17*delay)
	tension = habit.y

static func offset(now: float, seed: float, attention: Vector2, focused: bool) -> Vector2:
	var phase := fposmod(seed*.618033989,1.)
	var time := now*(.93+phase*.21)+phase*13.
	var beat := floorf(time)
	var scan := Vector2(sin(beat*2.39+phase*TAU),sin(beat*1.67+phase*8.6))
	var next := Vector2(sin((beat+1)*2.39+phase*TAU),sin((beat+1)*1.67+phase*8.6))
	# Land quickly and settle a little back from the end of the saccade.
	var t := time-beat
	scan = scan.lerp(next,1.083*smoothstep(.78,.875,t)-.083*smoothstep(.875,1.,t))
	scan += Vector2(sin(time*4.22),cos(time*3.13))*.051
	# Don't look away during the actual strike or while following a target.
	var weight := .049 if focused else .85-.55*minf(1.,attention.length_squared())
	return (attention+scan*Vector2(weight,weight*.72)).limit_length(1.)

static func _lid(t: float) -> float:
	# The upper lid closes faster than it opens.
	return smoothstep(.0,.285,t)*(1.-smoothstep(.415,1.,t))

func blink(now: float) -> float:
	var clock := now+space*delay
	var cycle := floorf(clock/space)
	var phase := clock-space*cycle
	phase -= (.19+.14*sin(cycle*2.37+seed_value))*space
	if phase<0. or phase>.62: return 0.
	var amount := _lid(phase/duration)
	if fposmod(cycle+floorf(seed_value),5.)==0.:
		amount += .91*_lid((phase-duration-.079)/(duration*.9))
	return minf(1.,amount)

# XY steers the pupil on the globe, Z sweeps both lids, W narrows the
# resting aperture and contracts the iris as an attack acquires its target.
func advance(now: float, dt: float, aim: Vector2, focused: bool, hit_age := 10.) -> Vector4:
	if dt<=0.: return frame
	var after_hit := hit_age>=0. and hit_age<.36
	var target := offset(now*habit.x,seed_value,aim,focused)
	if after_hit: target *= lerpf(.12,1.,smoothstep(.09,.32,hit_age))
	gaze = gaze.lerp(target,1.-exp(-dt*(30. if focused else 21.)))
	var intent := habit.y+.127*sin(now*2.39+seed_value)
	if focused: intent = .81+habit.y*.44
	if after_hit: intent = -.68
	tension = lerpf(tension,intent,1.-exp(-dt*(17. if focused else 8.)))
	var shut := blink(now)*(1.-smoothstep(.36,.65,tension))
	if after_hit: shut = maxf(shut,_lid(hit_age/.208))
	frame = Vector4(gaze.x,gaze.y,shut,tension)
	return frame

static func animated(material: ShaderMaterial, piece: StringName = &"") -> bool:
	if not material: return false
	if material.shader==EYE: return true
	if material.shader==EQUIPMENT: return piece==&"ClanHead"
	if material.shader!=FEATURES: return false
	var part: int = material.get_shader_parameter(&"part")
	return part==0 or part==1 or part==4

# Cache these once on the direct rendering path. Crowds have a separate
# compact row of expressions and never keep mesh nodes for individual eyes.
func bind(body: Node3D) -> void:
	for mesh: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		if not mesh.mesh or not mesh.mesh.get_surface_count(): continue
		var shader := mesh.get_active_material(0) as ShaderMaterial
		if mesh.has_meta(&"flash_previous"):
			shader = mesh.get_meta(&"flash_previous") as ShaderMaterial
		if animated(shader,mesh.name): surfaces.append(mesh)

func display(body: Node3D) -> void:
	if body.has_meta(&"crowd_skin"):
		body.set_meta(CHANNEL,frame)
	else:
		for eye in surfaces: eye.set_instance_shader_parameter(CHANNEL,frame)
