@tool
class_name TextureAtlas
extends AnimateSymbolLibrary


enum BlendMode {
	ADD = 0,
	ALPHA = 1,
	DARKEN = 2,
	DIFFERENCE = 3,
	ERASE = 4,
	HARD_LIGHT = 5,
	INVERT = 6,
	LAYER = 7,
	LIGHTEN = 8,
	MULTIPLY = 9,
	NORMAL = 10,
	OVERLAY = 11,
	SCREEN = 12,
	SHADER = 13,
	SUBTRACT = 14,
}

enum SymbolType {
	GRAPHIC = 0,
	MOVIE_CLIP
	# TODO: BUTTONs
}

enum SymbolLoopMode {
	LOOP = 0,
	PLAY_ONCE,
	SINGLE_FRAME,
	REVERSE_PLAY_ONCE, # TODO: Implement
	REVERSE_LOOP # TODO: Implement
}

const MATERIAL_LIST: Array[StringName] = [
	&"default",
	&"blend_add",
	&"blend_subtract",
	&"other_blends",
]

## Path to any file in the animation path (like Animation.json, spritemap1.json, etc),
## or the folder that contains those files.
@export_dir var folder: String = "":
	set(v):
		if folder != v:
			folder = v

			if not folder.get_extension().is_empty():
				folder = folder.get_base_dir()
			elif folder.ends_with("/"):
				folder = folder.left(-1)

			parse()
			path_changed.emit()

# TODO: fix the impl for this
## For movie clips to play more like in a SWF, set to true.
@export var movie_clips_play: bool = false:
	set(v):
		if movie_clips_play != v:
			movie_clips_play = v
			redraw_requested.emit()

## Clips the edges outside of each part of the spritemap (to help prevent edge bleeding, may not always be desired)
@export var clip_texture_uvs: bool = false:
	set(v):
		if clip_texture_uvs != v:
			clip_texture_uvs = v
			redraw_requested.emit()

## Flips sprite after doing centering, offset, and other calculations. Can be desirable if there
## are offsets that make the more "technically accurate" flipping method flip not based on the
## center of the sprite.
@export var flip_after_offsets: bool = false:
	set(v):
		if flip_after_offsets != v:
			flip_after_offsets = v
			redraw_requested.emit()

## Uses a simpler form of rendering the atlas that takes less time but doesn't support
## more "advanced" features like Blend Modes, Masking, etc.[br][br]
## Use if you need better performance (usually with a lot of TAs at once)
## and don't need those more complex features.
@export_enum("Full", "Performance") var render_mode: String = "Full":
	set(v):
		if render_mode != v:
			render_mode = v
			redraw_requested.emit()
			notify_property_list_changed()

## Override internal default materials used by [TextureAtlas]
var override_enable := false:
	set(v):
		if override_enable != v:
			override_enable = v
			redraw_requested.emit()

var override_default: Material = null:
	set(v):
		if override_default != v:
			override_default = v
			redraw_requested.emit()

var override_blend_add: Material = null:
	set(v):
		if override_blend_add != v:
			override_blend_add = v
			redraw_requested.emit()

var override_blend_subtract: Material = null:
	set(v):
		if override_blend_subtract != v:
			override_blend_subtract = v
			redraw_requested.emit()

var override_other_blends: Material = null:
	set(v):
		if override_other_blends != v:
			override_other_blends = v
			redraw_requested.emit()

var spritemap: Dictionary[StringName, AtlasTexture] = {}
var symbols: Dictionary[StringName, TextureAtlasSymbol] = {}
var framerate: float = 24.0
var stage_symbol: StringName = &""
var stage_transform: Transform2D = Transform2D.IDENTITY

var _internal_materials: Dictionary[StringName, Material]


static func parse_matrix(matrix: Variant) -> Transform2D:
	if matrix is Dictionary:
		return Transform2D(
			Vector2(matrix["m00"], matrix["m01"]),
			Vector2(matrix["m10"], matrix["m11"]),
			Vector2(matrix["m30"], matrix["m31"]),
		)
	elif matrix is Array:
		if matrix.size() >= 6 and matrix.size() < 14:
			return Transform2D(
				Vector2(matrix[0], matrix[1]),
				Vector2(matrix[2], matrix[3]),
				Vector2(matrix[4], matrix[5]),
			)
		elif matrix.size() >= 14:
			return Transform2D(
				Vector2(matrix[0], matrix[1]),
				Vector2(matrix[4], matrix[5]),
				Vector2(matrix[12], matrix[13]),
			)

	return Transform2D.IDENTITY


