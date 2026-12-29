extends RefCounted
## Local to one run. Tower XP, co-op and the legacy thrown hammer have
## their own clocks and inventories. Neither a pause nor a revive re-awards.
const T = preload("res://scenes/hero/techniques.gd")
enum Skill { POWER, TEMPO, VITALITY, DASH, BLOOD }
const MAX_RANK := 6
const NAMES := ["Сила","Темп","Стойкость","Рывок","Кровь воина"]
const NOTES := ["+8% к урону оружия","+5% к скорости атак","+12 к здоровью и его пределу","−0,25 с до нового рывка","+2 здоровья за попадание в конце серии"]
const RUNE_RANK := 3
const RUNES := ["Раскол","Второе дыхание","Передышка","Натиск","Ярость"]
const DETAILS := [
	"Последний удар серии наносит на 20% больше урона.",
	"Рывок сохраняет серию и даёт ещё 0,6 с на следующий удар.",
	"В начале передышки герой восстанавливает 12 здоровья.",
	"Первый удар после рывка получает +50% урона вместо +25%.",
	"Если здоровья осталось меньше половины, лечение удваивается.",
]
const DASH_PERIOD := 3.0
const DASH_TIME := .203
const DASH_LENGTH := 3.12
const DASH_WINDOW := .66
const DASH_BUFFER := .20
const HIT_LOCK := .06

var g:Node3D
var weapon:=T.AXE
var pending:=-1
var points:=0
var awarded:=0
var _last_rest:=0
var ranks:Array[int]=[0,0,0,0,0]
var earned_at:=-10.0
var switched_at:=-10.0
var healing_at:=-10.0
var healed:=0
var dash_start:=-10.0
var dash_ready:=-10.0
var dash_direction:=Vector2.ZERO
var dash_distance:=0.0
var exit_fraction:=0.0
var charged_until:=-10.0
var move:Dictionary={}
var dynamic_camera:bool=preload("res://scenes/video_options.gd").dynamic_camera
var _dash_after:=-1.
var _dash_aim:=Vector2.ZERO

func setup(live:Node3D) -> void:
	g=live

func capacity() -> int:
	return MAX_RANK*ranks.size()

func award_through(completed:int,rest:=false) -> void:
	# Respite perks keep working after all skill ranks are full.
	if rest and completed>_last_rest:
		_last_rest=completed
		if rune(Skill.VITALITY): _heal(12,"rest")
	var total:=mini(completed,capacity())
	if total<=awarded: return
	var gained:=total-awarded
	points+=gained
	awarded=total
	earned_at=g.now
	g.events.append({"kind":"heroPoints","amount":gained,"wave":completed,"balance":points})

func spend(skill:int) -> bool:
	if points<=0 or skill<0 or skill>=ranks.size() or ranks[skill]>=MAX_RANK: return false
	if g.hp<=0 or g.siege.phase not in ["wave","prep"]: return false
	points-=1
	ranks[skill]+=1
	if skill==Skill.VITALITY:
		g.hp=mini(max_health(),g.hp+12)
	if skill==Skill.DASH:
		dash_ready=minf(dash_ready,dash_start+dash_period())
	g.events.append({"kind":"heroSkill","skill":skill,"rank":ranks[skill],"balance":points})
	g.arcade_horde.updated=-10.
	return true

func rune(skill:int) -> bool:
	return ranks[skill]>=RUNE_RANK

func dash_bonus() -> float:
	return 1.50 if rune(Skill.DASH) else 1.25

# The armory can sample the next rank without spending points, healing,
# changing a cooldown or touching the live attack in progress.
func max_health(rank:int=ranks[Skill.VITALITY]) -> int:
	return g.HERO_MAX_HP+12*rank

func dash_period(rank:int=ranks[Skill.DASH]) -> float:
	return DASH_PERIOD-.25*rank

func power(finisher:=false,rank:int=ranks[Skill.POWER]) -> float:
	return (1.+.08*rank)*(1.20 if finisher and rank>=RUNE_RANK else 1.)

