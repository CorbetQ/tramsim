extends SceneTree
## Behavioral cache tests + byte-for-byte benchmark against the former eager
## slice/decompress path. LOCAL fixtures only; does not report gameplay FPS.
const Source := preload("res://src/catalogue/city_chunk_source.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("ECHEC: ", message)
	else: print("ok: ", message)

func _init() -> void:
	var path := "user://chunk_source_%d.bin" % Time.get_ticks_usec()
	var bytes := PackedByteArray()
	for i in 16: bytes.append(i)
	var file := FileAccess.open(path, FileAccess.WRITE); file.store_buffer(bytes); file.close()
	var source := Source.new()
	check(source.open(path), "local fixture opens")
	source.set_cache_limit(8)
	check(source.block(0, 4) == bytes.slice(0, 4), "indexed block returns requested bytes")
	source.block(4, 4); source.block(0, 4); source.block(8, 4)
	check(source.metrics().read_bytes == 12 and source.metrics().cache_hits == 1, "cache hit performs no file read")
	var before: int = source.metrics().read_bytes
	source.block(0, 4)
	check(source.metrics().read_bytes == before, "hit refreshes recency before eviction")
	source.block(4, 4)
	check(source.metrics().read_bytes == before + 4, "least recently used block was evicted")
	check(source.metrics().cache_bytes <= 8 and source.metrics().evictions == 2, "byte budget enforced across evictions")
	check(source.block(0, 16) == bytes and source.metrics().cache_bytes <= 8, "oversize block is served without entering cache")
	before = source.metrics().read_bytes
	check(source.read_range(15, 2).is_empty() and source.read_range(-1, 1).is_empty(), "invalid ranges fail before reading")
	check(source.metrics().read_bytes == before and source.metrics().errors == 2, "range failures preserve byte counters")
	source.set_cache_limit(0)
	check(source.metrics().cache_bytes == 0 and source.metrics().cached_blocks == 0, "shrinking budget evicts immediately")
	check(not source.open("https://example.invalid/city.bin"), "remote sources are rejected")
	DirAccess.remove_absolute(path)
	_benchmark("res://data/scenes/angers.bin", false)
	_benchmark("res://data/scenes/angers_ground.bin", true)
	print("CHECKS|", checks, "|TOTAL_ECHECS|", failures)
	quit(1 if failures else 0)

func _benchmark(path: String, ground: bool) -> void:
	var eager := FileAccess.get_file_as_bytes(path)
	var magic := eager.slice(0, 4).get_string_from_ascii()
	check(magic in (["TGR1", "TGR2"] if ground else ["TSC4"]), "benchmark uses indexed compressed format: " + path)
	var source := Source.new(); source.open(path)
	source.set_cache_limit(64 * 1024)
	var header_size := 40 if ground else 8
	var header := source.read_range(0, header_size)
	var count := header.decode_u32(12 if ground else 4)
	var stride := 24 if ground else 20
	var index := source.read_range(header_size, count * stride)
	var expected_read := header_size + count * stride
	var started := Time.get_ticks_usec()
	var mismatches := 0
	for i in count:
		var at := i * stride
		var offset := index.decode_u32(at + 8); var stored := index.decode_u32(at + 12); var raw := index.decode_u32(at + 16)
		var expected := eager.slice(offset, offset + stored).decompress(raw, FileAccess.COMPRESSION_BROTLI)
		if source.block(offset, stored, raw) != expected: mismatches += 1
		expected_read += stored
		if i == 0: check(source.metrics().read_bytes < eager.size(), "first tile reads only index and block: " + path)
	check(mismatches == 0, "all %d blocks match eager decompression: %s" % [count, path])
	check(source.metrics().read_bytes == expected_read, "reported bytes equal actual requested indexed ranges")
	check(source.metrics().cache_bytes <= 64 * 1024, "cache remains bounded during complete scan")
	var report := source.metrics()
	report.blocks_compared = count; report.mismatches = mismatches
	report.equivalence_scan_usec = Time.get_ticks_usec() - started
	report.measurement = "local block equivalence, OS disk cache uncontrolled; not gameplay FPS"
	print("CHUNK_BENCHMARK|", JSON.stringify(report))