func _get_property_list() -> Array[Dictionary]:
	var properties: Array[Dictionary] = []
	if Engine.is_editor_hint() and render_mode == "Full":
		properties.push_back({
			"name": &"Rendering Options",
			"type": TYPE_NIL,
			"usage": PROPERTY_USAGE_GROUP,
		})

		properties.push_back({
			"name": &"Override Materials",
			"type": TYPE_NIL,
			"usage": PROPERTY_USAGE_SUBGROUP,
			"hint_string": "override_",
		})

		properties.push_back({
			"name": &"override_enable",
			"type": TYPE_BOOL,
			"hint": PROPERTY_HINT_GROUP_ENABLE,
			"usage": PROPERTY_USAGE_DEFAULT,
		})

		for name: StringName in MATERIAL_LIST:
			properties.push_back({
				"name": &"override_%s" % name,
				"type": TYPE_OBJECT,
				"usage": PROPERTY_USAGE_DEFAULT,
			})

	return properties


func parse(reparse: bool = false) -> void:
	redraw_requested.emit()

	if not reparse:
		var cache_path := "%s/Animation_cached.res" % [folder]
		if ResourceLoader.exists(cache_path):
			var cached: Resource = load(cache_path)
			if is_instance_valid(cached) and cached is TextureAtlasCache:
				cached.apply_to_atlas(self)
				has_symbols_with_commas = check_symbols_have_commas(get_symbol_list())
				symbols_changed.emit()
				return

	symbols.clear()
	spritemap.clear()

	var animation_json := "%s/Animation.json" % [folder]
	if not ResourceLoader.exists(animation_json):
		printerr("Atlas path (%s) is missing Animation.json!" % [folder])
		return

	TextureAtlasSpritemap.load_spritemaps(folder, spritemap)
	_load_animation()
	_calculate_rects()

	has_symbols_with_commas = check_symbols_have_commas(get_symbol_list())
	symbols_changed.emit()


func cache() -> void:
	TextureAtlasCache.save_from_atlas(self)


func draw_2d(target: AnimateSymbol2D) -> void:
	target._cached_rects.clear()
	target._detach_symbol_instance_rids()

	var symbol := _get_symbol_full(target.symbol)
	if not symbols.has(symbol):
		target._clear_canvas_item(true)
		return

	var transform := _get_transform_2d(target)
	var target_item := target.get_canvas_item()
	var frame := target.frame
	if has_frame_label(symbol, target.frame_label):
		frame += symbols[symbol].frame_labels[target.frame_label].start_index

	match render_mode:
		"Performance":
			_internal_materials.clear()
			var has_rids := target._has_active_symbol_instance_rids()
			var perf_ctx: Dictionary = {}
			if has_rids:
				target._clear_canvas_item(false)
				target._reset_canvas_item_pool()
				perf_ctx = {
					&"pool": target._canvas_item_pool,
					&"pool_index": -1,
					&"draw_index": 0,
					&"current_item": RID(),
					&"force_new_item": true,
				}
			else:
				target._clear_canvas_item(true)

			_draw_2d_performance(
				symbols[symbol],
				frame,
				transform,
				target.self_modulate,
				target_item,
				target,
				String(symbol),
				transform,
				perf_ctx,
			)
		"Full":
			if _internal_materials.is_empty():
				_internal_materials = {
					&"default": load("res://addons/gdanimate/formats/texture_atlas/shaders/default_material.tres"),
					&"blend_add": load("res://addons/gdanimate/formats/texture_atlas/shaders/additive_material.tres"),
					&"blend_subtract": load("res://addons/gdanimate/formats/texture_atlas/shaders/subtract_material.tres"),
					&"other_blends": load("res://addons/gdanimate/formats/texture_atlas/shaders/other_blends.tres"),
				}

			var state := TextureAtlasDrawState.new()
			state.item_pool = target._canvas_item_pool
			state.materials = _internal_materials.duplicate()
			state.texture_filter = target.texture_filter as RenderingServer.CanvasItemTextureFilter
			state.texture_repeat = target.texture_repeat as RenderingServer.CanvasItemTextureRepeat
			state.light_mask = target.light_mask
			state.visibility_layer = target.visibility_layer
			state.backbuffer_transform = target._get_backbuffer_transform() * transform
			state.bounding_box_cache = target._cached_rects
			state.color_matrix.color_multipliers = target.self_modulate

			if is_instance_valid(target.material):
				state.materials[&"default"] = target.material

			if override_enable:
				for name: StringName in MATERIAL_LIST:
					var material := get(&"override_%s" % name)
					if is_instance_valid(material):
						state.materials[name] = material

			target._clear_canvas_item(false)
			target._reset_canvas_item_pool()

			var root_item := state.get_next_item()
			RenderingServer.canvas_item_set_draw_behind_parent(root_item, true)
			RenderingServer.canvas_item_set_parent(root_item, target_item)
			RenderingServer.canvas_item_set_draw_index(root_item, state.next_draw_index())
			RenderingServer.canvas_item_set_transform(root_item, transform)

			_draw_2d_full(
				symbols[symbol],
				frame,
				state,
				root_item,
				target,
				String(symbol),
				transform,
			)


