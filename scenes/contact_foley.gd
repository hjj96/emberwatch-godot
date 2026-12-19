extends RefCounted
## Original, deterministic Foley, rendered once per process. No imported banks,
## sample licenses, growing memory or per-hit synthesis.
const RATE:=22050
static var cached:Dictionary={}

static func bank() -> Dictionary:
	if not cached.is_empty(): return cached
	for kind in ["meleeBody","meleeBone","meleeMetal"]:
		var size:=int(RATE*(.114 if kind=="meleeBody" else .123 if kind=="meleeBone" else .183))
		var bytes:=PackedByteArray()
		bytes.resize(size*2)
		var noise:=RandomNumberGenerator.new()
		noise.seed=71643
		var low:=0.0
		for i in size:
			var t:=float(i)/RATE
			var white:=noise.randf_range(-1,1)
			low=lerpf(low,white,.24)
			var sample:float
			match kind:
				"meleeBody": # Low, short compression with a soft leather transient.
					sample=.52*sin(TAU*(95.0*t+1.5*(1.0-exp(-t*36.0))))*exp(-t*40.0)+.29*low*exp(-t*83.0)
				"meleeBone": # A dry double clack; no resonant metal tail.
					var tap:=maxf(0,t-.021)
					sample=(.42*sin(TAU*747*t)+.26*sin(TAU*1536*t)+.25*white)*exp(-t*147.0)
					if t>=.021: sample+=(.34*sin(TAU*531*tap)+.15*low)*exp(-tap*116.0)
				_: # Short inharmonic lip of metal over the initial knock.
					sample=.25*low*exp(-t*120.0)+.33*sin(TAU*695*t)*exp(-t*29.0)+.20*sin(TAU*1621*t)*exp(-t*36.0)+.12*sin(TAU*2423*t)*exp(-t*57.0)
			var envelope:=smoothstep(0,.0013,t)*smoothstep(0,.008,float(size-i)/RATE)
			bytes.encode_s16(i*2,roundi(clampf(sample*envelope,-.93,.93)*32767.0))
		var stream:=AudioStreamWAV.new()
		stream.format=AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate=RATE
		stream.data=bytes
		cached[kind]=stream
	return cached
