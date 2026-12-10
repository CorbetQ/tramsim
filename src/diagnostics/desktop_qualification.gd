extends RefCounted
## Compact frame-time evidence for the 30-minute Windows route. The general
## telemetry sampler keeps richer contexts for short diagnostics.
const MAX_FRAMES := 550000
var frames := 0
var durations := {}
var output: FileAccess

func open(base: String) -> bool:
	if DirAccess.make_dir_recursive_absolute("user://benchmarks") != OK:
		return false
	output = FileAccess.open(base + ".csv.tmp", FileAccess.WRITE)
	if output == null:
		return false
	output.store_csv_line(PackedStringArray(["seconds", "phase", "frame_ms", "cpu_ms", "gpu_ms", "draw_calls"]))
	return true

func record(phase: String, seconds: float, ms: float, values: Dictionary) -> void:
	if not durations.has(phase):
		durations[phase] = []
	durations[phase].append(ms)
	frames += 1
	output.store_csv_line(PackedStringArray([str(seconds), phase, str(ms), str(values.cpu_process_ms),
		"" if values.gpu_render_ms == null else str(values.gpu_render_ms), str(values.draw_calls)]))

func finish(base: String) -> bool:
	output.flush()
	var ok := output.get_error() == OK
	output.close()
	return ok and DirAccess.rename_absolute(base + ".csv.tmp", base + ".csv") == OK

static func metrics(times: Array) -> Dictionary:
	if times.is_empty():
		return {}
	var sorted := times.duplicate()
	sorted.sort()
	var worst_count := maxi(1, ceili(sorted.size() * 0.01))
	var worst_sum := 0.0
	for i in range(sorted.size() - worst_count, sorted.size()):
		worst_sum += float(sorted[i])
	var over_50 := 0
	var total := 0.0
	for t: float in sorted:
		total += t
		if t > 50.0: over_50 += 1
	return {"frames": sorted.size(), "seconds": total / 1000.0,
		"mean_fps": sorted.size() * 1000.0 / total, "one_percent_low_fps": worst_count * 1000.0 / worst_sum,
		"frames_over_50_ms": over_50, "worst_frame_ms": sorted.back()}

func summary() -> Dictionary:
	var result := {}
	var gameplay := []
	for phase: String in durations:
		result[phase] = metrics(durations[phase])
		if phase != "loading": gameplay.append_array(durations[phase])
	result["gameplay"] = metrics(gameplay)
	return result