func update_2d(target: AnimateSymbol2D) -> void:
	if Engine.is_editor_hint():
		return

	var backbuffer_transform := target._get_backbuffer_transform() * _get_transform_2d(target)
	for rid: RID in target._cached_rects:
		RenderingServer.canvas_item_set_copy_to_backbuffer(
			rid,
			true,
			backbuffer_transform * target._cached_rects[rid],
		)


func get_framerate() -> float:
	return framerate


func get_filename() -> StringName:
	return StringName(folder.get_file())


func get_symbol_list() -> PackedStringArray:
	return symbols.keys()


func get_symbol_length(key: StringName) -> int:
	var symbol := _get_symbol_full(key)
	if has_symbol(symbol):
		return symbols[symbol].length
	else:
		return 0


func get_symbol_rect(key: StringName) -> Rect2:
	var symbol := _get_symbol_full(key)
	if not has_symbol(key):
		return Rect2()
	else:
		return symbols[key].rect


func has_symbol(symbol: StringName) -> bool:
	return symbol in symbols


func get_frame_label_list(symbol: StringName) -> PackedStringArray:
	var key := _get_symbol_full(symbol)
	if not has_symbol(key):
		return []
	else:
		return symbols[key].frame_labels.keys()


func get_frame_label_length(symbol: StringName, label: StringName) -> int:
	var key := _get_symbol_full(symbol)
	if not has_frame_label(symbol, label):
		return 0
	else:
		return symbols[key].frame_labels[label].length


func has_frame_label(symbol: StringName, label: StringName) -> bool:
	var key := _get_symbol_full(symbol)
	if not has_symbol(key):
		return false
	else:
		return label in symbols[key].frame_labels


func _get_symbol_full(symbol: StringName) -> StringName:
	var use_stage := not has_symbol(symbol)
	if use_stage and not stage_symbol.is_empty():
		symbol = stage_symbol

	if not has_symbol(symbol):
		return &""
	else:
		return symbol


func sync_symbol_instances(target: AnimateSymbol2D) -> void:
	target._begin_symbol_instance_sync()

	var root_symbol := _get_symbol_full(target.symbol)
	if not has_symbol(root_symbol):
		return

	var root_frame := target.frame
	if has_frame_label(root_symbol, target.frame_label):
		root_frame += symbols[root_symbol].frame_labels[target.frame_label].start_index

	_sync_symbol_instances_recursive(
		target,
		root_symbol,
		root_frame,
		String(root_symbol),
		_get_transform_2d(target),
	)


