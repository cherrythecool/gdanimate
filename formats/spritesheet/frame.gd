@tool
class_name SpritesheetAtlasFrame
extends Resource


@export var name := &""
@export var region := Rect2()
@export var offset := Rect2()
@export var rotated := false


static func sort_by_name(a: SpritesheetAtlasFrame, b: SpritesheetAtlasFrame) -> bool:
	return String(a.name) < String(b.name)


static func get_filtered_frame(
	prefix: String,
	frame: int,
	atlas: SpritesheetAtlas,
) -> SpritesheetAtlasFrame:
	var frame_cache: Dictionary[String, Array] = atlas._internal_frames_cache

	if atlas.frames.is_empty():
		return null
	if not frame_cache.has(prefix):
		frame_cache[prefix] = get_filtered_frames(prefix, atlas)

	var filtered := frame_cache[prefix] as Array[SpritesheetAtlasFrame]
	if filtered.is_empty():
		return null
	else:
		return filtered[mini(frame, filtered.size() - 1)]


static func get_filtered_frames(
	filter: String,
	atlas: SpritesheetAtlas,
) -> Array[SpritesheetAtlasFrame]:
	if filter.strip_edges().is_empty():
		return atlas.frames.duplicate()
	else:
		return atlas.frames.filter(func(frame: SpritesheetAtlasFrame) -> bool:
			if not atlas.symbols.has(filter):
				return frame.name.begins_with(filter)

			return (
				frame.name.left(frame.name.length() - 4) == filter and
				frame.name.right(4).is_valid_int()
			)
		)


func draw_2d(canvas_item: RID, texture: Texture2D, draw_offset: Vector2, scale: Vector2) -> void:
	draw_offset -= offset.position

	if rotated:
		RenderingServer.canvas_item_add_set_transform(
			canvas_item,
			Transform2D(
				-PI / 2.0,
				Vector2(
					draw_offset.x,
					region.size.x + draw_offset.y,
				),
			),
		)
	else:
		RenderingServer.canvas_item_add_set_transform(
			canvas_item,
			Transform2D(
				0.0,
				draw_offset,
			),
		)

	RenderingServer.canvas_item_add_texture_rect_region(
		canvas_item,
		Rect2(
			Vector2.ZERO,
			region.size * scale,
		),
		texture,
		region,
	)


func get_bounding_box() -> Rect2:
	if rotated:
		return Rect2(
			-offset.position,
			Vector2(
				region.size.y,
				region.size.x,
			)
		)
	else:
		return Rect2(
			-offset.position,
			region.size
		)


func get_name_array() -> Array[Variant]:
	if name.length() < 4:
		return [name]

	var numbers_string := name.right(4)
	if numbers_string.is_valid_int():
		var animation_name := name.left(-4)
		return [animation_name, numbers_string.to_int()]
	else:
		return [name]


func _parse_sparrow(xml: XMLParser) -> void:
	name = xml.get_named_attribute_value_safe("name")
	region = Rect2(
		Vector2(
			xml.get_named_attribute_value_safe("x").to_float(),
			xml.get_named_attribute_value_safe("y").to_float(),
		),
		Vector2(
			xml.get_named_attribute_value_safe("width").to_float(),
			xml.get_named_attribute_value_safe("height").to_float(),
		)
	)

	if region.size == Vector2.ZERO and xml.has_attribute("w") and xml.has_attribute("h"):
		region.size = Vector2(
			xml.get_named_attribute_value_safe("w").to_float(),
			xml.get_named_attribute_value_safe("h").to_float(),
		)

	if xml.has_attribute("frameX") and xml.has_attribute("frameY"):
		offset.position = Vector2(
			xml.get_named_attribute_value_safe("frameX").to_float(),
			xml.get_named_attribute_value_safe("frameY").to_float(),
		)
	else:
		offset.position = Vector2.ZERO

	if xml.has_attribute("frameWidth") and xml.has_attribute("frameHeight"):
		offset.size = Vector2(
			xml.get_named_attribute_value_safe("frameWidth").to_float(),
			xml.get_named_attribute_value_safe("frameHeight").to_float(),
		)
	else:
		offset.size = region.size

	rotated = xml.get_named_attribute_value_safe("rotated") == "true"


func _parse_adobe_json(key: String, data: Dictionary) -> void:
	var region_source: Dictionary = data.get("frame", {})
	var offset_source: Dictionary = data.get("spriteSourceSize", {})

	name = key
	rotated = data.get("rotated", false) == true

	region = Rect2(
		Vector2(
			float(region_source.get("x", 0)),
			float(region_source.get("y", 0)),
		),
		Vector2(
			float(region_source.get("w", 0)),
			float(region_source.get("h", 0)),
		)
	)

	offset = Rect2(
		Vector2(
			-float(offset_source.get("x", 0)),
			-float(offset_source.get("y", 0)),
		),
		Vector2(
			float(offset_source.get("w", 0)),
			float(offset_source.get("h", 0)),
		)
	)
