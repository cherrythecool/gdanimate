@tool
class_name SpritesheetAtlas
extends AnimateSymbolLibrary


@export_file_path("*.xml", "*.json") var source_path: String:
	set(v):
		source_path = v
		parse()
		path_changed.emit()

@export_range(0.0, 100.0, 0.01, "or_greater") var framerate: float = 24.0

@export_group("Override Texture")
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "") var override_texture := false
@export var texture: Texture2D:
	set(v):
		texture = v
		redraw_requested.emit()

@export_group("")
@export_tool_button("Export", "SpriteFrames") var _export_spriteframes := export

@export_storage var frames: Array[SpritesheetAtlasFrame]
@export_storage var symbols: PackedStringArray

# Caches the relationship between symbols -> frames
# so that there is less time needed to filter the
# frames array every frame
var _internal_frames_cache: Dictionary[String, Array]

# Yes I really got to this point of optimization. I'm not kidding.
# (And it really does help performance a LITTLE).
var _internal_bounding_cache: Dictionary[String, Rect2]


func parse(reparse: bool = false) -> void:
	has_symbols_with_commas = false
	frames.clear()
	symbols.clear()
	_internal_frames_cache.clear()
	_internal_bounding_cache.clear()

	if not reparse:
		var cache_path: String = "%s_cached.res" % [source_path.get_basename()]
		if ResourceLoader.exists(cache_path, "SpritesheetAtlas"):
			var cached: SpritesheetAtlas = load(cache_path)
			framerate = cached.framerate
			frames = cached.frames
			texture = cached.texture
			symbols = cached.symbols
			check_symbols_have_commas(symbols)
			symbols_changed.emit()
			return

	if not FileAccess.file_exists(source_path):
		printerr("Failed to find spritesheet at path \"%s\"!" % [source_path])
		symbols_changed.emit()
		return

	var extension := source_path.get_extension().to_lower()
	if extension == "xml":
		_parse_sparrow()
	elif extension == "json":
		_parse_adobe_json()

	frames.sort_custom(SpritesheetAtlasFrame.sort_by_name)

	for frame: SpritesheetAtlasFrame in frames:
		var array: Array[Variant] = frame.get_name_array()
		if array.size() < 2:
			continue
		if not symbols.has(array[0]):
			symbols.push_back(array[0])

	has_symbols_with_commas = check_symbols_have_commas(symbols)
	has_frame_labels_with_commas = false
	symbols_changed.emit()


func cache() -> void:
	var cache_path := "%s_cached.res" % [source_path.get_basename()]
	if ResourceLoader.exists(cache_path) and not ResourceLoader.exists(cache_path, "SpritesheetAtlas"):
		printerr("Refusing to cache over path '%s' that has resource of different type. Try renaming that cache file to something else!" % cache_path)
		return

	take_over_path(cache_path)
	var error := ResourceSaver.save(
		self,
		cache_path,
		ResourceSaver.FLAG_COMPRESS + ResourceSaver.FLAG_REPLACE_SUBRESOURCE_PATHS,
	)

	if error != OK:
		printerr("Error caching SpritesheetAtlas to path '%s' with error %s!" % [cache_path, error])
	else:
		print("Successfully cached SpritesheetAtlas to path '%s'" % cache_path)


func draw_2d(target: AnimateSymbol2D) -> void:
	target._clear_canvas_item(true)

	var spritesheet_frame := SpritesheetAtlasFrame.get_filtered_frame(
		target.symbol,
		target.frame,
		self,
	)

	if not is_instance_valid(spritesheet_frame):
		return

	var canvas_item := target.get_canvas_item()
	var offset := target.offset
	if target.centered:
		offset -= get_symbol_rect(target.symbol).size / 2.0

	var scale := Vector2.ONE
	if target.flip_h:
		scale.x *= -1
	if target.flip_v:
		scale.y *= -1

	spritesheet_frame.draw_2d(canvas_item, texture, offset, scale)