func _sync_symbol_instances_recursive(
	target: AnimateSymbol2D,
	symbol_name: StringName,
	frame: int,
	path: String,
	parent_canvas_transform: Transform2D,
) -> void:
	if not symbols.has(symbol_name):
		return

	var symbol := symbols[symbol_name]
	for layer_index: int in symbol.layers_draw_order:
		var layer := symbol.layers[layer_index]
		if layer.visible == false:
			continue
		if not frame in layer.frame_range or not layer.frame_indexes.has(frame):
			continue

		var layer_frame := layer.frames[layer.frame_indexes[frame]]
		for element_index: int in layer_frame.elements.size():
			var element := layer_frame.elements[element_index]
			if element.visible == false:
				continue
			if element is not TextureAtlasSymbolInstance:
				continue

			var symbol_element := element as TextureAtlasSymbolInstance
			var child_symbol := symbols.get(symbol_element.key) as TextureAtlasSymbol
			if not is_instance_valid(child_symbol):
				continue

			var child_path := "%s/%d:%d" % [path, layer_index, element_index]
			var base_frame: int = symbol_element.get_frame_after(
				frame - layer_frame.starting_index,
				child_symbol.length,
				movie_clips_play,
			)

			var instance := target._get_or_create_symbol_instance(child_path)
			instance._update_state(
				symbol_element.key,
				layer.name,
				layer_index,
				element_index,
				child_symbol.length,
				base_frame,
				symbol_element.transform,
				parent_canvas_transform,
			)
			target._active_symbol_instance_paths.push_back(child_path)

			var child_frame := instance.get_effective_frame(base_frame, child_symbol.length)
			_sync_symbol_instances_recursive(
				target,
				symbol_element.key,
				child_frame,
				child_path,
				instance.canvas_transform,
			)


func _get_next_performance_item(
	perf_ctx: Dictionary,
	parent: RID,
	animate_target: AnimateSymbol2D,
) -> RID:
	var pool: Array[RID] = perf_ctx[&"pool"]
	var pool_index: int = perf_ctx[&"pool_index"] + 1
	perf_ctx[&"pool_index"] = pool_index

	var item: RID
	if pool_index >= pool.size():
		item = RenderingServer.canvas_item_create()
		pool.push_back(item)
	else:
		item = pool[pool_index]

	if item.is_valid():
		var next_draw_index: int = perf_ctx[&"draw_index"] + 1
		perf_ctx[&"draw_index"] = next_draw_index
		RenderingServer.canvas_item_set_parent(item, parent)
		RenderingServer.canvas_item_set_draw_index(item, next_draw_index)
		RenderingServer.canvas_item_set_transform(item, Transform2D.IDENTITY)
		RenderingServer.canvas_item_set_interpolated(item, false)
		RenderingServer.canvas_item_set_material(item, RID())
		RenderingServer.canvas_item_set_use_parent_material(item, true)
		RenderingServer.canvas_item_set_light_mask(item, animate_target.light_mask)
		RenderingServer.canvas_item_set_visibility_layer(item, animate_target.visibility_layer)
		RenderingServer.canvas_item_set_default_texture_filter(
			item,
			animate_target.texture_filter as RenderingServer.CanvasItemTextureFilter,
		)
		RenderingServer.canvas_item_set_default_texture_repeat(
			item,
			animate_target.texture_repeat as RenderingServer.CanvasItemTextureRepeat,
		)
		RenderingServer.canvas_item_set_copy_to_backbuffer(item, false, Rect2())

	perf_ctx[&"current_item"] = item
	perf_ctx[&"force_new_item"] = false
	return item


