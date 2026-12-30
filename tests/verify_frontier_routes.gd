extends SceneTree
## The seed redirects formations, never a boss, the roster or the clock.
const MAIN = preload("res://scenes/main_mode.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const SCOUT = preload("res://scenes/wave_scout.gd")
const SIGNALS = preload("res://scenes/field_signals.gd")
var passed:=0
var errors:=0
var minimum:=1.0
var maximum:=0.0

func check(ok: bool, label: String) -> void:
	if ok:
		passed+=1
		return
	if errors<10: push_error("Frontier routes / "+label)
	errors+=1

func _initialize() -> void:
	var field: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/%s-live.json"%MAIN.MAP_ID))
	preload("res://scenes/frontier_clearings.gd")._crop(field)
	var portals: Array=field.meta.portals
	for id: String in PRESSURE.THREATS.UNITS:
		check(SIGNALS.CREATURES.has(id) or SIGNALS.BOSS.has(id),"unknown unit "+id)
	for wave in range(1,9):
		check(PRESSURE.plan(wave,portals,true,0,1)==PRESSURE.plan(wave,portals,true,0,937),"tutorial %d"%wave)
	for wave in range(9,29):
		var endless:=25 if wave>24 else 0
		# With no mouths the schedule is the same, without redirection.
		var base:=PRESSURE.plan(wave,portals,false,endless,1)
		var reference:=PRESSURE.plan(wave,portals,true,endless,1)
		var sides:={}
		var variants:={}
		for run_seed in [0,1,2,3,28,66,15719,4294967295]:
			var plan:=PRESSURE.plan(wave,portals,true,endless,run_seed)
			if run_seed==28:
				check(plan==PRESSURE.plan(wave,portals,true,endless,run_seed),"replay %d"%wave)
			var stamp:="%d/%d"%[wave,run_seed]
			check(plan.cap==base.cap and plan.queue.size()==base.queue.size() and plan.packets==base.packets and plan.event==base.event,"roster "+stamp)
			var seen:={}
			var moved:={}
			var tally:=[0,0,0,0]
			var fighters:=[0,0,0,0]
			for i in plan.queue.size():
				var row: Dictionary=plan.queue[i]
				var old: Dictionary=base.queue[i]
				var pack: int=row.raid_pack
				var road: int=row.portal
				check(road==row.gate%4 and row.gate>=0 and row.gate<20 and row.rank==tally[road],"gate "+stamp)
				tally[road]+=1
				fighters[road]+=row.units
				check(road==seen.get(pack,road),"split formation "+stamp)
				seen[pack]=road
				if road!=old.portal:
					check(old.rank>=5 and old.threat!=6 and not old.get("warlord",false),"protected unit "+stamp)
					moved[pack]=true
				var restored:=row.duplicate()
				# Only the live gates assign a march time. Redirecting a
				# detachment must preserve that time and its release slot.
				var seconds: float=row.get("approach_seconds",-1.0)
				check(seconds==reference.queue[i].get("approach_seconds",-1.0),"march time "+stamp)
				if row.threat<6 and not row.get("warlord",false):
					check(seconds>=6.2 and seconds<=15.0,"coordinated approach "+stamp)
				else:
					check(not row.has("approach_seconds"),"boss pace "+stamp)
				restored.erase("approach_seconds")
				restored.erase("gate")
				restored.rank=old.rank
				restored.portal=old.portal
				check(restored==old,"strength or timing "+stamp)
			check(tally==plan.fronts and tally.min()>=plan.queue.size()*.14,"road counts "+stamp)
			var forecast:=SCOUT.summarize(plan,wave)
			if wave==24: fighters[0]+=1
			check(forecast.fronts==fighters and forecast.total==plan.population+int(wave==24),"forecast "+stamp)
			var focus: int=forecast.focus_front
			if wave%2==0 and wave!=24:
				sides[focus]=true
				check(focus>=0 and plan.fronts[focus]==plan.fronts.max(),"wrong forecast "+stamp)
				var share: float=float(plan.fronts[focus])/plan.queue.size()
				minimum=minf(minimum,share)
				maximum=maxf(maximum,share)
				check(share>=.30 and share<.5,"excess concentration "+stamp)
			else:
				check(focus==-1 and moved.size()==1,"single detachment "+stamp)
			variants[hash(seen)]=true
		check(sides.is_empty() or sides.size()==4,"rotation on wave %d"%wave)
		check(variants.size()>1,"no variation on wave %d"%wave)
	print("ROUTES Frontier checks=",passed," errors=",errors," focus=",snappedf(minimum,.001),"..",snappedf(maximum,.001))
	quit(1 if errors else 0)
