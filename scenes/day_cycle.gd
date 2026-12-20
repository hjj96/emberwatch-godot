extends Node
## One simulation clock per Normal session. Lights/UI sample the same phase
## that admits the first portal packet; no wall-clock catch-up on focus loss.
const DIAL=preload("res://scenes/day_dial.gd")
const FIRST_DAY:=190.0
const JOURNEY_FIRST_DAY:=90.0
const BETWEEN_DAYS:=145.0
const DUSK:=16.0
const EARLY_DUSK:=7.0
const DAWN:=9.0
const STEP:=.055
const DAY_FILL:=Color("#d6dfdd")
const NIGHT_FILL:=Color("#a8bfeb")
const DAY_SUN:=Color("#ffdfae")
const NIGHT_MOON:=Color("#a6c5ff")
const SUNSET:=Color("#f8aa72")
const DAY_BG:=Color("#99a8ad")
const NIGHT_BG:=Color("#293b60")

var g: Node3D
var phase: StringName=&"day"
var day_elapsed:=0.0
var day_limit:=FIRST_DAY
var phase_progress:=0.0
var rate:=0.0
var early_after_dawn:=false
var shade:=0.0
var warmth:=0.0
var sun: DirectionalLight3D
var world: Environment
var sky: ShaderMaterial
var dial: Control
var next_visual:=0.0
var cached_count:=-1
var cached_phase: StringName=&""
var time_label:=""
var prep_cue:=""
var announced:=false

func setup(live: Node3D, light: DirectionalLight3D, lighting: Environment, ui: bool) -> void:
	g=live
	if g.journey: day_limit=JOURNEY_FIRST_DAY
	sun=light
	world=lighting
	var painted_sky:=g.terrain.find_child("Clearing*sky*",true,false) as MeshInstance3D
	if is_instance_valid(painted_sky): sky=painted_sky.material_override as ShaderMaterial
	if ui:
		dial=DIAL.new()
		g.canvas.add_child(dial)
		dial.setup()
	_set_scene(0.0,0.0)
	_refresh(true)

func reset_lighting() -> void:
	# Return the shared camera world to its original palette before preview/
	# Creator/Test or a new expedition can render a frame.
	_set_scene(0.0,0.0)

func request_raid() -> bool:
	if g.siege.phase!="prep": return false
	match phase:
		&"day":
			_start_dusk(EARLY_DUSK)
			return true
		&"dusk":
			if seconds_left()>EARLY_DUSK: rate=(1.0-phase_progress)/EARLY_DUSK
			return true
		&"dawn":
			early_after_dawn=true
			return true
	return false

func _mark(value: StringName) -> void:
	phase=value
	phase_progress=0.0
	g.events.append({"kind":"dayPhase","phase":value,"wave":g.siege.wave,"at":g.now})
	_refresh(true)

func _start_dusk(length: float) -> void:
	rate=1.0/length
	_mark(&"dusk")
	if not announced:
		g._say("Сумерки. Орда нападёт только ночью")
		announced=true

func enter_night() -> void:
	# Siege.begin is the internal entry used by authored tests/simulations.
	# Normal player input never calls it directly; the clock lands here at
	# full night. Even an internal entry paints night before opening rifts.
	if phase!=&"night": _mark(&"night")

func wave_cleared() -> void:
	if phase!=&"night": return
	early_after_dawn=false
	rate=1.0/DAWN
	_mark(&"dawn")

func wave_lost() -> void:
	if phase==&"night": _mark(&"defeat")

func seconds_left() -> float:
	match phase:
		&"day": return maxf(0.0,day_limit-day_elapsed)
		&"dusk",&"dawn": return maxf(0.0,1.0-phase_progress)/maxf(rate,.0001)
	return 0.0