func _draw_2d_performance(
	symbol: TextureAtlasSymbol,
	frame: int,
	transform: Transform2D,
	modulate: Color,
	target: RID,
	animate_target: AnimateSymbol2D,
	instance_path: String,
	canvas_transform: Transform2D,
	perf_ctx: Dictionary,
) -> void:
	var use_items := not perf_ctx.is_empty()

	for layer_index: int in symbol.layers_draw_order:
		var layer := symbol.layers[layer_index]
		if layer.visible == false:
			continue
		if not frame in layer.frame_range:
			continue
		if not layer.frame_indexes.has(frame):
			continue

		var layer_frame := layer.frames[layer.frame_indexes[frame]]
		for element_index: int in layer_frame.elements.size():
			var element := layer_frame.elements[element_index]
			if element.visible == false:
				continue

			if element is TextureAtlasSprite:
				if element.key not in spritemap:
					continue

				var draw_target := target
				if use_items:
					var current_item: RID = perf_ctx[&"current_item"]
					if perf_ctx[&"force_new_item"] or not current_item.is_valid():
						draw_target = _get_next_performance_item(perf_ctx, target, animate_target)
					else:
						draw_target = current_item

				var texture := spritemap[element.key]
				texture.filter_clip = clip_texture_uvs
				element.draw(draw_target, {
					&"texture": texture,
					&"transform": transform,
					&"modulate": modulate,
				})
			elif element is TextureAtlasSymbolInstance:
				var symbol_element := element as TextureAtlasSymbolInstance
				var child_symbol := symbols.get(symbol_element.key) as TextureAtlasSymbol
				if not is_instance_valid(child_symbol):
					continue

				var child_path := "%s/%d:%d" % [instance_path, layer_index, element_index]
				var base_frame: int = symbol_element.get_frame_after(
					frame - layer_frame.starting_index,
					child_symbol.length,
					movie_clips_play,
				)
				var child_frame := base_frame
				var effective_transform: Transform2D = symbol_element.transform
				var child_canvas_transform := canvas_transform * effective_transform
				var instance := animate_target._get_tracked_symbol_instance(child_path)
				if instance != null:
					effective_transform = instance._update_state(
						symbol_element.key,
						layer.name,
						layer_index,
						element_index,
						child_symbol.length,
						base_frame,
						symbol_element.transform,
						canvas_transform,
					)
					child_frame = instance.get_effective_frame(base_frame, child_symbol.length)
					child_canvas_transform = instance.canvas_transform

				var child_modulate: Color = modulate * (
					Color.WHITE if not symbol_element.color_matrix
					else symbol_element.color_matrix.color_multipliers
				)

				if use_items and instance != null and instance.has_canvas_item():
					var instance_rid := instance._rid
					var next_draw_index: int = perf_ctx[&"draw_index"] + 1
					perf_ctx[&"draw_index"] = next_draw_index
					RenderingServer.canvas_item_set_parent(instance_rid, target)
					RenderingServer.canvas_item_set_draw_index(instance_rid, next_draw_index)
					RenderingServer.canvas_item_set_transform(instance_rid, transform * effective_transform)
					perf_ctx[&"force_new_item"] = true

					_draw_2d_performance(
						child_symbol,
						child_frame,
						Transform2D.IDENTITY,
						child_modulate,
						instance_rid,
						animate_target,
						child_path,
						child_canvas_transform,
						perf_ctx,
					)

					perf_ctx[&"force_new_item"] = true
				else:
					_draw_2d_performance(
						child_symbol,
						child_frame,
						transform * effective_transform,
						child_modulate,
						target,
						animate_target,
						child_path,
						child_canvas_transform,
						perf_ctx,
					)


