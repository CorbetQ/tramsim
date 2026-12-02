class_name CityChunkSource
extends RefCounted
## Indexed LOCAL file/PCK access. Each read owns its FileAccess cursor: a source is
## owned by one builder, never a shared mutable cursor between worker and camera.
## The cache counts decoded PackedByteArray payloads, not allocator/RSS overhead.
const DEFAULT_CACHE_BYTES := 2 * 1024 * 1024
const MAX_BLOCK_BYTES := 64 * 1024 * 1024
var path := ""
var file_size := 0
var cache_limit_bytes := DEFAULT_CACHE_BYTES
var _cache: Dictionary = {}
var _lru: Array[String] = []
var _cache_bytes := 0
var _read_bytes := 0
var _read_ops := 0
var _cache_hits := 0
var _cache_misses := 0
var _evictions := 0
var _errors := 0
var _read_usec := 0
var _decompress_usec := 0
var _peak_cache_bytes := 0
var last_error := ""

func open(local_path: String) -> bool:
	clear_cache()
	path = ""; file_size = 0
	_read_bytes = 0; _read_ops = 0; _cache_hits = 0; _cache_misses = 0; _evictions = 0; _errors = 0; last_error = ""
	_read_usec = 0; _decompress_usec = 0; _peak_cache_bytes = 0
	# Resource packs mounted by the application are accessed through res:// too.
	if not (local_path.begins_with("res://") or local_path.begins_with("user://")):
		_fail("Expected a local resource or user file"); return false
	var file := FileAccess.open(local_path, FileAccess.READ)
	if file == null:
		_fail("Cannot open " + local_path); return false
	file_size = file.get_length(); path = local_path
	return true

func _fail(reason: String) -> void:
	_errors += 1; last_error = reason

func read_range(offset: int, size: int) -> PackedByteArray:
	if path == "" or offset < 0 or size < 0 or size > MAX_BLOCK_BYTES or offset > file_size or size > file_size - offset:
		_fail("Invalid indexed range"); return PackedByteArray()
	if size == 0: return PackedByteArray()
	var started := Time.get_ticks_usec()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_fail("Cannot reopen " + path); return PackedByteArray()
	file.seek(offset)
	var bytes := file.get_buffer(size)
	_read_ops += 1; _read_bytes += bytes.size()
	_read_usec += Time.get_ticks_usec() - started
	if bytes.size() != size:
		_fail("Short indexed read"); return PackedByteArray()
	return bytes

## decoded_size < 0 means an uncompressed block. Cache identity includes the
## complete range, so neither adjacent records nor different decoders alias.
func block(offset: int, stored_size: int, decoded_size: int = -1) -> PackedByteArray:
	var key := "%d:%d:%d" % [offset, stored_size, decoded_size]
	if _cache.has(key):
		_cache_hits += 1; _lru.erase(key); _lru.append(key)
		return _cache[key]
	_cache_misses += 1
	if decoded_size == 0 or decoded_size > MAX_BLOCK_BYTES or decoded_size < -1:
		_fail("Invalid decoded block size"); return PackedByteArray()
	var bytes := read_range(offset, stored_size)
	if bytes.size() != stored_size: return PackedByteArray()
	if decoded_size >= 0:
		var started := Time.get_ticks_usec()
		bytes = bytes.decompress(decoded_size, FileAccess.COMPRESSION_BROTLI)
		_decompress_usec += Time.get_ticks_usec() - started
		if bytes.size() != decoded_size:
			_fail("Invalid compressed block"); return PackedByteArray()
	if bytes.size() <= cache_limit_bytes and not bytes.is_empty():
		while _cache_bytes + bytes.size() > cache_limit_bytes and not _lru.is_empty(): _evict()
		_cache[key] = bytes; _lru.append(key); _cache_bytes += bytes.size()
		_peak_cache_bytes = maxi(_peak_cache_bytes, _cache_bytes)
	return bytes

func _evict() -> void:
	var key: String = _lru.pop_front()
	_cache_bytes -= (_cache[key] as PackedByteArray).size()
	_cache.erase(key); _evictions += 1

func set_cache_limit(bytes: int) -> void:
	cache_limit_bytes = maxi(0, bytes)
	while _cache_bytes > cache_limit_bytes and not _lru.is_empty(): _evict()

func clear_cache() -> void:
	_cache.clear(); _lru.clear(); _cache_bytes = 0

func metrics() -> Dictionary:
	return {"path":path, "file_bytes":file_size, "read_bytes":_read_bytes,
		"read_ops":_read_ops, "cache_hits":_cache_hits, "cache_misses":_cache_misses,
		"cache_bytes":_cache_bytes, "cache_limit_bytes":cache_limit_bytes,
		"peak_cache_bytes":_peak_cache_bytes, "read_usec":_read_usec,
		"decompress_usec":_decompress_usec, "cached_blocks":_cache.size(),
		"evictions":_evictions, "errors":_errors}