func update_2d(_target: AnimateSymbol2D) -> void:
	pass


func get_framerate() -> float:
	return framerate


func get_filename() -> StringName:
	return StringName(source_path.get_file())


func get_symbol_list() -> PackedStringArray:
	return symbols


func get_symbol_length(key: StringName) -> int:
	if not _internal_frames_cache.has(key):
		_internal_frames_cache[key] = SpritesheetAtlasFrame.get_filtered_frames(key, self)

	return _internal_frames_cache[key].size()


func has_symbol(symbol: StringName) -> bool:
	return symbols.has(String(symbol))


func get_symbol_rect(symbol: StringName) -> Rect2:
	if not _internal_bounding_cache.has(symbol):
		var filtered: Array[SpritesheetAtlasFrame] = SpritesheetAtlasFrame.get_filtered_frames(
			symbol,
			self,
		)

		var bounding := Rect2()
		for frame: SpritesheetAtlasFrame in filtered:
			bounding = bounding.merge(frame.get_bounding_box())

		_internal_bounding_cache[symbol] = bounding

	return _internal_bounding_cache[symbol]


func get_frame_label_list(symbol: StringName) -> PackedStringArray:
	return []


func get_frame_label_length(symbol: StringName, label: StringName) -> int:
	return 0


func has_frame_label(symbol: StringName, label: StringName) -> bool:
	return false


func export() -> void:
	SpritesheetAtlasExporter.export(self)


func _parse_sparrow() -> void:
	var basename := source_path.get_basename()
	var xml := XMLParser.new()
	var open_error: Error = xml.open(source_path)
	if open_error != OK:
		printerr("Failed to open XML, error code: %s!" % [open_error])
		symbols_changed.emit()
		return

	while xml.read() != ERR_FILE_EOF:
		if xml.get_node_type() != XMLParser.NODE_ELEMENT:
			continue

		var node_name: String = xml.get_node_name().to_lower()
		match node_name:
			"textureatlas":
				if override_texture:
					continue
				var path: String = "%s/%s" % [
					source_path.get_base_dir(),
					xml.get_named_attribute_value_safe("imagePath"),
				]

				if not ResourceLoader.exists(path):
					path = "%s.png" % [basename]
				if ResourceLoader.exists(path):
					texture = load(ResourceUID.path_to_uid(path))
			"subtexture":
				var frame := SpritesheetAtlasFrame.new()
				frame._parse_sparrow(xml)
				frames.push_back(frame)


func _parse_adobe_json() -> void:
	var basename := source_path.get_basename()
	var json := JSON.new()
	var text := FileAccess.get_file_as_string(source_path)
	var open_error: Error = json.parse(text)
	if open_error != OK:
		printerr("Failed to open JSON, error code: %s!\nMessage: %s\nLine: %s" % [
			open_error,
			json.get_error_message(),
			json.get_error_line(),
		])
		symbols_changed.emit()
		return

	var data: Dictionary = json.data
	var meta: Dictionary = data.get("meta", {})
	var image_name: String = meta.get("image", "")
	if not override_texture:
		var path: String = "%s/%s" % [
			source_path.get_base_dir(),
			image_name,
		]

		if not ResourceLoader.exists(path):
			path = "%s.png" % [basename]
		if ResourceLoader.exists(path):
			texture = load(ResourceUID.path_to_uid(path))

	var frames_raw: Variant = data.get("frames")
	if frames_raw is Dictionary:
		for key: String in frames_raw.keys():
			var frame := SpritesheetAtlasFrame.new()
			frame._parse_adobe_json(key, frames_raw[key])
			frames.push_back(frame)
	elif frames_raw is Array:
		for frame_data: Dictionary in frames_raw:
			var frame := SpritesheetAtlasFrame.new()
			frame._parse_adobe_json(frame_data.get("filename", ""), frame_data)
			frames.push_back(frame)
	else:
		printerr("Failed to find proper 'frames' value in Adobe JSON! Value is: %s, not a dictionary or array." % frames_raw)