func _draw_2d_full(
	symbol: TextureAtlasSymbol,
	frame: int,
	state: TextureAtlasDrawState,
	target: RID,
	animate_target: AnimateSymbol2D,
	instance_path: String,
	root_transform: Transform2D,
) -> void:
	var start_transform := state.local_transform
	var start_bounds := state.bounding_box
	var start_blend := state.blend_mode
	var start_color_matrix := state.color_matrix

	for layer_index: int in symbol.layers_draw_order:
		var layer := symbol.layers[layer_index]
		if layer.visible == false:
			continue
		if not frame in layer.frame_range:
			continue
		if not layer.frame_indexes.has(frame):
			continue

		if not layer.clipped_by.is_empty():
			state.masked = true

		if layer.clipping:
			state.masker = true

		var layer_frame := layer.frames[layer.frame_indexes[frame]]
		var current_item: RID
		for element_index: int in layer_frame.elements.size():
			var element := layer_frame.elements[element_index]
			if element.visible == false:
				continue

			current_item = state.get_current_item()

			state.blend_mode = start_blend
			state.color_matrix = start_color_matrix
			state.local_transform = start_transform
			state.bounding_box = start_bounds

			if element is TextureAtlasSprite:
				if element.key not in spritemap:
					continue

				var texture := spritemap[element.key]
				texture.filter_clip = clip_texture_uvs

				var needs_backbuffer := state.blend_needs_backbuffer(state.blend_mode)
				if needs_backbuffer:
					state.bounding_box = state.bounding_box.merge(
						state.local_transform * element.backbuffer_rect,
					)

				if (
					state.force_new_item or
					state.item_masker != state.masker or
					state.item_masked != state.masked or
					state.item_blend_mode != state.blend_mode or
					state.item_color_matrix.color_offsets != state.color_matrix.color_offsets
				):
					current_item = state.get_next_item()
					state.force_new_item = false
					RenderingServer.canvas_item_set_parent(current_item, target)
					RenderingServer.canvas_item_set_draw_index(current_item, state.next_draw_index())
					state.bounding_box_cache[current_item] = state.item_to_root_transform * state.bounding_box

				if needs_backbuffer and state.bounding_box != state.item_bounding_box:
					state.item_bounding_box = state.bounding_box
					state.bounding_box_cache[current_item] = state.item_to_root_transform * state.bounding_box

					RenderingServer.canvas_item_set_copy_to_backbuffer(
						current_item,
						true,
						state.get_backbuffer_rect(),
					)

				element.draw(current_item, {
					&"texture": texture,
					&"transform": state.local_transform,
					&"modulate": state.color_matrix.color_multipliers,
				})
			elif element is TextureAtlasSymbolInstance:
				var symbol_element := element as TextureAtlasSymbolInstance
				var child_symbol := symbols.get(symbol_element.key) as TextureAtlasSymbol
				if not is_instance_valid(child_symbol):
					continue

				var child_path := "%s/%d:%d" % [instance_path, layer_index, element_index]
				var base_frame: int = symbol_element.get_frame_after(
					frame - layer_frame.starting_index,
					child_symbol.length,
					movie_clips_play,
				)
				var child_frame := base_frame
				var effective_transform: Transform2D = symbol_element.transform
				var instance := animate_target._get_tracked_symbol_instance(child_path)
				if instance != null:
					var parent_canvas_transform := root_transform * state.item_to_root_transform * state.local_transform
					effective_transform = instance._update_state(
						symbol_element.key,
						layer.name,
						layer_index,
						element_index,
						child_symbol.length,
						base_frame,
						symbol_element.transform,
						parent_canvas_transform,
					)
					child_frame = instance.get_effective_frame(base_frame, child_symbol.length)

				if symbol_element.color_matrix:
					state.color_matrix = TextureAtlasColorMatrix.apply_to_other(
						state.color_matrix,
						symbol_element.color_matrix,
					)

				if (
					start_blend == BlendMode.NORMAL and
					state.blend_mode != symbol_element.blend_mode
				):
					state.blend_mode = symbol_element.blend_mode

				if instance != null and instance.has_canvas_item() and not state.masker:
					var instance_rid := instance._rid
					var item_transform := state.local_transform * effective_transform
					RenderingServer.canvas_item_set_parent(instance_rid, target)
					RenderingServer.canvas_item_set_draw_index(instance_rid, state.next_draw_index())
					RenderingServer.canvas_item_set_transform(instance_rid, item_transform)
					if state.masked:
						state.masked_items.push_back(instance_rid)

					var start_item_to_root := state.item_to_root_transform
					var start_masked := state.masked
					var start_masker := state.masker
					var start_masked_items := state.masked_items

					state.item_to_root_transform = start_item_to_root * item_transform
					state.local_transform = Transform2D.IDENTITY
					state.bounding_box = Rect2()
					state.masked = false
					state.masker = false
					state.masked_items = []
					state.force_new_item = true

					_draw_2d_full(
						child_symbol,
						child_frame,
						state,
						instance_rid,
						animate_target,
						child_path,
						root_transform,
					)

					state.item_to_root_transform = start_item_to_root
					state.masked = start_masked
					state.masker = start_masker
					state.masked_items = start_masked_items
					state.force_new_item = true
				else:
					state.local_transform *= effective_transform
					_draw_2d_full(
						child_symbol,
						child_frame,
						state,
						target,
						animate_target,
						child_path,
						root_transform,
					)

		if not layer.clipped_by.is_empty():
			state.masked = false

		if layer.clipping:
			state.masked_items.clear()
			state.masker = false