func tempo(rank:int=ranks[Skill.TEMPO]) -> float:
	return 1.+.05*rank

func blood_heal(rank:int=ranks[Skill.BLOOD]) -> int:
	var emergency:bool=rank>=RUNE_RANK and g.hp*2<max_health()
	return (4 if emergency else 2)*rank

func next_weapon() -> bool:
	return equip(((pending if pending>=0 else weapon)+1)%T.NAMES.size())

func equip(id:int) -> bool:
	if id<0 or id>=T.NAMES.size() or g.hp<=0 or g.siege.phase not in ["wave","prep"]: return false
	if g.rune_hammer.equipped or not g.rune_hammer.flight.is_empty() or not g.field_stones.windup.is_empty(): return false
	if id==weapon:
		pending=-1
		return true
	# Finish the swing with the weapon that made it. Never reset a cooldown.
	if g.now<g.hero_motion.strike_end or g.contact_at>=0 or dashing():
		pending=id
		return true
	pending=-1
	weapon=id
	switched_at=g.now
	g.hero_motion.cancel_strike()
	g.hero_motion.weapon=id
	g.hero_motion.chain_step=-1
	move={}
	g.events.append({"kind":"heroWeapon","weapon":weapon,"at":g.position_xz})
	g.hero_gear.equip(weapon)
	return true

func tick() -> void:
	# Live resolves the contact first. A late dodge can take the recovery
	# without stealing the hit, even when LMB is still held.
	if _dash_after>=0. and g.now>=_dash_after:
		var due:=_dash_after
		discard_dash()
		if g.now<=due+.11: dash(_dash_aim)
	if pending>=0 and g.hp>0 and g.now>=g.hero_motion.strike_end and g.contact_at<0 and not dashing():
		equip(pending)

# Shared with the armory's isolated preview rig. This consumes no charge
# and never touches the live cooldown or the wave timer.
static func start_chain(m:RefCounted,id:int,stamp:float,rate:float) -> Vector2:
	m.weapon=id
	var timing:Vector2
	if id==T.AXE:
		timing=m.axe_timing(stamp,false)
		m.chain_step=T.STEPS[id].size()-1 if m.chain_next==0 else m.chain_next-1
	else:
		m.chain_step=m.chain_next if stamp<=m.chain_until else 0
		var row:Dictionary=T.STEPS[id][m.chain_step]
		m.strike_style=row.style
		timing=Vector2(row.wind,row.period)
		m.chain_next=(m.chain_step+1)%T.STEPS[id].size()
	timing/=rate
	m.chain_until=stamp+timing.y+m.CHAIN_GRACE
	return timing

func begin() -> Vector2:
	var m:RefCounted=g.hero_motion
	var timing:=start_chain(m,weapon,g.now,tempo())
	move=T.STEPS[weapon][m.chain_step].duplicate()
	move.weapon=weapon
	move.last=m.chain_next==0
	move.charged=g.now<=charged_until
	move.power=power(move.last)*(dash_bonus() if move.charged else 1.)
	charged_until=-10.
	return timing

# Only an empty spear lane gets help. Aim once at wind-up, never retarget
# at impact or steer the view. A valid straight thrust always wins.
func thrust_heading(yaw:float) -> float:
	if weapon!=T.SPEAR or g.siege.phase!="wave" or g.air>.55 or not move.has("width"): return yaw
	var forward:=Vector2.UP.rotated(-yaw)
	var best:=.53
	var aim:=yaw
	for foe:Dictionary in g.siege.enemies:
		if foe.hp<=0 or foe.family=="flyer" or float(foe.lift)>g.air+.67: continue
		var delta:Vector2=foe.at-g.position_xz
		var off:=absf(forward.cross(delta))
		if forward.dot(delta)<=0. or delta.length_squared()>float(move.reach)*float(move.reach): continue
		if off>float(move.width)+.57: continue
		var angle:=forward.angle_to(delta)
		var aligned:=off<=float(move.width)
		if not aligned and absf(angle)>=best: continue
		if not g.siege._line_clear(g.position_xz,foe.at,"",.78): continue
		if aligned: return yaw
		best=absf(angle)
		# The correction is capped at 18 degrees, even at point blank.
		aim=yaw-clampf(angle,-PI*.10,PI*.10)
	return aim