func tick(dt: float) -> void:
	if dt<=0.0 or phase in [&"night",&"defeat"]: return
	# Leave excess dt in the next stage rather than silently stretching
	# transitions after slow frames. No time advances through a held night.
	var left:=dt
	for boundary in 3:
		if left<=.000001 or phase in [&"night",&"defeat"]: break
		var duration:=seconds_left()
		var used:=minf(left,duration)
		left-=used
		if phase==&"day":
			day_elapsed+=used
			if used+.000001>=duration:
				_start_dusk(DUSK)
				continue
		elif phase==&"dusk":
			phase_progress=minf(1.0,phase_progress+used*rate)
			if used+.000001>=duration:
				g.siege.begin()
				break
		elif phase==&"dawn":
			phase_progress=minf(1.0,phase_progress+used*rate)
			if used+.000001>=duration:
				day_limit=BETWEEN_DAYS
				day_elapsed=0.0
				_mark(&"day")
				if early_after_dawn:
					early_after_dawn=false
					_start_dusk(EARLY_DUSK)
				continue
		break
	next_visual-=dt
	if next_visual<=0.0: _refresh()

func _refresh(force := false) -> void:
	next_visual=STEP
	var pointer:=.0
	var dark:=.0
	var orange:=.0
	match phase:
		&"day":
			pointer=.38*clampf(day_elapsed/day_limit,0.0,1.0)
		&"dusk":
			pointer=lerpf(.38,.60,phase_progress)
			dark=smoothstep(.03,1.0,phase_progress)
			orange=sin(PI*phase_progress)*.90
		&"night",&"defeat":
			pointer=.60
			dark=1.0
		&"dawn":
			pointer=lerpf(.60,1.0,phase_progress)
			dark=1.0-smoothstep(0.0,.97,phase_progress)
			orange=sin(PI*phase_progress)*.69
	if force or absf(dark-shade)>.003 or absf(orange-warmth)>.003:
		_set_scene(dark,orange)
	var count:=ceili(seconds_left())
	if force or count!=cached_count or phase!=cached_phase:
		cached_count=count
		cached_phase=phase
		match phase:
			&"day":
				time_label="До сумерек %s"%_format(count)
				if force or prep_cue.is_empty():
					var raid:Node3D=g.siege
					var total:int=raid.opening.queue.size()
					var first:String=raid.front_label()
					prep_cue="Орда: %d  ·  %s  ·  Enter — к ночи"%[total,first]
			&"dusk":
				time_label="Орда через %s"%_format(count)
				prep_cue="Сумерки  ·  Орда через %d с"%count
			&"night": time_label="До конца осады"
			&"dawn":
				time_label="До дня %s"%_format(count)
				prep_cue="Рассвет  ·  Время чинить форт"
			&"defeat": time_label="Костёр погас"
	if is_instance_valid(dial): dial.present(phase,pointer,time_label)

func prep_hud(hud: PanelContainer) -> void:
	if g.siege.phase!="prep": return
	hud.cue.text=prep_cue

func _format(total: int) -> String:
	return "%d:%02d"%[floori(float(total)/60.0),total%60]

func _set_scene(dark: float, orange: float) -> void:
	shade=dark
	warmth=orange
	var morning:=phase==&"dawn" and orange>.001
	if is_instance_valid(sun):
		# A single shadow caster: no new shadow pass at night. The warm
		# shoulder travels down before a cooler moon key picks up silhouettes.
		sun.rotation_degrees=Vector3(-49.0+dark*13.0+orange*25.0,-30.0-dark*18.0+orange*(18.0 if morning else -17.0),0.0)
		sun.light_color=DAY_SUN.lerp(NIGHT_MOON,dark).lerp(Color("#ffe0a2") if morning else SUNSET,orange*.76)
		sun.light_energy=lerpf(.94,.44,dark)+orange*(.20 if morning else .12)
	if is_instance_valid(world):
		world.background_color=DAY_BG.lerp(NIGHT_BG,dark).lerp(Color("#e1b095") if morning else Color("#bc826d"),orange*.44)
		world.ambient_light_color=DAY_FILL.lerp(NIGHT_FILL,dark).lerp(Color("#f4d8b8") if morning else Color("#e8bfad"),orange*.32)
		world.ambient_light_energy=lerpf(.66,.48,dark)+orange*(.035 if morning else 0.0)
	if is_instance_valid(sky):
		sky.set_shader_parameter("night_amount",dark)
		sky.set_shader_parameter("sunset_amount",orange)
		sky.set_shader_parameter("dawn_side",morning)