func _calculate_rects() -> void:
	for key: StringName in symbols:
		symbols[key].calculate_rect(symbols, spritemap)


func _get_transform_2d(target: AnimateSymbol2D) -> Transform2D:
	var symbol: StringName = target.symbol
	var use_stage: bool = not symbols.has(target.symbol)
	if use_stage and not stage_symbol.is_empty():
		symbol = stage_symbol

	if not symbols.has(symbol):
		return Transform2D.IDENTITY

	var transform := Transform2D.IDENTITY
	var rect := get_symbol_rect(symbol)
	transform = transform.translated(
		-rect.position - (rect.size / 2.0),
	)

	if not flip_after_offsets:
		transform = transform.scaled(
			Vector2(
				-1.0 if target.flip_h else 1.0,
				-1.0 if target.flip_v else 1.0,
			)
		)

	if not target.centered:
		transform = transform.translated(
			rect.position + (rect.size / 2.0),
		)

	if use_stage and not target.centered:
		transform *= stage_transform

	transform = transform.translated(target.offset)

	if flip_after_offsets:
		transform = transform.scaled(
			Vector2(
				-1.0 if target.flip_h else 1.0,
				-1.0 if target.flip_v else 1.0,
			)
		)

	return transform


func _load_animation() -> void:
	var raw_json: String = FileAccess.get_file_as_string("%s/Animation.json" % [folder])
	var json: Variant = JSON.parse_string(raw_json)
	if json == null:
		printerr("Failed to parse %s/Animation.json as JSON!" % folder)
		return

	if json is not Dictionary:
		printerr("Animation JSON must be a Dictionary!")
		return

	json = json as Dictionary

	var optimized: bool = json.has("AN")
	if ResourceLoader.exists("%s/metadata.json" % folder):
		var meta_raw_json: String = FileAccess.get_file_as_string("%s/metadata.json" % [folder])
		var meta_json: Variant = JSON.parse_string(meta_raw_json)
		if meta_json == null:
			printerr("Failed to parse %s/metadata.json as JSON!" % folder)
			return

		if meta_json is not Dictionary:
			print("Metadata JSON must be a Dictionary!")
			return

		meta_json = meta_json as Dictionary
		framerate = meta_json.get("framerate", meta_json.get("FRT", 24.0))
	else:
		var meta: Dictionary = json.get("MD" if optimized else "metadata", {})
		framerate = meta.get("FRT" if optimized else "framerate", 24.0)

	if json.has("SD" if optimized else "SYMBOL_DICTIONARY"):
		var symbol_dict: Dictionary = json.get("SD" if optimized else "SYMBOL_DICTIONARY", {})
		var symbol_array: Array = symbol_dict.get("S" if optimized else "Symbols", [])
		TextureAtlasSymbolDictionary.parse_array(symbol_array, optimized, symbols)
	elif DirAccess.dir_exists_absolute("%s/LIBRARY" % folder):
		var dir: DirAccess = DirAccess.open("%s/LIBRARY" % folder)
		if dir == null:
			printerr("Failed to open %s/LIBRARY directory! Error: " % [
				folder,
				DirAccess.get_open_error(),
			])

			return

		TextureAtlasSymbolDictionary.load_symbols_directory(
			optimized,
			dir,
			"",
			symbols,
		)

	var main_animation: Dictionary = json.get("AN" if optimized else "ANIMATION", {})
	TextureAtlasSymbolDictionary.parse_symbol(main_animation, optimized, symbols)

	stage_symbol = main_animation.get("SN" if optimized else "SYMBOL_name")
	stage_transform = Transform2D.IDENTITY

	if main_animation.has("STI" if optimized else "StageInstance"):
		var stage: Dictionary = main_animation.get("STI" if optimized else "StageInstance", {})
		var instance: Dictionary = stage.get("SI" if optimized else "SYMBOL_Instance", {})

		if instance.has("MX" if optimized else "Matrix"):
			stage_transform = parse_matrix(instance.get("MX" if optimized else "Matrix"))
		elif instance.has("M3D" if optimized else "Matrix3D"):
			stage_transform = parse_matrix(instance.get("M3D" if optimized else "Matrix3D"))
