class_name AudioVoiceBudget
extends RefCounted
## Shared admission budget for actual readers, including view overlaps and UI.
## Lower-priority background sources and redundant fade readers yield first.
const MOBILE_LIMIT := 24
const DESKTOP_LIMIT := 32
static var limit_override := 0 # Explicit diagnostics; zero selects the device limit.
static var _voices: Dictionary = {}
static var denied := 0
static var stolen := 0

static func limit() -> int:
	return limit_override if limit_override > 0 else (MOBILE_LIMIT if OS.has_feature("mobile") else DESKTOP_LIMIT)

static func _prune() -> void:
	for id in _voices.keys():
		var entry: Dictionary = _voices[id]
		var reader: Node = entry.reader.get_ref()
		if not is_instance_valid(reader) or not is_instance_valid(entry.owner.get_ref()) or not reader.playing:
			_voices.erase(id)

static func active_count() -> int:
	_prune()
	var count := 0
	for entry in _voices.values():
		var reader: Node = entry.reader.get_ref()
		if not bool(entry.get("suspended", false)) and not reader.stream_paused: count += 1
	return count

static func _priority(entry: Dictionary) -> int:
	var owner: Node = entry.owner.get_ref()
	var reader: Node = entry.reader.get_ref()
	if owner.has_method("audio_voice_priority"):
		return int(owner.audio_voice_priority(reader, entry.layer))
	return 20 # Interface confirmations have a bounded, modest allocation.

static func _admit(owner: Node, reader: Node, layer: String) -> bool:
	_prune()
	var id := reader.get_instance_id()
	var incoming := {"reader": weakref(reader), "owner": weakref(owner), "layer": layer, "suspended": false}
	var already_active: bool = _voices.has(id) and not bool(_voices[id].get("suspended", false)) and reader.playing and not reader.stream_paused
	if not already_active and active_count() >= limit():
		var victim := 0
		var lowest := 2147483647
		for key in _voices:
			var other: Node = _voices[key].reader.get_ref()
			if bool(_voices[key].get("suspended", false)) or other.stream_paused: continue
			var priority := _priority(_voices[key])
			if priority < lowest: lowest = priority; victim = int(key)
		if victim == 0 or _priority(incoming) <= lowest:
			denied += 1
			return false
		var old: Node = _voices[victim].reader.get_ref()
		old.stop(); _voices.erase(victim); stolen += 1
	_voices[id] = incoming
	return true

static func play(owner: Node, reader: Node, layer: String, from_seconds := 0.0) -> bool:
	if not _admit(owner, reader, layer): return false
	reader.play(from_seconds)
	return true

static func resume(owner: Node, reader: Node, layer: String) -> void:
	if reader.playing and not _admit(owner, reader, layer): reader.stop()
	reader.stream_paused = false

static func suspend(owner: Node) -> void:
	for entry in _voices.values():
		if entry.owner.get_ref() == owner: entry.suspended = true

static func release(owner: Node) -> void:
	for id in _voices.keys():
		var entry: Dictionary = _voices[id]
		if entry.owner.get_ref() == owner:
			var reader: Node = entry.reader.get_ref()
			if is_instance_valid(reader): reader.stop()
			_voices.erase(id)
