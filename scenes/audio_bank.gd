extends RefCounted
## Slices are frame counts in uncompressed mono PCM, prepared once at setup.
## No seeking, file access or sound synthesis on the combat path.
static func load_samples() -> Dictionary:
	var bank := {}
	for key in ["waveOpen","waveWind","siegeBreath","siegeHeld","socketLatch","runeSeat","thunderOn"]:
		bank[key] = [load("res://assets/siege_audio/%s.wav"%key)]
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/frontier-sound.json"))
	table.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/creature-sound.json")))
	table.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/tower-sound.json")))
	for pack in table:
		var reel := load("res://assets/frontier_audio/%s.wav"%pack) as AudioStreamWAV
		if not reel or reel.stereo or reel.format!=AudioStreamWAV.FORMAT_16_BITS:
			push_error("Expected mono PCM16 sound bank: "+pack)
			continue
		var bytes := reel.data
		for key in table[pack]:
			var takes: Array[AudioStreamWAV] = []
			for segment in table[pack][key]:
				var clip := AudioStreamWAV.new()
				var start := int(segment[0])*2
				clip.format = reel.format
				clip.mix_rate = reel.mix_rate
				clip.data = bytes.slice(start,start+int(segment[1])*2)
				takes.append(clip)
			bank[key] = takes
	return bank