func contact() -> void:
	if not move.get("last",false) or ranks[Skill.BLOOD]==0 or g.hp<=0: return
	# A sweep heals once, and only if a target actually lost health.
	_heal(blood_heal(),"finisher")

func _heal(amount:int,source:String) -> void:
	if g.hp<=0 or g.hp>=max_health(): return
	healed=mini(amount,max_health()-int(g.hp))
	if healed<=0: return
	g.hp+=healed
	healing_at=g.now
	g.events.append({"kind":"heroHeal","source":source,"hp":g.hp,"amount":healed,"weapon":weapon})

func cancel() -> void:
	discard_dash()
	pending=-1
	move={}
	dash_start=-10.
	charged_until=-10.
	dash_distance=0.

func dashing() -> bool:
	return g.now<dash_start+DASH_TIME

func discard_dash() -> void:
	_dash_after=-1.

func dash(direction:Vector2,buffer:=false) -> bool:
	if g.hp<=0 or g.now<dash_ready or g.siege.phase not in ["wave","prep"] or g.build.selected!="": return false
	if g.air>.015 or absf(g.lift_velocity)>.01 or g.floor_id!="" or not g.watchtower.climb.is_empty(): return false
	if not g.field_stones.windup.is_empty() or not g.rune_hammer.flight.is_empty() or g.rune_hammer.equipped: return false
	var aim:=direction.normalized() if direction.length_squared()>.01 else Vector2.UP.rotated(-g.yaw)
	var unlock:float=g.hero_motion.strike_contact+HIT_LOCK
	if g.contact_at>=0 or g.now<unlock:
		if not buffer or unlock<g.now or unlock>g.now+DASH_BUFFER: return false
		_dash_aim=aim
		_dash_after=unlock
		return true
	discard_dash()
	if g._blocked(g.position_xz,g.position_xz+aim*g.MAIN.HERO_FOOTPRINT,0.): return false
	var m:RefCounted=g.hero_motion
	var link:int=m.chain_next if rune(Skill.TEMPO) and g.now<=m.chain_until else 0
	var deadline:float=m.chain_until
	m.cancel_strike()
	if link>0:
		m.chain_next=link
		m.chain_until=deadline+.60
	g.build.cancel_repair()
	g.build.cancel_dismantle()
	g.jump_buffer=0.
	dash_direction=aim
	exit_fraction=clampf(g.pace.dot(aim)*DASH_TIME/DASH_LENGTH,0.,1.)
	dash_start=g.now
	dash_ready=g.now+dash_period()
	charged_until=-10.
	dash_distance=0.
	g.events.append({"kind":"heroDash","at":g.position_xz,"dir":aim})
	return true

# Analytic displacement is consumed by Live's collision substeps, including
# the tail of a dash that finishes partway through a long physics frame.
func displacement(begin_time:float,end_time:float) -> Vector2:
	var a:=clampf((begin_time-dash_start)/DASH_TIME,0.,1.)
	var b:=clampf((end_time-dash_start)/DASH_TIME,0.,1.)
	# Blend towards a linear finish when the player was already sprinting,
	# so the last dash frame hands off at the incoming running speed.
	var ease:=(1.-a)*(1.-a)-(1.-b)*(1.-b)
	return dash_direction*DASH_LENGTH*lerpf(ease,b-a,exit_fraction)

func moved(distance:float) -> void:
	dash_distance+=distance
	if dash_distance>=.8:
		charged_until=dash_start+DASH_TIME+DASH_WINDOW
