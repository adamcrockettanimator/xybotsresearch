# Isolated experimental wall renderer for the coordinate-frame navigation branch.
# It intentionally leaves the original sprite renderer and its slot graphs alone:
# this child only hides the old transparent wall sprites and composites one master
# wall texture through projective quads derived from the live grid camera basis.
extends Node

@export var target_player_index := 0

var VIEW_SIZE := Vector2(160.0, 120.0)
const OVERSCAN_SIZE := Vector2(320.0, 240.0)
const OVERSCAN_STABLE_PATH := "res://assets/CoordinateFrames/coord_n_stable_overscan.png"
# The green rectangle in the user-authored overscan sheet records the exact
# legacy 160Ãƒâ€”120 coordinate frame.  Keeping this as the neutral crop makes the
# test fully reversible: with no crop motion, the runtime projection is pixel
# for pixel in its former place.
const OVERSCAN_REFERENCE_CROP_ORIGIN := Vector2(80.0, 32.0)
const WALL_LAYER1_PATH := "res://assets/Environment/Wall_Layer1.png"
const WALL_LAYER2_PATH := "res://assets/Environment/Wall_layer2.png"
const WINDOW_FRAME_TOP_PATH := "res://assets/Environment/Window_Frame_TopLayer.png"
const WINDOW_GLASS_MIDDLE_PATH := "res://assets/Environment/Window_Glass_MiddleLayer.png"
const WINDOW_SHADOW_BOTTOM_PATH := "res://assets/Environment/Window_Shadow_BottomLayer.png"
const CEILING_LAYER1_PATH := "res://assets/Environment/ceiling_layer1.png"
const CEILING_LAYER2_PATH := "res://assets/Environment/ceiling_layer2.png"
const MASTER_WALL_PATH := WALL_LAYER1_PATH
const RUNTIME_MASTER_WALL_MAIN_PATH := "res://assets/Environment/Runtime_Master_Wall_Main.png"
const RUNTIME_MASTER_WALL_MAIN_HEIGHT_PATH := "res://assets/Environment/Runtime_Master_Wall_Main_height.png"
const DEBUG_WALL_TEXTURE_PATHS := [
	"res://assets/Environment/stripeTest_1px.png",
	"res://assets/Environment/stripeTest_2px.png",
	"res://assets/Environment/stripeTest_4px.png",
	"res://assets/Environment/stripeTest_8px.png",
]
const RUNTIME_MASTER_WALL_TEXTURE_PATHS := [
	"res://assets/Environment/Runtime_Master_Wall.png",
	"res://assets/Environment/Runtime_Master_Wall_Main.png",
	"res://assets/Environment/Runtime_Master_Wall_Concrete.png",
	"res://assets/Environment/Runtime_Master_Wall_Wood.png",
]
const RUNTIME_FLOOR_TEXTURE_PATHS := [
	"res://assets/Environment/DirtRoad1.png",
	"res://assets/Environment/DirtRoad2.png",
	"res://assets/Environment/DirtRoad3.png",
	"res://assets/Environment/WoodFloor.png",
	"res://assets/Environment/WoodFloor2.png",
	"res://assets/Environment/SimpleWood.png",
]
const SHADER_PATH := "res://scripts/coordinate_frame_homography.gdshader"
const SINGLE_WALL_SHADER_PATH := "res://scripts/coordinate_frame_single_homography.gdshader"
const GPU_WALL_SHADER_PATH := "res://scripts/coordinate_frame_gpu_wall_homography.gdshader"
const GPU_PLANE_SHADER_PATH := "res://scripts/coordinate_frame_gpu_plane_homography.gdshader"
const SCREEN_OVERLAY_SHADER_PATH := "res://scripts/coordinate_frame_screen_overlay.gdshader"
const TEMPLATE_ROOT := "res://assets/CoordinateFrames/"
# The canvas shader needs three vec4 rows per wall.  A 96-wall allocation can
# exceed the portable fragment-uniform budget and silently leave the layer
# transparent.  The authored five-cell view has fewer than 32 useful edges,
# which is also the proven limit from the earlier working prototype.
const MAX_WALLS := 28
const NEAR_CLIP := 0.075
const MAX_DEPTH := 5.5
const TOWN_MAX_DEPTH := 18.0
const TOWN_HORIZON = preload("res://assets/Environment/Outdoor/day_horizon.png")
const TOWN_TIMBER_SHADER = preload("res://scripts/town_porch_timber.gdshader")
const STOREFRONT_PLANE_SHADER = preload("res://scripts/town_storefront_plane.gdshader")
const TOWN_HORIZON_SHADER = preload("res://scripts/coordinate_frame_day_horizon.gdshader")
# Match the Blender reference camera exactly: 28.8 mm / 36 mm Ãƒâ€” 160 px.
const FOCAL_LENGTH := 128.0
const CAMERA_CUTAWAY_DITHER_HALF_WIDTH_PIXELS := 26.0
const CAMERA_CUTAWAY_DITHER_INNER_PIXELS := 10.0
const CAMERA_CUTAWAY_DITHER_FADE_PIXELS := 72.0
# Inset the moving PNG silhouette only at its left/right edges. This filters
# run-frame edge wobble against a side wall without moving the fan's rear base
# away from a wall directly behind the cowboy.
const CAMERA_CUTAWAY_SILHOUETTE_SIDE_GUARD_PIXELS := 4.0
const HORIZON_Y := 31.5
## These are the Blender rig values expressed in one Godot grid-cell of width.
## Blender built each cell 2.0 units wide and 1.333 units tall, so its 0.75
## height fraction becomes 0.50 here and the wall top becomes 2/3.  Keeping
## this anisotropic cell is what registers the runtime projector to the red
## marker frames instead of merely looking broadly similar.
const VIRTUAL_CAMERA_HEIGHT := 0.5
const WALL_HEIGHT := 2.0 / 3.0
## Floor and wall quads meet at fractional logical-pixel coordinates.  Let the
## floor own one extra output pixel at every cell edge, then let the opaque wall
## pass draw over it.  This prevents a black, uncovered staircase from leaking
## through along the baseboard when the two independent projectors round their
## shared edge differently.
const FLOOR_EDGE_OVERDRAW_PIXELS := 2
const FLOOR_LIGHT_DITHER_NEAR_HALF_WIDTH_PIXELS := 3.0
const FLOOR_LIGHT_DITHER_FAR_HALF_WIDTH_PIXELS := 1.0
const FLOOR_LIGHT_DITHER_STEPS := 4
const TEMPLATE_CAMERA_REAR_OFFSET := 0.49
# World-projected actors are intentionally shorter than a wall.  This value was
# calibrated against the native 64-pixel character art at useful mid-range depths,
# but is now evaluated by the same perspective equation as the environment.
const CHARACTER_RENDER_METRICS = preload("res://scripts/character_render_metrics.gd")
const WORLD_ACTOR_HEIGHT := CHARACTER_RENDER_METRICS.WORLD_BODY_HEIGHT
# Bottom rail offset, rail spacing, plank height, and post height.
const TOWN_FENCE_HEIGHTS := Vector4(0.12, 0.308, 0.0, 0.55) * 0.36
# Character height comes directly from the camera perspective, except that the
# current camera square is capped at this largest safe display height. This
# prevents same-cell blowups without introducing visible LOD-size jumps.
const WORLD_ACTOR_NEAREST_CELL_DEPTH := 0.96
const WORLD_ACTOR_LOD_MAX_HEIGHT := CHARACTER_RENDER_METRICS.NATIVE_BODY_HEIGHT
# A player can physically stand slightly behind the rear-biased camera origin
# while still sharing its current cell. Keep that close body visible and draw
# it from the protected nearest-cell display depth instead of clipping it.
const WORLD_ACTOR_NEAR_VISIBILITY_DEPTH := -TEMPLATE_CAMERA_REAR_OFFSET
const WORLD_ACTOR_PROTECTED_DISPLAY_DEPTH := 0.72
const FOV_RATIO := 0.70
# Keep each captured diagonal frame on the same brisk cadence as the three
# authored lateral strafe stages (0.075 s each), rather than making a diagonal
# crossing more than twice as slow simply because its capture lives here.
const DIAGONAL_FRAME_SECONDS := 0.075
const PROFILE_LOG_PATH := "user://coordinate_runtime_profile.csv"
const PROFILE_LOG_INTERVAL_USEC := 1_000_000

var controller: Node
var runtime_floor_layer: Node2D
var floor_art_sprite: Sprite2D
var floor_render_image: Image
var floor_render_texture: ImageTexture
var floor_source_image: Image
var floor_source_texture: Texture2D
var floor_mip_images: Array[Image] = []
var town_roof_bounds := PackedVector4Array()
var town_ceiling_mask := 0
var town_cast_shadow_length := PackedFloat32Array()
var town_foundation_bounds := PackedVector4Array()
var town_foundation_count := 0
var storefront_planes: Array[ColorRect] = []
var town_variant_planes: Array[ColorRect] = []
var town_variant_plane_specs: Array[Dictionary] = []
var town_plane_occluder_count := 0
var town_variant_plane_bounds := PackedVector4Array()
var town_variant_plane_heights := PackedVector4Array()
var town_variant_walls: Dictionary = {}
var town_variant_porch_faces: Array[Dictionary] = []
var town_porch_supports: Dictionary = {}
var runtime_ceiling_layer: Node2D
var ceiling_art_sprite: Sprite2D
var ceiling_render_image: Image
var ceiling_render_texture: ImageTexture
var ceiling_layer1_image: Image
var ceiling_layer2_image: Image
var ceiling_layer1_texture: Texture2D
var ceiling_layer2_texture: Texture2D
var ceiling_layer1_mip_images: Array[Image] = []
var ceiling_layer2_mip_images: Array[Image] = []
var runtime_wall_layer: Node2D
var wall_art_sprite: Sprite2D
var wall_render_image: Image
var wall_render_texture: ImageTexture
var wall_source_image: Image
var wall_source_texture: Texture2D
var wall_height_image: Image
var wall_layer1_image: Image
var wall_layer2_image: Image
var wall_layer1_texture: Texture2D
var wall_layer2_texture: Texture2D
var window_frame_top_texture: Texture2D
var window_glass_middle_texture: Texture2D
var window_shadow_bottom_texture: Texture2D
var gpu_wall_shader: Shader
var web_town_wall_shaders: Dictionary[String, Shader] = {}
var gpu_wall_dummy_texture: ImageTexture
var gpu_wall_base_mip_texture: Texture2D
var gpu_wall_layer1_mip_texture: Texture2D
var gpu_wall_layer2_mip_texture: Texture2D
var gpu_floor_mip_texture: Texture2D
var gpu_ceiling_layer1_mip_texture: Texture2D
var gpu_ceiling_layer2_mip_texture: Texture2D
var gpu_wall_sprites: Array[Sprite2D] = []
var gpu_wall_materials: Array[ShaderMaterial] = []
var gpu_plane_shader: Shader
var gpu_floor_sprites: Array[Sprite2D] = []
var gpu_floor_materials: Array[ShaderMaterial] = []
var gpu_ceiling_sprites: Array[Sprite2D] = []
var gpu_ceiling_materials: Array[ShaderMaterial] = []
var runtime_black_backdrop: ColorRect
var coordinate_background: Sprite2D
var coordinate_screen_overlay: Sprite2D
var status: Label
var runtime_status: Label
var tuning_readout: Label
var tuning_readout_remaining := 0.0
var dither_radial_menu: Label
var dither_menu_open := false
var dither_menu_selection := 0
var dither_menu_right_stick := Vector2.ZERO
var last_signature := ""
var show_runtime_walls := true
var show_quad_outlines := false
var show_projection_points := false
var master_texture: Texture2D
var debug_wall_texture_index := -1
var runtime_master_wall_texture_index := -1
var active_wall_texture_label := "StripeTest"
var active_floor_texture_label := "WoodFloor2"
# Start the experiment with the wood floor selected; M still cycles through the
# full diagnostic floor list without rebuilding the maze or wall layout.
var floor_texture_index := 4
var last_wall_entries: Array[Dictionary] = []
var storefront_footprint_faces: Array[Dictionary] = []
var storefront_physical_face_indices: Dictionary = {}
var town_impact_surfaces: Dictionary = {}
var view_cutaway_cache_enabled := false
var view_cutaway_cache_origin := Vector2.INF
var view_cutaway_cache: Dictionary = {}
var camera_cutaway_opaque_width_cache := {}
var wall_mip_images: Array[Image] = []
var wall_layer1_mip_images: Array[Image] = []
var wall_layer2_mip_images: Array[Image] = []
# Keep the default wall pass on the same native-pixel, quantized sampling path
# as the floor and ceiling passes.  The GPU renderer now selects discrete mip
# levels itself; CPU is retained only for the optional EWA comparison pass.
var integer_uv_scale_snap_enabled := true
var wall_ewa_filter_enabled := false
# First semantic-material experiment: keep the wall's trim, wallpaper lattice,
# and paneling as named shader features instead of reducing the bitmap through
# its mip chain.  B compares this against the untouched bitmap path live.
var semantic_wall_material_enabled := true
# Logical-pixel floor for a semantic wallpaper lattice stroke. [ and ] adjust
# it live in quarter-pixel increments; 0.25 is the default thin-stroke look.
# Zero remains available as an intentionally un-clamped comparison.
var semantic_lattice_min_logical_line_width := 0.25
# Xbox RB toggles the GPU semantic-wall anisotropic coverage experiment.
var semantic_lattice_anisotropic_filter_enabled := true
# Toggle only the ordered dither between wall depth-light bands; it never
# changes the semantic wallpaper coverage or palette.
var wall_depth_light_dither_enabled := true
# O is an isolated grayscale view of the ordered depth-light dither on walls.
var wall_depth_light_dither_debug_enabled := false
# Shared across walls, floor, and ceiling: 0 is a continuous gradient; 2/4/8
# select ordered Bayer matrices.  The width preserves the previous 3 px near,
# 1 px far baseline while letting the player widen or narrow it live.
var depth_dither_matrix_size := 0
var depth_dither_near_half_width_pixels := 4.0
# Keep the procedural floor bound specifically to the WoodFloor2 comparison;
# M can still show the other authored floor assets unchanged. The ceiling is
# simple enough to use its semantic version continuously.
var semantic_floor_material_enabled := true
var semantic_ceiling_material_enabled := true
# Plane-only EWA controls. Their setters immediately update allocated floor and
# ceiling materials, making Inspector experiments visible without moving.
@export var semantic_plane_ewa_filter_enabled := true:
	set(value):
		semantic_plane_ewa_filter_enabled = value
		_apply_semantic_plane_ewa_tuning()
@export_range(0.25, 16.0, 0.05) var semantic_floor_ewa_min_major_footprint := 1.25:
	set(value):
		semantic_floor_ewa_min_major_footprint = value
		_apply_semantic_plane_ewa_tuning()
@export_range(1.0, 8.0, 0.05) var semantic_floor_ewa_min_anisotropy := 1.50:
	set(value):
		semantic_floor_ewa_min_anisotropy = value
		_apply_semantic_plane_ewa_tuning()
@export_range(1.0, 64.0, 0.25) var semantic_floor_ewa_flat_start_footprint := 8.0:
	set(value):
		semantic_floor_ewa_flat_start_footprint = value
		_apply_semantic_plane_ewa_tuning()
@export_range(1.0, 64.0, 0.25) var semantic_floor_ewa_flat_end_footprint := 24.0:
	set(value):
		semantic_floor_ewa_flat_end_footprint = value
		_apply_semantic_plane_ewa_tuning()
@export_range(0.25, 64.0, 0.05) var semantic_ceiling_ewa_min_major_footprint := 12.0:
	set(value):
		semantic_ceiling_ewa_min_major_footprint = value
		_apply_semantic_plane_ewa_tuning()
@export_range(1.0, 8.0, 0.05) var semantic_ceiling_ewa_min_anisotropy := 1.50:
	set(value):
		semantic_ceiling_ewa_min_anisotropy = value
		_apply_semantic_plane_ewa_tuning()
@export_range(1.0, 96.0, 0.25) var semantic_ceiling_ewa_flat_start_footprint := 24.0:
	set(value):
		semantic_ceiling_ewa_flat_start_footprint = value
		_apply_semantic_plane_ewa_tuning()
@export_range(1.0, 96.0, 0.25) var semantic_ceiling_ewa_flat_end_footprint := 48.0:
	set(value):
		semantic_ceiling_ewa_flat_end_footprint = value
		_apply_semantic_plane_ewa_tuning()
# Blend EWA in after its footprint/stretch minima instead of presenting a
# visible hard seam at the old Boolean activation boundary.
@export_range(0.05, 32.0, 0.05) var semantic_plane_ewa_blend_footprint := 3.0:
	set(value):
		semantic_plane_ewa_blend_footprint = value
		_apply_semantic_plane_ewa_tuning()
@export_range(0.05, 4.0, 0.05) var semantic_plane_ewa_blend_anisotropy := 0.50:
	set(value):
		semantic_plane_ewa_blend_anisotropy = value
		_apply_semantic_plane_ewa_tuning()
# Semantic floor/ceiling pattern fades toward each material's palette mean at
# distance. These Inspector values are passed to every GPU plane cell.
@export_range(0.0, 5.0, 0.05) var semantic_plane_contrast_full_depth := 1.10
@export_range(0.1, 5.5, 0.05) var semantic_plane_contrast_flat_depth := 4.75
# Wall_Layer2 remains available for future windows and wall art, but the
# base wallpaper should render without a permanent decorative overlay.
# Press P during play to enable the layered/parallax composition.
var wall_parallax_enabled := false
var gpu_wall_renderer_enabled := true
var gpu_plane_renderer_enabled := true
var parallax_max_texels := 4.0
var parallax_side_multiplier := 1.0
var parallax_vertical_multiplier := 1.0
var layer_movement_balance := 1.0
var layer_uv_edge_clamp_enabled := true
var ceiling_parallax_enabled := true
var ceiling_parallax_max_texels := 4.0
var ceiling_parallax_side_multiplier := 1.0
var ceiling_parallax_depth_multiplier := 1.0
var ceiling_layer_movement_balance := 1.0
var template_textures: Dictionary = {}
var legacy_environment_nodes: Array[CanvasItem] = []
var diagonal_forward_clock := 0.0
var diagonal_forward_active := false
var diagonal_forward_cell := Vector2i(-999, -999)
var diagonal_forward_source_cell := Vector2i(-999, -999)
var diagonal_forward_target_cell := Vector2i(-999, -999)
var diagonal_transition_kind := "" # "forward" is a diagonal cell crossing; "east" is either adjacent cardinal crossing from a diagonal view.
var diagonal_transition_flip_h := false # Mirror the authored NE-to-east frames for the other adjacent cardinal side.
var initialized := false

# This is deliberately a camera-window translation, not a cowboy correction.
# Every projected surface and world actor receives the same offset, so bullets,
# smoke, walls, pickups, and bodies retain one continuous camera projection.
@export var coordinate_overscan_test_enabled := true
@export var coordinate_screen_overlay_debug_enabled := false

# Rolling development profiler.  The renderer intentionally records timings in
# microseconds because this experiment's costly work happens in short bursts
# whenever a pose changes, rather than as one uniform GPU draw call.
var profile_pending_legacy_us := 0
var profile_pending_player_us := 0
var profile_pending_opponents_us := 0
var profile_capture_enabled := false
var profile_pending_combat_us := 0
var profile_pending_map_us := 0
var profile_pending_vfx_muzzle_smoke_us := 0
var profile_pending_vfx_trails_us := 0
var profile_pending_vfx_trail_smoke_us := 0
var profile_pending_vfx_projectile_hot_us := 0
var profile_pending_vfx_wall_dust_us := 0
var profile_pending_vfx_blood_us := 0
var profile_pending_vfx_debris_us := 0
var profile_floor_raster_us := 0
var profile_ceiling_raster_us := 0
var profile_wall_raster_us := 0
var profile_upload_us := 0
var profile_background_us := 0
var profile_rebuild_us := 0
var profile_window_start_us := 0
var profile_sample_count := 0
var profile_total_sum_us := 0
var profile_legacy_sum_us := 0
var profile_player_sum_us := 0
var profile_opponents_sum_us := 0
var profile_combat_sum_us := 0
var profile_map_sum_us := 0
var profile_background_sum_us := 0
var profile_floor_sum_us := 0
var profile_ceiling_sum_us := 0
var profile_wall_sum_us := 0
var profile_upload_sum_us := 0
var profile_rebuild_sum_us := 0
var profile_total_peak_us := 0
var profile_rebuild_peak_us := 0
var profile_render_cpu_sum_ms := 0.0
var profile_render_gpu_sum_ms := 0.0
var profile_frame_setup_cpu_sum_ms := 0.0
var profile_projectile_count_sum := 0
var profile_trail_count_sum := 0
var profile_muzzle_smoke_count_sum := 0
var profile_wall_dust_count_sum := 0
var profile_debris_count_sum := 0
var profile_blood_count_sum := 0
var profile_pickup_count_sum := 0
var profile_peak_frame_ms := 0.0
var profile_vfx_muzzle_smoke_sum_us := 0
var profile_vfx_trails_sum_us := 0
var profile_vfx_trail_smoke_sum_us := 0
var profile_vfx_projectile_hot_sum_us := 0
var profile_vfx_wall_dust_sum_us := 0
var profile_vfx_blood_sum_us := 0
var profile_vfx_debris_sum_us := 0

func _ready() -> void:
	call_deferred("_initialize")

func _initialize() -> void:
	controller = get_parent()
	if controller == null:
		push_error("Coordinate-frame renderer requires the existing controller as its parent.")
		return
	VIEW_SIZE = controller.VIEWPORT_SIZE
	if target_player_index < 0 or target_player_index >= controller.player_views.size():
		push_error("Coordinate-frame renderer was attached before player %d exists." % target_player_index)
		return
	profile_capture_enabled = "--profile-coordinate-runtime" in OS.get_cmdline_user_args() \
		and not OS.has_feature("web")
	if profile_capture_enabled:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		if target_player_index == 0:
			_reset_profile_log()
	show_quad_outlines = false
	show_projection_points = false
	# All construction below deliberately uses the controller's currently-bound
	# environment globals.  Bind only our assigned local view, then restore P1
	# afterwards; normal per-frame drawing is performed by the controller hook.
	controller._bind_player_context(target_player_index)
	master_texture = load(MASTER_WALL_PATH)
	if not (OS.has_feature("web") or bool(get_tree().get_meta("grudge_public_build", false))):
		_preload_coordinate_templates()
	controller.render_wall_art = false
	# Start this presentation in its clean coordinate-only state.  The original
	# F2/F3 diagnostics remain available, but should not obscure the new view.
	controller.show_slot_grid_debug = false
	controller.show_selected_wall_slot_debug = false
	controller.show_perspective_extents_overlay = false
	# The original renderer keeps updating its sprites as the player moves.
	# This experiment deliberately replaces that entire environmental image with
	# the authored black-and-white coordinate frame, while retaining the player,
	# collision, movement, and top-down map from the existing game.
	for child in controller.environment_layer.get_children():
		if child is CanvasItem:
			legacy_environment_nodes.append(child)
			child.visible = false
	# The coordinate template previously supplied black wherever its transparent
	# pixels showed through. Stable in-map poses hide that template, so retain an
	# explicit black plate behind the runtime surfaces rather than exposing the
	# editor-grey clear colour in distant or intentionally empty areas.
	runtime_black_backdrop = ColorRect.new()
	runtime_black_backdrop.name = "CoordinateFrameBlackBackdrop"
	runtime_black_backdrop.position = Vector2.ZERO
	runtime_black_backdrop.size = VIEW_SIZE
	runtime_black_backdrop.color = Color.BLACK
	runtime_black_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	runtime_black_backdrop.z_index = -1
	controller.environment_layer.add_child(runtime_black_backdrop)
	if controller.outdoor_town:
		for roof: Rect2i in controller.town_roof_rects():
			if controller.town_has_ceiling(roof.position):
				town_ceiling_mask |= 1 << town_roof_bounds.size()
			town_roof_bounds.append(Vector4(roof.position.x, roof.position.y, roof.end.x, roof.end.y))
		town_roof_bounds.resize(8)
		town_cast_shadow_length.resize(8)
		for shop in controller.town_storefronts():
			town_foundation_bounds.append(_town_rect_vector(shop.floor_rect()))
		for index in controller.TOWN_BUILDINGS.size():
			var building: TownBuildingStyle = controller.TOWN_BUILDINGS[index]
			town_foundation_bounds.append(_town_rect_vector(building.floor_bounds()))
			if not building.blueprint_gable:
				town_cast_shadow_length[index + 1] = (building.eave + building.rise * 0.35) * 0.53
		town_foundation_count = mini(town_foundation_bounds.size(), town_roof_bounds.size())
		town_foundation_bounds.resize(town_roof_bounds.size())
		var sky_material := ShaderMaterial.new()
		sky_material.shader = TOWN_HORIZON_SHADER
		sky_material.set_shader_parameter("horizon_strip", TOWN_HORIZON)
		sky_material.set_shader_parameter("canvas_size", VIEW_SIZE)
		sky_material.set_shader_parameter("focal_length", FOCAL_LENGTH)
		sky_material.set_shader_parameter("camera_height", VIRTUAL_CAMERA_HEIGHT)
		sky_material.set_shader_parameter("textured_exterior_ground",
			controller.generated_town != null and controller.generated_town.textured_exterior_ground)
		sky_material.set_shader_parameter("town_street_y", controller.TOWN_STREET_Y)
		_set_town_lighting(sky_material)
		runtime_black_backdrop.material = sky_material
	coordinate_background = Sprite2D.new()
	coordinate_background.name = "CoordinateFrameBackground"
	coordinate_background.centered = false
	coordinate_background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coordinate_background.z_index = 0
	controller.environment_layer.add_child(coordinate_background)
	coordinate_screen_overlay = Sprite2D.new()
	coordinate_screen_overlay.name = "CoordinateFrameScreenOverlay"
	coordinate_screen_overlay.centered = false
	coordinate_screen_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coordinate_screen_overlay.z_index = 4095
	coordinate_screen_overlay.z_as_relative = false
	var screen_overlay_material := ShaderMaterial.new()
	screen_overlay_material.shader = load(SCREEN_OVERLAY_SHADER_PATH) as Shader
	coordinate_screen_overlay.material = screen_overlay_material
	coordinate_screen_overlay.visible = false
	controller.environment_layer.add_child(coordinate_screen_overlay)
	# Floors use the same derived camera basis as the walls, but render beneath
	# them.  This is deliberately a separate native-resolution image so cycling
	# a floor texture never rebuilds the maze or invalidates wall visibility.
	runtime_floor_layer = Node2D.new()
	runtime_floor_layer.name = "CoordinateFrameHomographyFloors"
	runtime_floor_layer.z_index = 1
	_load_floor_source_texture(String(RUNTIME_FLOOR_TEXTURE_PATHS[floor_texture_index]))
	floor_render_image = Image.create(int(VIEW_SIZE.x), int(VIEW_SIZE.y), false, Image.FORMAT_RGBA8)
	floor_render_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	floor_render_texture = ImageTexture.create_from_image(floor_render_image)
	floor_art_sprite = Sprite2D.new()
	floor_art_sprite.name = "CoordinateFrameFloorArt"
	floor_art_sprite.centered = false
	floor_art_sprite.texture = floor_render_texture
	floor_art_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	runtime_floor_layer.add_child(floor_art_sprite)
	controller.environment_layer.add_child(runtime_floor_layer)
	# Like walls, the ceiling is an authored opaque base plus a transparent
	# foreground surface.  It remains a separate pass because its projection is
	# a horizontal plane rather than a vertical wall quad.
	runtime_ceiling_layer = Node2D.new()
	runtime_ceiling_layer.name = "CoordinateFrameHomographyCeilings"
	runtime_ceiling_layer.z_index = 2
	_load_runtime_ceiling_layers()
	ceiling_render_image = Image.create(int(VIEW_SIZE.x), int(VIEW_SIZE.y), false, Image.FORMAT_RGBA8)
	ceiling_render_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	ceiling_render_texture = ImageTexture.create_from_image(ceiling_render_image)
	ceiling_art_sprite = Sprite2D.new()
	ceiling_art_sprite.name = "CoordinateFrameCeilingArt"
	ceiling_art_sprite.centered = false
	ceiling_art_sprite.texture = ceiling_render_texture
	ceiling_art_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	runtime_ceiling_layer.add_child(ceiling_art_sprite)
	controller.environment_layer.add_child(runtime_ceiling_layer)
	# Walls are GPU projective quads.  Their shader reconstructs UVs per pixel,
	# chooses a discrete mip level for the deliberate coarse sampling, and keeps
	# the two authored wall layers available for parallax without CPU rasterizing.
	runtime_wall_layer = Node2D.new()
	runtime_wall_layer.name = "CoordinateFrameHomographyWalls"
	# Each child wall receives its own shared camera-depth draw layer below.
	runtime_wall_layer.z_index = 0
	# Runtime_Master_Wall is already the exact 128x88 master canvas.  The older
	# source sat inside a 160x120 authored sprite sheet and needed cropping.
	wall_source_texture = master_texture
	wall_source_image = master_texture.get_image()
	_load_runtime_wall_layers()
	active_wall_texture_label = "Wall_Layer1 + Layer2"
	_rebuild_wall_mip_chain()
	_rebuild_gpu_wall_sampling_textures()
	wall_render_image = Image.create(int(VIEW_SIZE.x), int(VIEW_SIZE.y), false, Image.FORMAT_RGBA8)
	wall_render_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	wall_render_texture = ImageTexture.create_from_image(wall_render_image)
	wall_art_sprite = Sprite2D.new()
	wall_art_sprite.name = "CoordinateFrameWallArt"
	wall_art_sprite.centered = false
	wall_art_sprite.texture = wall_render_texture
	wall_art_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	wall_art_sprite.z_index = 0
	runtime_wall_layer.add_child(wall_art_sprite)
	_initialize_gpu_wall_renderer()
	_initialize_gpu_plane_renderer()
	controller.environment_layer.add_child(runtime_wall_layer)

	# The previous in-playfield caption was being scaled with the 160Ãƒâ€”120 view,
	# making it blurry and colliding with the player.  Retain a status node for
	# the renderer but keep it hidden; the readable CanvasLayer line below is the
	# sole on-screen readout.
	status = Label.new()
	status.visible = false
	# Keep one shared status and tuning panel, anchored by player one.  Creating
	# those UI controls for player two would duplicate them over the shared map.
	if target_player_index == 0:
		runtime_status = Label.new()
		runtime_status.position = Vector2(12, 78)
		runtime_status.add_theme_font_size_override("font_size", 14)
		runtime_status.add_theme_color_override("font_color", Color.WHITE)
		runtime_status.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
		runtime_status.add_theme_constant_override("outline_size", 3)
		controller.canvas_layer.add_child(runtime_status)
		tuning_readout = Label.new()
		tuning_readout.position = Vector2(12, 56)
		tuning_readout.add_theme_font_size_override("font_size", 16)
		tuning_readout.add_theme_color_override("font_color", Color(1.0, 0.9, 0.35))
		tuning_readout.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
		tuning_readout.add_theme_constant_override("outline_size", 3)
		tuning_readout.visible = false
		controller.canvas_layer.add_child(tuning_readout)
		dither_radial_menu = Label.new()
		# The menu belongs to player one's 160Ãƒâ€”120 logical viewport, not the
		# shared screen.  A full-viewport centered label keeps it over the player
		# regardless of split-screen scaling.
		dither_radial_menu.position = Vector2.ZERO
		dither_radial_menu.size = VIEW_SIZE
		dither_radial_menu.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dither_radial_menu.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dither_radial_menu.add_theme_font_size_override("font_size", 12)
		dither_radial_menu.add_theme_color_override("font_color", Color.WHITE)
		dither_radial_menu.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
		dither_radial_menu.add_theme_constant_override("outline_size", 2)
		dither_radial_menu.visible = false
		controller.canvas_layer.add_child(dither_radial_menu)
	initialized = true
	_rebuild()
	controller._bind_player_context(0)

func _process(delta: float) -> void:
	# Rendering is driven by the controller's per-player pass below.  That avoids
	# a child renderer rebinding the other player's legacy globals after a frame.
	if tuning_readout_remaining <= 0.0:
		return
	tuning_readout_remaining = maxf(0.0, tuning_readout_remaining - delta)
	if tuning_readout_remaining <= 0.0 and is_instance_valid(tuning_readout):
		tuning_readout.visible = false


# render_bound_player_context: Rebuild this compositor only while the controller
# has the matching player state and environment layer bound.
func render_bound_player_context(delta: float) -> void:
	if not initialized or controller == null or int(controller.active_player_index) != target_player_index:
		return
	var frame_started_us := Time.get_ticks_usec()
	_hide_legacy_environment()
	_update_diagonal_forward_animation(delta)
	# Enforce debug visibility every frame: old queued debug nodes cannot remain
	# onscreen after their toggles are changed.
	if not show_quad_outlines:
		_remove_environment_debug_node("CoordinateFrameQuadDebug")
	if not show_projection_points:
		_remove_environment_debug_node("CoordinateFrameProjectionPoints")
	# Coordinate poses can change while the controller remains in the same cell
	# and facing (especially during a mobile diagonal run), so refresh this
	# independent background every frame rather than waiting for wall geometry.
	var background_started_us := Time.get_ticks_usec()
	_update_coordinate_background()
	profile_background_us = Time.get_ticks_usec() - background_started_us
	var signature := _render_signature()
	profile_floor_raster_us = 0
	profile_ceiling_raster_us = 0
	profile_wall_raster_us = 0
	profile_upload_us = 0
	profile_rebuild_us = 0
	if signature != last_signature:
		_rebuild()
	_profile_record_frame(Time.get_ticks_usec() - frame_started_us)


# record_legacy_render_time: Called by the controller after its original
# sprite/debug render pass, before this coordinate compositor replaces it.
func record_legacy_render_time(elapsed_us: int) -> void:
	profile_pending_legacy_us = maxi(0, elapsed_us)
	profile_pending_player_us = 0
	profile_pending_opponents_us = 0
	profile_pending_combat_us = 0
	profile_pending_map_us = 0


# record_legacy_render_breakdown: Records retained controller work by subsystem
# so live playtests can identify the expensive portion without changing it.
func record_legacy_render_breakdown(player_us: int, opponents_us: int, combat_us: int, map_us: int) -> void:
	profile_pending_player_us = maxi(0, player_us)
	profile_pending_opponents_us = maxi(0, opponents_us)
	profile_pending_combat_us = maxi(0, combat_us)
	profile_pending_map_us = maxi(0, map_us)
	profile_pending_legacy_us = profile_pending_player_us + profile_pending_opponents_us + profile_pending_combat_us + profile_pending_map_us


# record_combat_vfx_breakdown: Accepts the current camera's measured render-pass costs so the CSV can identify the expensive effect family without modifying any effect.
func record_combat_vfx_breakdown(vfx_profile: Dictionary) -> void:
	profile_pending_vfx_muzzle_smoke_us = maxi(0, int(vfx_profile.get("muzzle_smoke_us", 0)))
	profile_pending_vfx_trails_us = maxi(0, int(vfx_profile.get("trails_us", 0)))
	profile_pending_vfx_trail_smoke_us = maxi(0, int(vfx_profile.get("trail_smoke_us", 0)))
	profile_pending_vfx_projectile_hot_us = maxi(0, int(vfx_profile.get("projectile_hot_us", 0)))
	profile_pending_vfx_wall_dust_us = maxi(0, int(vfx_profile.get("wall_dust_us", 0)))
	profile_pending_vfx_blood_us = maxi(0, int(vfx_profile.get("blood_us", 0)))
	profile_pending_vfx_debris_us = maxi(0, int(vfx_profile.get("debris_us", 0)))


# _reset_profile_log: Starts a fresh, easily inspectable CSV for the current run.
func _reset_profile_log() -> void:
	var file := FileAccess.open(PROFILE_LOG_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not create coordinate runtime profile log: %s" % ProjectSettings.globalize_path(PROFILE_LOG_PATH))
		return
	file.store_line("elapsed_s,player,samples,avg_total_ms,peak_total_ms,avg_legacy_ms,avg_player_ms,avg_opponents_ms,avg_combat_ms,avg_map_ms,avg_background_ms,avg_floor_ms,avg_ceiling_ms,avg_wall_ms,avg_upload_ms,avg_rebuild_ms,peak_rebuild_ms,avg_render_cpu_ms,avg_render_gpu_ms,avg_frame_setup_cpu_ms,avg_projectiles,avg_trails,avg_muzzle_smoke,avg_wall_dust,avg_debris,avg_blood,avg_vfx_muzzle_smoke_ms,avg_vfx_trails_ms,avg_vfx_trail_smoke_ms,avg_vfx_projectile_hot_ms,avg_vfx_wall_dust_ms,avg_vfx_blood_ms,avg_vfx_debris_ms,wave,enemies,avg_pickups,engine_fps,peak_frame_ms")
	file.close()
	print("Coordinate runtime profile log: %s" % ProjectSettings.globalize_path(PROFILE_LOG_PATH))


# _profile_record_frame: Adds one renderer frame to a one-second rolling sample.
func _profile_record_frame(total_us: int) -> void:
	if not profile_capture_enabled:
		return
	var now_us := Time.get_ticks_usec()
	if profile_window_start_us == 0:
		profile_window_start_us = now_us
	profile_sample_count += 1
	profile_total_sum_us += total_us
	profile_legacy_sum_us += profile_pending_legacy_us
	profile_player_sum_us += profile_pending_player_us
	profile_opponents_sum_us += profile_pending_opponents_us
	profile_combat_sum_us += profile_pending_combat_us
	profile_map_sum_us += profile_pending_map_us
	profile_background_sum_us += profile_background_us
	profile_floor_sum_us += profile_floor_raster_us
	profile_ceiling_sum_us += profile_ceiling_raster_us
	profile_wall_sum_us += profile_wall_raster_us
	profile_upload_sum_us += profile_upload_us
	profile_rebuild_sum_us += profile_rebuild_us
	profile_total_peak_us = maxi(profile_total_peak_us, total_us)
	profile_rebuild_peak_us = maxi(profile_rebuild_peak_us, profile_rebuild_us)
	var viewport_rid := get_viewport().get_viewport_rid()                                      # Read the exact local viewport rather than an editor-only profiler session.
	profile_render_cpu_sum_ms += RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid) # Capture engine render-thread CPU work for this player view.
	profile_render_gpu_sum_ms += RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid) # Capture GPU frame time for this view when the active renderer supports it.
	profile_frame_setup_cpu_sum_ms += RenderingServer.get_frame_setup_time_cpu()                # Record shared CPU render preparation alongside the viewport-local timings.
	profile_projectile_count_sum += controller.active_projectiles.size()                        # Correlate timing changes with the live visual workload rather than guessing from gunfire alone.
	profile_trail_count_sum += controller.active_projectile_trails.size()
	profile_muzzle_smoke_count_sum += controller.active_muzzle_smoke_particles.size()
	profile_wall_dust_count_sum += controller.active_wall_impact_smokes.size()
	profile_debris_count_sum += controller.active_wall_debris.size()
	profile_blood_count_sum += controller.active_blood_splatters.size()
	profile_pickup_count_sum += controller.world_coins.size() + controller.world_hearts.size() + controller.world_barrel_guns.size() + int(not controller.machine_gun_pickup.is_empty())
	profile_peak_frame_ms = maxf(profile_peak_frame_ms, controller.get_process_delta_time() * 1000.0)
	profile_vfx_muzzle_smoke_sum_us += profile_pending_vfx_muzzle_smoke_us
	profile_vfx_trails_sum_us += profile_pending_vfx_trails_us
	profile_vfx_trail_smoke_sum_us += profile_pending_vfx_trail_smoke_us
	profile_vfx_projectile_hot_sum_us += profile_pending_vfx_projectile_hot_us
	profile_vfx_wall_dust_sum_us += profile_pending_vfx_wall_dust_us
	profile_vfx_blood_sum_us += profile_pending_vfx_blood_us
	profile_vfx_debris_sum_us += profile_pending_vfx_debris_us
	if now_us - profile_window_start_us < PROFILE_LOG_INTERVAL_USEC:
		return
	_append_profile_sample(float(now_us - profile_window_start_us) / 1_000_000.0)
	profile_window_start_us = now_us
	profile_sample_count = 0
	profile_total_sum_us = 0
	profile_legacy_sum_us = 0
	profile_player_sum_us = 0
	profile_opponents_sum_us = 0
	profile_combat_sum_us = 0
	profile_map_sum_us = 0
	profile_background_sum_us = 0
	profile_floor_sum_us = 0
	profile_ceiling_sum_us = 0
	profile_wall_sum_us = 0
	profile_upload_sum_us = 0
	profile_rebuild_sum_us = 0
	profile_total_peak_us = 0
	profile_rebuild_peak_us = 0
	profile_render_cpu_sum_ms = 0.0
	profile_render_gpu_sum_ms = 0.0
	profile_frame_setup_cpu_sum_ms = 0.0
	profile_projectile_count_sum = 0
	profile_trail_count_sum = 0
	profile_muzzle_smoke_count_sum = 0
	profile_wall_dust_count_sum = 0
	profile_debris_count_sum = 0
	profile_blood_count_sum = 0
	profile_pickup_count_sum = 0
	profile_peak_frame_ms = 0.0
	profile_vfx_muzzle_smoke_sum_us = 0
	profile_vfx_trails_sum_us = 0
	profile_vfx_trail_smoke_sum_us = 0
	profile_vfx_projectile_hot_sum_us = 0
	profile_vfx_wall_dust_sum_us = 0
	profile_vfx_blood_sum_us = 0
	profile_vfx_debris_sum_us = 0


# _append_profile_sample: Writes averages and spikes so quiet and moving poses are both diagnosable.
func _append_profile_sample(elapsed_seconds: float) -> void:
	if profile_sample_count <= 0:
		return
	var divisor := float(profile_sample_count) * 1000.0
	var file := FileAccess.open(PROFILE_LOG_PATH, FileAccess.READ_WRITE)
	if file == null:
		return
	file.seek_end()
	var sample_divisor := float(profile_sample_count)
	var row := "%.3f,%d,%d,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f" % [elapsed_seconds, target_player_index + 1, profile_sample_count, profile_total_sum_us / divisor, float(profile_total_peak_us) / 1000.0, profile_legacy_sum_us / divisor, profile_player_sum_us / divisor, profile_opponents_sum_us / divisor, profile_combat_sum_us / divisor, profile_map_sum_us / divisor, profile_background_sum_us / divisor, profile_floor_sum_us / divisor, profile_ceiling_sum_us / divisor, profile_wall_sum_us / divisor, profile_upload_sum_us / divisor, profile_rebuild_sum_us / divisor, float(profile_rebuild_peak_us) / 1000.0, profile_render_cpu_sum_ms / sample_divisor, profile_render_gpu_sum_ms / sample_divisor, profile_frame_setup_cpu_sum_ms / sample_divisor, float(profile_projectile_count_sum) / sample_divisor, float(profile_trail_count_sum) / sample_divisor, float(profile_muzzle_smoke_count_sum) / sample_divisor, float(profile_wall_dust_count_sum) / sample_divisor, float(profile_debris_count_sum) / sample_divisor, float(profile_blood_count_sum) / sample_divisor, profile_vfx_muzzle_smoke_sum_us / divisor, profile_vfx_trails_sum_us / divisor, profile_vfx_trail_smoke_sum_us / divisor, profile_vfx_projectile_hot_sum_us / divisor, profile_vfx_wall_dust_sum_us / divisor, profile_vfx_blood_sum_us / divisor, profile_vfx_debris_sum_us / divisor]
	row += ",%d,%d,%.2f,%d,%.3f" % [controller.town_wave_number, controller._living_enemy_count(), float(profile_pickup_count_sum) / sample_divisor, Engine.get_frames_per_second(), profile_peak_frame_ms]
	file.store_line(row)
	file.close()

func _input(event: InputEvent) -> void:
	if OS.has_feature("web") or bool(get_tree().get_meta("grudge_public_build", false)):
		return
	# The two local compositors receive the same input event.  Player one owns the
	# shared diagnostic controls so a single press cannot toggle each layer twice.
	if target_player_index != 0:
		return
	# The D-pad owns local renderer diagnostics; shoulder buttons are purchases.
	if event is InputEventJoypadMotion and dither_menu_open:
		if event.axis == JOY_AXIS_RIGHT_X:
			dither_menu_right_stick.x = event.axis_value
		elif event.axis == JOY_AXIS_RIGHT_Y:
			dither_menu_right_stick.y = event.axis_value
		else:
			return
		if dither_menu_right_stick.length() >= 0.55:
			if absf(dither_menu_right_stick.x) >= absf(dither_menu_right_stick.y):
				dither_menu_selection = 2 if dither_menu_right_stick.x > 0.0 else 0
			else:
				dither_menu_selection = 3 if dither_menu_right_stick.y > 0.0 else 1
			_refresh_dither_radial_menu()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton:
		if event.button_index == JOY_BUTTON_DPAD_LEFT:
			if event.pressed:
				dither_menu_open = true
				_set_dither_menu_right_stick_capture(true)
				dither_menu_selection = _dither_menu_index_for_size(depth_dither_matrix_size)
				dither_menu_right_stick = Vector2.ZERO
				_refresh_dither_radial_menu()
			elif dither_menu_open:
				dither_menu_open = false
				_set_dither_menu_right_stick_capture(false)
				if is_instance_valid(dither_radial_menu):
					dither_radial_menu.visible = false
				set_depth_dither_matrix_size(_dither_matrix_size_for_menu_index(dither_menu_selection))
			get_viewport().set_input_as_handled()
			return
		if dither_menu_open:
			get_viewport().set_input_as_handled()
			return
		if event.pressed and event.button_index == JOY_BUTTON_DPAD_RIGHT:
			set_semantic_lattice_anisotropic_filter_enabled(not semantic_lattice_anisotropic_filter_enabled)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_T:
			show_runtime_walls = not show_runtime_walls
			_rebuild()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Y:
			show_quad_outlines = not show_quad_outlines
			_rebuild()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_U:
			show_projection_points = not show_projection_points
			_rebuild()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_G:
			_cycle_debug_wall_texture()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_K:
			_cycle_runtime_master_wall_texture()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_M:
			_cycle_floor_texture()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_H:
			set_integer_uv_scale_snap_enabled(not integer_uv_scale_snap_enabled)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_J:
			set_wall_ewa_filter_enabled(not wall_ewa_filter_enabled)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_B:
			set_semantic_wall_material_enabled(not semantic_wall_material_enabled)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_BRACKETLEFT:
			set_semantic_lattice_min_logical_line_width(maxf(0.0, semantic_lattice_min_logical_line_width - 0.25))
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_BRACKETRIGHT:
			set_semantic_lattice_min_logical_line_width(minf(4.0, semantic_lattice_min_logical_line_width + 0.25))
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_I:
			set_wall_depth_light_dither_enabled(not wall_depth_light_dither_enabled)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_O:
			set_wall_depth_light_dither_debug_enabled(not wall_depth_light_dither_debug_enabled)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_P:
			set_wall_parallax_enabled(not wall_parallax_enabled)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_C:
			set_ceiling_parallax_enabled(not ceiling_parallax_enabled)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_L:
			set_layer_uv_edge_clamp_enabled(not layer_uv_edge_clamp_enabled)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_V:
			# Keep a live CPU fallback available while the GPU path is being
			# evaluated.  This is also useful for comparing the two projective
			# renderers without rerolling the map or moving either player.
			gpu_wall_renderer_enabled = not gpu_wall_renderer_enabled
			_rebuild()
			get_viewport().set_input_as_handled()

func _rebuild() -> void:
	if runtime_wall_layer == null or runtime_floor_layer == null or runtime_ceiling_layer == null:
		return
	var rebuild_started_us := Time.get_ticks_usec()
	last_signature = _render_signature()
	var entries: Array[Dictionary] = _visible_wall_entries()
	last_wall_entries = entries
	var accepted_count := entries.size()
	_update_coordinate_background()
	_rebuild_runtime_floor_surfaces(_visible_floor_cells())
	_rebuild_runtime_ceiling_surfaces(_visible_ceiling_cells())
	_rebuild_runtime_wall_surfaces(entries)
	if controller.outdoor_town:
		_update_storefront_planes()
	_update_debug_outlines(entries)
	_update_camera_cutaway_view_debug(entries)
	_update_world_footprint_view_debug()
	_update_projection_point_debug()
	runtime_wall_layer.visible = show_runtime_walls
	_refresh_runtime_status(accepted_count)
	profile_rebuild_us = Time.get_ticks_usec() - rebuild_started_us

func _cycle_debug_wall_texture() -> void:
	# Deliberately do not call _rebuild(): the current map/raycast wall layout
	# remains untouched.  We only resample the already-projecting quads with the
	# next test image, which makes filtering comparisons direct and repeatable.
	debug_wall_texture_index = (debug_wall_texture_index + 1) % DEBUG_WALL_TEXTURE_PATHS.size()
	_set_wall_source_texture(String(DEBUG_WALL_TEXTURE_PATHS[debug_wall_texture_index]))


# _cycle_runtime_master_wall_texture: Switch only the source image used by the
# live quads.  Unlike a map reroll, this deliberately preserves wall geometry,
# filtering state, visibility, and the player's current position.
func _cycle_runtime_master_wall_texture() -> void:
	runtime_master_wall_texture_index = (runtime_master_wall_texture_index + 1) % RUNTIME_MASTER_WALL_TEXTURE_PATHS.size()
	_set_wall_source_texture(String(RUNTIME_MASTER_WALL_TEXTURE_PATHS[runtime_master_wall_texture_index]))


# _cycle_floor_texture: Change only the source bitmap used by the live floor
# pass.  The projected cells, player, camera pose, and wall layout all remain
# exactly where they are, making the dirt/wood comparison immediate.
func _cycle_floor_texture() -> void:
	floor_texture_index = (floor_texture_index + 1) % RUNTIME_FLOOR_TEXTURE_PATHS.size()
	_load_floor_source_texture(String(RUNTIME_FLOOR_TEXTURE_PATHS[floor_texture_index]))
	_rebuild_runtime_floor_surfaces(_visible_floor_cells())
	if controller.outdoor_town:
		_update_storefront_planes()
	_refresh_runtime_status(last_wall_entries.size())


func _load_floor_source_texture(path: String) -> void:
	var texture := load(path) as Texture2D
	if texture == null:
		push_error("Could not load runtime floor texture: %s" % path)
		return
	var image := texture.get_image()
	if image == null:
		push_error("Could not read runtime floor texture: %s" % path)
		return
	floor_source_image = image
	floor_source_texture = texture
	floor_mip_images = _build_mip_chain(floor_source_image)
	_rebuild_gpu_plane_sampling_textures()
	active_floor_texture_label = path.get_file().get_basename()


# _set_wall_source_texture: Loads one master texture and immediately resamples
# the existing CPU wall image.  Both G stripe tests and K master-art tests use
# this same path to make their comparisons directly equivalent.
func _set_wall_source_texture(path: String) -> void:
	var next_texture := load(path) as Texture2D
	if next_texture == null:
		push_error("Could not load runtime wall texture: %s" % path)
		return
	var next_image := next_texture.get_image()
	if next_image == null:
		push_error("Could not read runtime wall texture: %s" % path)
		return
	master_texture = next_texture
	wall_source_texture = next_texture
	wall_source_image = next_image
	_set_height_texture_for_color_path(path)
	active_wall_texture_label = path.get_file().get_basename()
	_rebuild_wall_mip_chain()
	_rebuild_gpu_wall_sampling_textures()
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_refresh_runtime_status(last_wall_entries.size())


# _load_runtime_wall_layers: Reads the two authored 128Ãƒâ€”88 surfaces once.  The
# base layer is opaque; the front layer's alpha is preserved and composited only
# after both images have received their individual view-dependent UV offsets.
func _load_runtime_wall_layers() -> void:
	wall_layer1_image = null
	wall_layer2_image = null
	wall_layer1_texture = load(WALL_LAYER1_PATH) as Texture2D
	wall_layer2_texture = load(WALL_LAYER2_PATH) as Texture2D
	window_frame_top_texture = load(WINDOW_FRAME_TOP_PATH) as Texture2D
	window_glass_middle_texture = load(WINDOW_GLASS_MIDDLE_PATH) as Texture2D
	window_shadow_bottom_texture = load(WINDOW_SHADOW_BOTTOM_PATH) as Texture2D
	if wall_layer1_texture == null or wall_layer2_texture == null:
		push_error("Could not load runtime wall layer textures.")
		return
	wall_layer1_image = wall_layer1_texture.get_image()
	wall_layer2_image = wall_layer2_texture.get_image()
	if wall_layer1_image == null or wall_layer2_image == null:
		push_error("Could not read runtime wall layer textures.")
		return
	if wall_layer1_image.get_size() != wall_layer2_image.get_size():
		push_error("Runtime wall layers must share the same dimensions.")
		wall_layer1_image = null
		wall_layer2_image = null
		return
	wall_layer1_mip_images = _build_mip_chain(wall_layer1_image)
	wall_layer2_mip_images = _build_mip_chain(wall_layer2_image)
	if window_frame_top_texture == null or window_glass_middle_texture == null or window_shadow_bottom_texture == null:
		push_error("Could not load the three exterior window prop layers.")
	_rebuild_gpu_wall_sampling_textures()


# _initialize_gpu_wall_renderer: Builds a shared 160Ãƒâ€”120 carrier texture and
# loads the per-wall shader.  The carrier is only geometry; every actual wall
# texel comes from a shader uniform, so the master source texture remains loaded
# once and is shared by all visible projected walls.
func _initialize_gpu_wall_renderer() -> void:
	gpu_wall_shader = load(GPU_WALL_SHADER_PATH) as Shader
	if gpu_wall_shader == null:
		gpu_wall_renderer_enabled = false
		push_warning("GPU wall shader unavailable; using CPU wall rasterizer.")
		return
	var carrier := Image.create(int(VIEW_SIZE.x), int(VIEW_SIZE.y), false, Image.FORMAT_RGBA8)
	carrier.fill(Color.WHITE)
	gpu_wall_dummy_texture = ImageTexture.create_from_image(carrier)
	_rebuild_gpu_wall_sampling_textures()


func _web_town_wall_shader(define: String) -> Shader:
	if not web_town_wall_shaders.has(define):
		# Bound the HLSL compiled on WebGL's first draw to the material in use.
		var shader := Shader.new()
		shader.code = gpu_wall_shader.code.replace("shader_type canvas_item;", "shader_type canvas_item;\n#define " + define)
		web_town_wall_shaders[define] = shader
	return web_town_wall_shaders[define]


# _can_use_gpu_wall_renderer: Integer UV snapping is now a GPU shader option.
# Only the optional multi-tap EWA experiment uses the CPU fallback for now.
func _can_use_gpu_wall_renderer() -> bool:
	return gpu_wall_renderer_enabled and gpu_wall_shader != null and gpu_wall_dummy_texture != null and not wall_ewa_filter_enabled


# _initialize_gpu_plane_renderer: Shares the wall carrier texture but keeps
# floor/ceiling materials independent, so each visible plane cell is projected
# on the GPU without CPU image rasterization or uploads.
func _initialize_gpu_plane_renderer() -> void:
	gpu_plane_shader = load(GPU_PLANE_SHADER_PATH) as Shader
	if gpu_plane_shader == null:
		gpu_plane_renderer_enabled = false
		push_warning("GPU plane shader unavailable; using CPU floor and ceiling rasterizers.")


# _can_use_gpu_plane_renderer: Preserve the CPU compositor as an automatic
# fallback on a missing/unsupported shader, but use GPU planes in normal play.
func _can_use_gpu_plane_renderer() -> bool:
	return gpu_plane_renderer_enabled and gpu_plane_shader != null and gpu_wall_dummy_texture != null


# _set_gpu_wall_sprites_visible: Avoids destroying working GPU materials when a
# diagnostic filter requests the CPU fallback; they can be reused immediately.
func _set_gpu_wall_sprites_visible(visible: bool) -> void:
	for sprite in gpu_wall_sprites:
		if is_instance_valid(sprite):
			sprite.visible = visible


# Submit the visible wall carriers in painter order. The shader intersects
# rays against the wall span and discards pixels outside the surface.
func _rebuild_gpu_wall_surfaces(entries: Array[Dictionary]) -> int:
	var storefront_data := {}
	if controller.outdoor_town and not entries.is_empty():
		var origin: Vector2 = entries[0]["camera_origin"]
		var shops: Array[Resource] = controller.town_storefronts()
		if shops.is_empty():
			shops.append(controller.STOREFRONT_STYLE)
		for shop: Resource in shops:
			storefront_data[shop] = _storefront_wall_data(shop, origin)
	if not _can_use_gpu_wall_renderer():
		return 0
	while gpu_wall_sprites.size() < entries.size():
		var sprite := Sprite2D.new()
		sprite.name = "GpuProjectedWall%02d" % gpu_wall_sprites.size()
		sprite.centered = false
		sprite.region_enabled = true
		sprite.texture = gpu_wall_dummy_texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var material := ShaderMaterial.new()
		material.shader = gpu_wall_shader
		sprite.material = material
		runtime_wall_layer.add_child(sprite)
		gpu_wall_sprites.append(sprite)
		gpu_wall_materials.append(material)
	var porch_runs := {}
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var batch: Dictionary = entry.get("timber_batch", {})
		if batch.is_empty():
			continue
		var style: TownBuildingStyle = entry["variant"]["style"]
		if not porch_runs.has(style):
			porch_runs[style] = []
		porch_runs[style].append({"index": index, "entry": entry})
	var painted_porch_caps := {}
	var town: bool = controller.outdoor_town
	var projection_offset := _overscan_projection_offset()
	var projection_center := Vector2(VIEW_SIZE.x * 0.5, HORIZON_Y) + projection_offset
	var forward: Vector2 = controller._view_forward_vector().normalized() if town else Vector2.ZERO
	var right: Vector2 = controller._view_right_vector().normalized() if town else Vector2.ZERO
	for index in range(gpu_wall_sprites.size()):
		var sprite := gpu_wall_sprites[index]
		if not is_instance_valid(sprite):
			continue
		if index >= entries.size():
			sprite.hide()
			continue
		var entry := entries[index]
		var style: Resource = entry.get("storefront_style", controller.STOREFRONT_STYLE)
		var fence := town and _is_exterior_wall_entry(entry)
		var porch_cap: Rect2 = entry["porch_cap"]
		var porch_box_key: String = entry["porch_box_key"]
		var draw_porch_cap := porch_cap.has_area() and not painted_porch_caps.has(porch_box_key)
		var material := gpu_wall_materials[index]
		var batch: Dictionary = entry.get("timber_batch", {})
		var fence_post := _town_fence_post(entry["world_a"], entry["world_b"]) if fence else Vector2.ZERO
		var fence_heights := _town_fence_heights() if fence else Vector4.ZERO
		var carrier := Rect2(Vector2.ZERO, VIEW_SIZE)
		if town:
			carrier = _town_wall_carrier(entry, batch, draw_porch_cap, fence, fence_post, fence_heights,
				projection_center, forward, right)
		sprite.visible = carrier.has_area()
		if sprite.visible:
			sprite.region_rect = Rect2(Vector2.ZERO, carrier.size)
			sprite.offset = carrier.position
		if not batch.is_empty():
			if material.shader != TOWN_TIMBER_SHADER:
				material.shader = TOWN_TIMBER_SHADER
			_bind_town_timber_batch(material, entry, batch, index, porch_runs[entry["variant"]["style"]])
			sprite.z_index = entry["wall_draw_layer"]
			continue
		var variant: Dictionary = entry.get("variant", {})
		var variant_role := int(variant.get("role", 0))
		var wall_shader := gpu_wall_shader
		if OS.has_feature("web") and town:
			if fence:
				wall_shader = _web_town_wall_shader("TOWN_WALL_FENCE_ONLY")
			elif variant_role > 0:
				var building: TownBuildingStyle = variant["style"]
				wall_shader = _web_town_wall_shader("TOWN_WALL_GABLE_ONLY" if building.blueprint_gable else "TOWN_WALL_BUILDING_ONLY")
			elif entry["generated_door"] and int(entry["storefront_paint"]) == 3:
				wall_shader = _web_town_wall_shader("TOWN_WALL_DOOR_ONLY")
		if material.shader != wall_shader:
			material.shader = wall_shader
		material.set_shader_parameter("town_variant_role", variant_role)
		material.set_shader_parameter("town_wallpaper_enabled", not variant.is_empty())
		if not variant.is_empty():
			_bind_town_building_wall(material, variant["style"], entry)
		material.set_shader_parameter("draw_porch_cap", draw_porch_cap)
		if draw_porch_cap:
			painted_porch_caps[porch_box_key] = true
			material.set_shader_parameter("porch_cap_rect", Vector4(porch_cap.position.x, porch_cap.position.y, porch_cap.end.x, porch_cap.end.y))
		var daylight: bool = controller.outdoor_town and not controller.town_has_roof(Vector2i(entry["facing_cell"]))
		var source_texture: Texture2D = wall_source_texture
		var source_size: Vector2 = Vector2(source_texture.get_size()) if source_texture != null else Vector2.ONE
		var use_layers := wall_parallax_enabled and wall_layer1_texture != null and wall_layer2_texture != null
		# Wall-art props retain their own three-depth parallax even when the legacy
		# full-wall layer experiment is disabled.
		var parallax_offset := _layer_parallax_uv_offset(entry)
		var layer_offset: Vector2 = parallax_offset if use_layers else Vector2.ZERO
		var layer1_weight := (layer_movement_balance - 1.0) * 0.5
		var layer2_weight := (layer_movement_balance + 1.0) * 0.5
		material.set_shader_parameter("canvas_size", VIEW_SIZE)
		material.set_shader_parameter("wall_local_a", Vector2(entry["first_local"]))
		material.set_shader_parameter("wall_local_b", Vector2(entry["second_local"]))
		# Semantic wallpaper palettes are chosen from the real 6x6 maze cell, not
		# from camera order or UVs. This must be per-wall: each Sprite2D owns its
		# own ShaderMaterial instance.
		var material_cell := Vector2i(entry.get("facing_cell", Vector2i.ZERO))
		if town and style != controller.STOREFRONT_STYLE:
			# The translated copy uses the same authored wallpaper palette as the original.
			material_cell += controller.STOREFRONT_STYLE.FOOTPRINT.position - style.FOOTPRINT.position
		material.set_shader_parameter("cell_world", Vector2(material_cell))
		material.set_shader_parameter("window_parallax_offset", parallax_offset)
		material.set_shader_parameter("window_frame_texture", window_frame_top_texture)
		material.set_shader_parameter("window_glass_texture", window_glass_middle_texture)
		material.set_shader_parameter("window_shadow_texture", window_shadow_bottom_texture)
		material.set_shader_parameter("window_asset_size", Vector2(36.0, 40.0))
		material.set_shader_parameter("show_exterior_window", _wall_entry_gets_window(entry))
		material.set_shader_parameter("camera_height", VIRTUAL_CAMERA_HEIGHT)
		material.set_shader_parameter("face_top", entry["face_top"])
		material.set_shader_parameter("face_bottom", float(entry["face_bottom"]))
		material.set_shader_parameter("storefront_paint", int(entry["storefront_paint"]))
		material.set_shader_parameter("storefront_window", bool(entry["storefront_window"]))
		material.set_shader_parameter("storefront_glass_broken", town and controller.town_storefront_glass_broken(style))
		material.set_shader_parameter("storefront_open_leaf", bool(entry["storefront_open_leaf"]))
		material.set_shader_parameter("storefront_door_shell", not bool(entry["generated_door"]))
		material.set_shader_parameter("storefront_front_door", bool(entry["storefront_front_door"]))
		var door_kit: TownCoffeeKit = entry.get("gable_door_kit")
		var knob := Vector3.ZERO
		if door_kit != null:
			var knob_uv: Vector2 = entry["gable_knob_uv"]
			knob = Vector3(knob_uv.x, knob_uv.y, door_kit.gable_knob_radius)
			material.set_shader_parameter("gable_knob_normal", entry["gable_knob_normal"])
			material.set_shader_parameter("gable_knob_color", door_kit.gable_knob_color)
			material.set_shader_parameter("gable_panel_rows", door_kit.gable_panel_rows)
			material.set_shader_parameter("gable_panel_inset", door_kit.gable_panel_inset)
		material.set_shader_parameter("gable_door_knob", knob)
		material.set_shader_parameter("porch_timber", entry["porch_timber"])
		if town and (draw_porch_cap or (entry["storefront_open_leaf"] and not entry["generated_door"]) or entry["storefront_paint"] == 2):
			var data: Dictionary = storefront_data[style]
			material.set_shader_parameter("storefront_porch_box_count", data["box_count"])
			material.set_shader_parameter("storefront_porch_box_min", data["box_min"])
			material.set_shader_parameter("storefront_porch_box_max", data["box_max"])
			material.set_shader_parameter("storefront_roof_heights", Vector3(style.ROOF_FRONT, style.ROOF_REAR, style.FACADE_TOP))
			material.set_shader_parameter("storefront_doorways", Vector4(style.FRONT_DOOR.x, style.FRONT_DOOR.y, style.REAR_DOOR.x, style.REAR_DOOR.y))
		if town and (int(entry["storefront_paint"]) != 0 or not variant.is_empty()):
			if entry["storefront_paint"] == 1:
				var sign_rect: Rect2 = style.coffee_lettering_rect
				material.set_shader_parameter("coffee_lettering_rect", Vector4(sign_rect.position.x, sign_rect.position.y, sign_rect.size.x, sign_rect.size.y))
				material.set_shader_parameter("coffee_letter_ink", style.coffee_letter_ink)
			material.set_shader_parameter("storefront_exterior_light", style.exterior_wall_light)
			material.set_shader_parameter("storefront_trim", style.wood_color)
			material.set_shader_parameter("storefront_face_tone", float(entry["storefront_face_tone"]))
			material.set_shader_parameter("storefront_trim_bands", Vector2(style.FOUNDATION_BAND_HEIGHT, style.WALL_TOP_TRIM_DEPTH))
			material.set_shader_parameter("siding_foundation_shadow", style.siding_foundation_shadow)
			material.set_shader_parameter("storefront_siding_course_height", storefront_data[style]["course_height"])
			material.set_shader_parameter("storefront_siding_light", style.siding_face_light)
			var detail: float = storefront_data[style]["siding_detail"]
			if not variant.is_empty():
				var lot := Rect2(variant["style"].footprint)
				var origin: Vector2 = entry["camera_origin"]
				var fade: Vector2 = style.siding_detail_distance if variant["style"].blueprint_gable else Vector2(1.65, 4.6)
				detail = 1.0 - smoothstep(fade.x, fade.y, origin.distance_to(origin.clamp(lot.position, lot.end)))
			material.set_shader_parameter("storefront_siding_detail", detail)
			material.set_shader_parameter("storefront_siding_distant_variation", style.siding_distant_variation)
			material.set_shader_parameter("storefront_siding_upper_shadow_fraction", style.siding_upper_shadow_fraction)
			var casing_ends: Vector2 = entry["door_casing_ends"]
			material.set_shader_parameter("door_casing", Vector4(casing_ends.x, casing_ends.y, style.DOOR_TOP, style.door_casing_width))
			material.set_shader_parameter("storefront_doorway", entry["storefront_doorway"])
			material.set_shader_parameter("storefront_window_span", entry["storefront_window_span"])
			if casing_ends != Vector2.ZERO or entry["storefront_doorway"] != Vector2.ZERO:
				var wall_start: Vector2 = entry["world_a"]
				material.set_shader_parameter("door_frame_center", style.door_frame_center(is_equal_approx(wall_start.y, style.FOOTPRINT.position.y)))
			material.set_shader_parameter("door_reveal_width", style.door_reveal_width)
			material.set_shader_parameter("door_panel_depth", style.door_panel_depth)
			var aperture: Rect2 = style.WINDOW_APERTURE
			material.set_shader_parameter("storefront_window_aperture", Vector4(aperture.position.x, aperture.position.y, aperture.end.x, aperture.end.y))
			material.set_shader_parameter("storefront_window_mullion", style.WINDOW_MULLION_HALF_SIZE)
			if entry["storefront_window"]:
				material.set_shader_parameter("storefront_window_recess", style.window_recess_depth)
			if entry["storefront_window"] or int(variant.get("role", 0)) in [1, 3]:
				material.set_shader_parameter("storefront_glass_tint", style.glass_tint)
				material.set_shader_parameter("storefront_glass_shine", style.glass_shine)
				material.set_shader_parameter("storefront_glass_shine_width", style.glass_shine_width)
				material.set_shader_parameter("storefront_glass_fragment_reach", style.glass_fragment_reach)
		material.set_shader_parameter("focal_length", FOCAL_LENGTH)
		material.set_shader_parameter("horizon_y", HORIZON_Y)
		material.set_shader_parameter("projection_offset", projection_offset)
		material.set_shader_parameter("light_dither_near_half_width_pixels", depth_dither_near_half_width_pixels)
		material.set_shader_parameter("light_dither_far_half_width_pixels", _depth_dither_far_half_width_pixels())
		material.set_shader_parameter("light_dither_steps", FLOOR_LIGHT_DITHER_STEPS)
		material.set_shader_parameter("light_dither_matrix_size", depth_dither_matrix_size)
		material.set_shader_parameter("endpoint_corner_tones", Vector2(entry.get("corner_tone_a", 0.0), entry.get("corner_tone_b", 0.0)))
		material.set_shader_parameter("wall_opacity", float(entry.get("camera_cutaway_opacity", 1.0)))
		material.set_shader_parameter("use_camera_cutaway_fade", bool(entry.get("camera_cutaway_fade", false)))
		material.set_shader_parameter("wall_world_a", Vector2(entry.get("world_a", Vector2.ZERO)))
		material.set_shader_parameter("wall_world_b", Vector2(entry.get("world_b", Vector2.ZERO)))
		material.set_shader_parameter("cutaway_contact_a", Vector2(entry.get("camera_cutaway_contact_a", Vector2.ZERO)))
		material.set_shader_parameter("cutaway_contact_b", Vector2(entry.get("camera_cutaway_contact_b", Vector2.ZERO)))
		material.set_shader_parameter("cutaway_inner_radius", float(entry.get("camera_cutaway_inner_radius", 0.0)))
		material.set_shader_parameter("cutaway_fade_width", float(entry.get("camera_cutaway_fade_width", 0.01)))
		var use_gpu_mips := not fence and integer_uv_scale_snap_enabled and gpu_wall_base_mip_texture != null
		material.set_shader_parameter("use_daylight", daylight)
		_set_town_lighting(material)
		if controller.outdoor_town:
			material.set_shader_parameter("town_camera_origin", Vector2(entry["camera_origin"]))
			var is_storefront: bool = controller.generated_town == null or controller.generated_town.prototype != null
			var awning: Rect2 = style.porch_rect() if is_storefront else Rect2()
			var footprint: Rect2i = style.FOOTPRINT if is_storefront else Rect2i()
			material.set_shader_parameter("storefront_footprint", Vector4(footprint.position.x, footprint.position.y, footprint.end.x, footprint.end.y))
			material.set_shader_parameter("storefront_construction", Vector3(style.corner_post_width, style.apron_bottom(), style.siding_lap_relief))
			material.set_shader_parameter("storefront_awning_rect", Vector4(awning.position.x, awning.position.y, awning.end.x, awning.end.y))
			material.set_shader_parameter("storefront_awning_heights", Vector2(style.AWNING_FRONT, style.AWNING_BACK))
			material.set_shader_parameter("storefront_floor_height", style.porch_height)
			material.set_shader_parameter("storefront_facade_base", style.ROOF_FRONT)
			material.set_shader_parameter("timber_lighting", Vector3(style.timber_edge_highlight, style.ledge_shadow, style.awning_shadow))
			if fence:
				material.set_shader_parameter("fence_post", fence_post)
				material.set_shader_parameter("fence_heights", fence_heights)
				material.set_shader_parameter("fence_post_half_width", style.fence_post_half_width)
				material.set_shader_parameter("fence_rail_half_width", style.fence_rail_half_width)
			_prepare_town_building_planes()
			material.set_shader_parameter("town_variant_plane_bounds", town_variant_plane_bounds)
			material.set_shader_parameter("town_variant_plane_heights", town_variant_plane_heights)
			material.set_shader_parameter("town_variant_plane_count", town_plane_occluder_count)
			material.set_shader_parameter("town_ceiling_height", WALL_HEIGHT)
			material.set_shader_parameter("town_camera_forward", forward)
			material.set_shader_parameter("town_camera_right", right)
		material.set_shader_parameter("use_town_fence", fence)
		material.set_shader_parameter("use_town_lintel", bool(entry.get("lintel", false)))
		material.set_shader_parameter("base_texture", gpu_wall_base_mip_texture if use_gpu_mips else source_texture)
		material.set_shader_parameter("base_texture_size", source_size)
		material.set_shader_parameter("use_integer_uv_scale_snap", use_gpu_mips)
		material.set_shader_parameter("use_semantic_wall_material", semantic_wall_material_enabled)
		material.set_shader_parameter("semantic_lattice_min_logical_line_width", semantic_lattice_min_logical_line_width)
		material.set_shader_parameter("use_semantic_lattice_anisotropic_filter", semantic_lattice_anisotropic_filter_enabled)
		material.set_shader_parameter("use_depth_light_dither", wall_depth_light_dither_enabled)
		material.set_shader_parameter("show_depth_light_dither_debug", wall_depth_light_dither_debug_enabled)
		material.set_shader_parameter("use_layer_parallax", use_layers)
		material.set_shader_parameter("layer1_texture", gpu_wall_layer1_mip_texture if use_gpu_mips and gpu_wall_layer1_mip_texture != null else (wall_layer1_texture if wall_layer1_texture != null else wall_source_texture))
		material.set_shader_parameter("layer2_texture", gpu_wall_layer2_mip_texture if use_gpu_mips and gpu_wall_layer2_mip_texture != null else (wall_layer2_texture if wall_layer2_texture != null else wall_source_texture))
		material.set_shader_parameter("layer_texture_size", Vector2(wall_layer1_image.get_width(), wall_layer1_image.get_height()) if wall_layer1_image != null else Vector2(wall_source_image.get_width(), wall_source_image.get_height()))
		material.set_shader_parameter("layer1_offset", layer_offset * layer1_weight)
		material.set_shader_parameter("layer2_offset", layer_offset * layer2_weight)
		material.set_shader_parameter("clamp_layer_edges", layer_uv_edge_clamp_enabled)
		# Each wall is painted inside its camera-facing source cell. Characters in
		# that cell use the immediately later layer, while nearer cells paint over
		# the complete far-cell group.
		sprite.z_index = int(entry.get("wall_draw_layer", (controller._character_layer_for_view_depth(float(entry["cell_draw_depth"])) + 1) if controller != null else index))
	wall_art_sprite.visible = false
	return entries.size()


func _storefront_wall_data(style: Resource, origin: Vector2) -> Dictionary:
	var footprint := Rect2(style.FOOTPRINT)
	var distance := origin.distance_to(origin.clamp(footprint.position, footprint.end))
	var detail: Vector2 = style.siding_detail_distance
	var lower_boxes := PackedVector3Array()
	var upper_boxes := PackedVector3Array()
	for trim: Dictionary in style.trim_spans():
		var thickness := float(trim.get("thickness", 0.0))
		if thickness <= 0.0:
			continue
		var a: Vector2 = trim["a"]
		var b: Vector2 = trim["b"]
		var padding := (b - a).orthogonal().normalized().abs() * thickness * 0.5
		var lower := a.min(b) - padding
		var upper := a.max(b) + padding
		lower_boxes.append(Vector3(lower.x, lower.y, trim["bottom"]))
		upper_boxes.append(Vector3(upper.x, upper.y, trim["height"]))
	var count := lower_boxes.size()
	lower_boxes.resize(7)
	upper_boxes.resize(7)
	return {"box_count": count, "box_min": lower_boxes, "box_max": upper_boxes,
		"course_height": style.siding_course_height(), "siding_detail": 1.0 - smoothstep(detail.x, maxf(detail.y, detail.x + 0.01), distance)}


# Match the shader's paint envelope. Painter overlap and cutaway still use
# quad_bounds, which describe the underlying geometry independently.
func _town_wall_carrier(entry: Dictionary, batch: Dictionary, cap: bool, fence: bool,
		post: Vector2, fence_heights: Vector4, center: Vector2, forward: Vector2, right: Vector2) -> Rect2:
	var origin: Vector2 = entry["camera_origin"]
	var a: Vector2 = entry["first_local"]
	var b: Vector2 = entry["second_local"]
	var bounds: Rect2 = entry["quad_bounds"]
	if fence:
		bounds = _town_fence_carrier(a, b, _to_view(post, origin, forward, right), fence_heights, center)
	elif not batch.is_empty():
		var lower: Vector3 = batch["minimum"]
		var upper: Vector3 = batch["maximum"]
		bounds = _project_carrier_box(lower, upper, origin, forward, right, center, NEAR_CLIP)
		if entry["variant"]["style"].blueprint_gable and bounds.has_area():
			bounds = bounds.grow(1.0)
	else:
		# Wall rays accept any positive depth. The existing painter quad clamps
		# its endpoints to NEAR_CLIP, so it can be too small next to the camera.
		if minf(a.y, b.y) < NEAR_CLIP:
			var top: Vector2 = entry["face_top"]
			bounds = _project_carrier_span(a, b, top, float(entry["face_bottom"]), center, 0.000001)
		if cap and VIRTUAL_CAMERA_HEIGHT > float(entry["face_top"].x):
			var rect: Rect2 = entry["porch_cap"]
			var z: float = entry["face_top"].x
			var cap_bounds := _project_carrier_box(Vector3(rect.position.x, rect.position.y, z),
				Vector3(rect.end.x, rect.end.y, z), origin, forward, right, center, NEAR_CLIP)
			if cap_bounds.has_area():
				bounds = bounds.merge(cap_bounds) if bounds.has_area() else cap_bounds
	# Round outward to keep the original logical cell centers at the silhouette.
	var first := bounds.position.floor()
	var last := bounds.end.ceil()
	return Rect2(first, last - first).intersection(Rect2(Vector2.ZERO, VIEW_SIZE))


func _project_carrier_span(a: Vector2, b: Vector2, top: Vector2, bottom: float,
		center: Vector2, near_depth: float) -> Rect2:
	if maxf(a.y, b.y) < near_depth:
		return Rect2()
	if a.y < near_depth:
		var t := (near_depth - a.y) / (b.y - a.y)
		a = Vector2(lerpf(a.x, b.x, t), near_depth)
		top.x = lerpf(top.x, top.y, t)
	elif b.y < near_depth:
		var t := (near_depth - b.y) / (a.y - b.y)
		b = Vector2(lerpf(b.x, a.x, t), near_depth)
		top.y = lerpf(top.y, top.x, t)
	var scale_a := FOCAL_LENGTH / a.y
	var scale_b := FOCAL_LENGTH / b.y
	var x := Vector2(center.x + a.x * scale_a, center.x + b.x * scale_b)
	var y_min := center.y + minf((VIRTUAL_CAMERA_HEIGHT - top.x) * scale_a, (VIRTUAL_CAMERA_HEIGHT - top.y) * scale_b)
	var y_max := center.y + maxf((VIRTUAL_CAMERA_HEIGHT - bottom) * scale_a, (VIRTUAL_CAMERA_HEIGHT - bottom) * scale_b)
	# Clamp the extrema before subtracting. Near-eye coordinates can be large
	# enough that storing position and size loses the visible edge to rounding.
	var first := Vector2(minf(x.x, x.y), y_min).clamp(Vector2.ZERO, VIEW_SIZE)
	var last := Vector2(maxf(x.x, x.y), y_max).clamp(Vector2.ZERO, VIEW_SIZE)
	return Rect2(first, last - first)


func _project_carrier_box(lower: Vector3, upper: Vector3, origin: Vector2, forward: Vector2,
		right: Vector2, center: Vector2, near_depth: float) -> Rect2:
	var a := _to_view(Vector2(lower.x, lower.y), origin, forward, right)
	var b := _to_view(Vector2(upper.x, lower.y), origin, forward, right)
	var c := _to_view(Vector2(upper.x, upper.y), origin, forward, right)
	var d := _to_view(Vector2(lower.x, upper.y), origin, forward, right)
	var top := Vector2.ONE * upper.z
	var bounds := Rect2()
	# Each side contributes its corners and any intersections with the near plane.
	for edge: Vector4 in [Vector4(a.x, a.y, b.x, b.y), Vector4(b.x, b.y, c.x, c.y),
			Vector4(c.x, c.y, d.x, d.y), Vector4(d.x, d.y, a.x, a.y)]:
		if maxf(edge.y, edge.w) < near_depth:
			continue
		var side := _project_carrier_span(Vector2(edge.x, edge.y), Vector2(edge.z, edge.w), top, lower.z, center, near_depth)
		# Sides viewed edge-on still contribute extrema to the box.
		bounds = side if bounds == Rect2() else bounds.merge(side)
	return bounds


func _town_fence_carrier(a: Vector2, b: Vector2, post: Vector2, heights: Vector4, center: Vector2) -> Rect2:
	# Fence rails deliberately rasterize whole columns, with a minimum pitch
	# and width. Use the same depth envelope as town_fence_rail_hit.
	const near_depth := 0.005
	var bounds := Rect2()
	if maxf(a.y, b.y) > near_depth:
		if a.y < near_depth:
			a = Vector2(lerpf(a.x, b.x, (near_depth - a.y) / (b.y - a.y)), near_depth)
		elif b.y < near_depth:
			b = Vector2(lerpf(b.x, a.x, (near_depth - b.y) / (a.y - b.y)), near_depth)
		var scales := Vector2(FOCAL_LENGTH / a.y, FOCAL_LENGTH / b.y)
		var x := (Vector2(center.x + a.x * scales.x, center.x + b.x * scales.y)).floor()
		var first := _town_fence_screen_rows(scales.x, heights, center.y)
		var second := _town_fence_screen_rows(scales.y, heights, center.y)
		var max_half_width := maxf(heights.z * maxf(scales.x, scales.y) * 0.5, 0.5)
		var upper := floorf(minf(first.x, second.x) - max_half_width)
		var lower := ceilf(maxf(first.x + first.y, second.x + second.y) + max_half_width + 1.0)
		bounds = Rect2(minf(x.x, x.y), upper, absf(x.x - x.y) + 1.0, lower - upper)
	var half: float = controller.STOREFRONT_STYLE.fence_post_half_width
	var post_bounds := Rect2()
	if post.y > minf(heights.y * 0.5, 2.0 * half) * FOCAL_LENGTH:
		var scale := FOCAL_LENGTH / post.y
		var rows := _town_fence_screen_rows(scale, heights, center.y)
		var top := minf(floorf(rows.x) - 1.0, floorf(center.y + (VIRTUAL_CAMERA_HEIGHT - heights.w) * scale))
		post_bounds = Rect2(floorf(center.x + post.x * scale), top, 1.0, floorf(rows.z) + 1.0 - top)
	else:
		# The box shader accepts positive hits even when the camera is inside it.
		# A camera-depth crossing can project outside the entire logical view.
		var radius := half * sqrt(2.0)
		if post.y + radius > 0.0:
			if post.y <= radius:
				return Rect2(Vector2.ZERO, VIEW_SIZE)
			post_bounds = _project_carrier_span(post - Vector2.ONE * radius, post + Vector2.ONE * radius,
				Vector2.ONE * heights.w, 0.0, center, 0.000001)
			var other := _project_carrier_span(post + Vector2(-radius, radius), post + Vector2(radius, -radius),
				Vector2.ONE * heights.w, 0.0, center, 0.000001)
			post_bounds = post_bounds.merge(other)
	return bounds.merge(post_bounds) if bounds.has_area() and post_bounds.has_area() else (bounds if bounds.has_area() else post_bounds)


func _town_fence_screen_rows(scale: float, heights: Vector4, horizon: float) -> Vector3:
	var pitch := maxf(2.0, heights.y * scale)
	var ground := horizon + VIRTUAL_CAMERA_HEIGHT * scale
	var upper := minf(horizon + (VIRTUAL_CAMERA_HEIGHT - heights.x - heights.y - heights.z * 0.5) * scale,
		floorf(ground) - 1.0 - pitch)
	return Vector3(upper, pitch, ground)


func _cache_town_support_boxes(building: TownBuildingStyle, members: Array[Dictionary]) -> void:
	var boxes := PackedVector4Array()
	var width := building.porch_post_width()
	var half := width * 0.5
	for member in members:
		if not is_zero_approx(float(member["bottom"])) or not is_equal_approx(float(member["thickness"]), width):
			continue
		var a: Vector2 = member["a"]
		var b: Vector2 = member["b"]
		boxes.append(Vector4(minf(a.x, b.x), a.y - half, maxf(a.x, b.x), a.y + half))
	var count := mini(boxes.size(), building.SUPPORT_LIMIT)
	boxes.resize(building.SUPPORT_LIMIT)
	var awning := building.awning_heights()
	town_porch_supports[building] = {"count": count, "boxes": boxes, "top": minf(awning.x, awning.y)}


func _bind_town_support_boxes(material: ShaderMaterial, building: TownBuildingStyle) -> void:
	if not town_porch_supports.has(building):
		_cache_town_support_boxes(building, building.porch_members())
	var supports: Dictionary = town_porch_supports[building]
	material.set_shader_parameter("town_support_count", supports["count"])
	material.set_shader_parameter("town_support_boxes", supports["boxes"])
	material.set_shader_parameter("town_support_top", supports["top"])


func _bind_town_timber_batch(material: ShaderMaterial, entry: Dictionary, batch: Dictionary, index: int, runs: Array) -> void:
	var building: TownBuildingStyle = entry["variant"]["style"]
	material.set_shader_parameter("projection_center", Vector2(VIEW_SIZE.x * 0.5, HORIZON_Y) + _overscan_projection_offset())
	material.set_shader_parameter("camera_origin", entry["camera_origin"])
	material.set_shader_parameter("camera_forward", controller._view_forward_vector().normalized())
	material.set_shader_parameter("camera_right", controller._view_right_vector().normalized())
	material.set_shader_parameter("eye_height", VIRTUAL_CAMERA_HEIGHT)
	material.set_shader_parameter("ceiling_height", WALL_HEIGHT)
	material.set_shader_parameter("focal_length", FOCAL_LENGTH)
	material.set_shader_parameter("timber_color", building.timber)
	material.set_shader_parameter("baluster_rail_shadow", building.baluster_rail_shadow)
	var coffee: Resource = controller.STOREFRONT_STYLE
	material.set_shader_parameter("timber_lighting", Vector2(coffee.timber_edge_highlight, coffee.ledge_shadow))
	material.set_shader_parameter("eave_height", minf(building.awning_heights().x, building.awning_heights().y))
	var geometry: Dictionary = batch["geometry"]
	material.set_shader_parameter("group_lower", geometry["minimum"])
	material.set_shader_parameter("group_upper", geometry["maximum"])
	material.set_shader_parameter("member_count", geometry["counts"])
	material.set_shader_parameter("member_lower", geometry["lower"])
	material.set_shader_parameter("member_upper", geometry["upper"])
	material.set_shader_parameter("run_index", batch["run"])
	material.set_shader_parameter("gable_porch_outline", building.blueprint_gable)
	if building.blueprint_gable:
		material.set_shader_parameter("outline_color", building.coffee_kit.gable_outline)
		_bind_gable_porch_wall_occlusion(material, building, entry["camera_origin"])
	var occluding_runs := 0
	var cutaway_contacts := PackedVector4Array()
	var cutaway_ranges := PackedVector2Array()
	cutaway_contacts.resize(4)
	cutaway_ranges.resize(4)
	var bounds: Rect2 = entry["quad_bounds"]
	for run: Dictionary in runs:
		var other: Dictionary = run["entry"]
		var other_index: int = run["index"]
		var other_layer: int = other["wall_draw_layer"]
		var run_index: int = other["timber_batch"]["run"]
		if other.get("camera_cutaway_fade", false):
			var a: Vector2 = other["camera_cutaway_contact_a"]
			var b: Vector2 = other["camera_cutaway_contact_b"]
			cutaway_contacts[run_index] = Vector4(a.x, a.y, b.x, b.y)
			cutaway_ranges[run_index] = Vector2(other["camera_cutaway_inner_radius"], other["camera_cutaway_fade_width"])
		if other_layer < entry["wall_draw_layer"] or (other_layer == entry["wall_draw_layer"] and other_index < index):
			if bounds.intersects(other["quad_bounds"]):
				occluding_runs |= 1 << run_index
	material.set_shader_parameter("occluding_runs", occluding_runs)
	material.set_shader_parameter("cutaway_contacts", cutaway_contacts)
	material.set_shader_parameter("cutaway_ranges", cutaway_ranges)
	_prepare_town_building_planes()
	material.set_shader_parameter("plane_bounds", town_variant_plane_bounds)
	material.set_shader_parameter("plane_heights", town_variant_plane_heights)
	material.set_shader_parameter("plane_count", town_plane_occluder_count)
	_set_town_lighting(material)


# _load_runtime_ceiling_layers: Read the independently-authored ceiling base
# and transparent foreground once.  Their shared dimensions are important: the
# two images use the same ceiling-cell UV coordinates before their adjustable
# view-dependent offset is applied.
func _load_runtime_ceiling_layers() -> void:
	ceiling_layer1_image = null
	ceiling_layer2_image = null
	ceiling_layer1_texture = load(CEILING_LAYER1_PATH) as Texture2D
	ceiling_layer2_texture = load(CEILING_LAYER2_PATH) as Texture2D
	if ceiling_layer1_texture == null or ceiling_layer2_texture == null:
		push_error("Could not load runtime ceiling layer textures.")
		return
	ceiling_layer1_image = ceiling_layer1_texture.get_image()
	ceiling_layer2_image = ceiling_layer2_texture.get_image()
	if ceiling_layer1_image == null or ceiling_layer2_image == null:
		push_error("Could not read runtime ceiling layer textures.")
		return
	if ceiling_layer1_image.get_size() != ceiling_layer2_image.get_size():
		push_error("Runtime ceiling layers must share the same dimensions.")
		ceiling_layer1_image = null
		ceiling_layer2_image = null
		return
	ceiling_layer1_mip_images = _build_mip_chain(ceiling_layer1_image)
	ceiling_layer2_mip_images = _build_mip_chain(ceiling_layer2_image)
	_rebuild_gpu_plane_sampling_textures()


# _set_height_texture_for_color_path: Height data belongs to one specific
# authored color texture.  Other test textures intentionally stay flat so the
# stripe/mip experiments remain isolated and comparable.
func _set_height_texture_for_color_path(color_path: String) -> void:
	wall_height_image = null
	if color_path != RUNTIME_MASTER_WALL_MAIN_PATH:
		return
	var height_texture := load(RUNTIME_MASTER_WALL_MAIN_HEIGHT_PATH) as Texture2D
	if height_texture == null:
		push_error("Could not load runtime wall height texture: %s" % RUNTIME_MASTER_WALL_MAIN_HEIGHT_PATH)
		return
	var height_image := height_texture.get_image()
	if height_image == null:
		push_error("Could not read runtime wall height texture: %s" % RUNTIME_MASTER_WALL_MAIN_HEIGHT_PATH)
		return
	if height_image.get_size() != wall_source_image.get_size():
		push_error("Runtime wall color and height textures must have matching dimensions.")
		return
	wall_height_image = height_image


# set_integer_uv_scale_snap_enabled: Quantizes each projective texture footprint
# before choosing a mip level. It deliberately does not move any surface or camera.
func set_integer_uv_scale_snap_enabled(enabled: bool) -> void:
	integer_uv_scale_snap_enabled = enabled
	_rebuild_runtime_floor_surfaces(_visible_floor_cells())
	_rebuild_runtime_ceiling_surfaces(_visible_ceiling_cells())
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	if controller.outdoor_town:
		_update_storefront_planes()
	_refresh_runtime_status(last_wall_entries.size())


# set_wall_ewa_filter_enabled: Toggles the wall-oriented anisotropic sample
# pass.  Its major axis is derived from the inverse homography, so it follows
# the compressed texture direction of a wall instead of assuming floor axes.
func set_wall_ewa_filter_enabled(enabled: bool) -> void:
	wall_ewa_filter_enabled = enabled
	_rebuild()


# set_semantic_wall_material_enabled: A/B the authored bitmap plus runtime
# mipmaps against the procedural trim/wallpaper/panel material.  It changes
# no geometry, camera state, wall ordering, or lighting.
func set_semantic_wall_material_enabled(enabled: bool) -> void:
	semantic_wall_material_enabled = enabled
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_refresh_runtime_status(last_wall_entries.size())


func set_semantic_lattice_min_logical_line_width(width: float) -> void:
	semantic_lattice_min_logical_line_width = clampf(width, 0.0, 4.0)
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_refresh_runtime_status(last_wall_entries.size())
	_show_tuning_readout("Lattice minimum: %.2f px" % semantic_lattice_min_logical_line_width)


func set_wall_depth_light_dither_enabled(enabled: bool) -> void:
	wall_depth_light_dither_enabled = enabled
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_refresh_runtime_status(last_wall_entries.size())


func set_wall_depth_light_dither_debug_enabled(enabled: bool) -> void:
	wall_depth_light_dither_debug_enabled = enabled
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_refresh_runtime_status(last_wall_entries.size())
	_show_tuning_readout("Depth dither view: %s" % ("ON" if enabled else "OFF"))


func _set_plane_dither_parameters(material: ShaderMaterial) -> void:
	material.set_shader_parameter("floor_light_dither_near_half_width_pixels", depth_dither_near_half_width_pixels)
	material.set_shader_parameter("floor_light_dither_far_half_width_pixels", _depth_dither_far_half_width_pixels())
	material.set_shader_parameter("floor_light_dither_matrix_size", depth_dither_matrix_size)


func _depth_dither_far_half_width_pixels() -> float:
	# Retain the original 3 px near / 1 px far relationship as width changes.
	return maxf(0.25, depth_dither_near_half_width_pixels / 3.0)


func _dither_menu_index_for_size(matrix_size: int) -> int:
	match matrix_size:
		0: return 0
		2: return 1
		4: return 2
		8: return 3
		_: return 1


func _dither_matrix_size_for_menu_index(index: int) -> int:
	match index:
		0: return 0
		1: return 2
		2: return 4
		3: return 8
		_: return 2


func _refresh_dither_radial_menu() -> void:
	if !is_instance_valid(dither_radial_menu):
		return
	var smooth_marker := ">" if dither_menu_selection == 0 else " "
	var bayer2_marker := ">" if dither_menu_selection == 1 else " "
	var bayer4_marker := ">" if dither_menu_selection == 2 else " "
	var bayer8_marker := ">" if dither_menu_selection == 3 else " "
	dither_radial_menu.text = "DEPTH DITHER\n\n        %s 2Ãƒâ€”2\n\n%s Smooth       %s 4Ãƒâ€”4\n\n        %s 8Ãƒâ€”8\n\nHold D-pad left Ã‚Â· aim right stick Ã‚Â· release" % [bayer2_marker, smooth_marker, bayer4_marker, bayer8_marker]
	dither_radial_menu.visible = true


func _set_dither_menu_right_stick_capture(captured: bool) -> void:
	# The character controller samples the stick directly for camera turning.
	# Flag that one live controller while LB is held so the menu can own it.
	if is_instance_valid(controller):
		controller.set_meta("coordinate_dither_menu_captures_right_stick", captured)


func set_depth_dither_matrix_size(matrix_size: int) -> void:
	depth_dither_matrix_size = matrix_size if matrix_size in [0, 2, 4, 8] else 2
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_rebuild_runtime_floor_surfaces(_visible_floor_cells())
	_rebuild_runtime_ceiling_surfaces(_visible_ceiling_cells())
	if controller != null and controller.outdoor_town:
		_update_storefront_planes()
	_refresh_runtime_status(last_wall_entries.size())
	var label := "Smooth" if depth_dither_matrix_size == 0 else "Bayer %dÃƒâ€”%d" % [depth_dither_matrix_size, depth_dither_matrix_size]
	_show_tuning_readout("Depth dither: %s" % label)


func set_depth_dither_gradient_width(near_width: float) -> void:
	depth_dither_near_half_width_pixels = clampf(near_width, 0.5, 12.0)
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_rebuild_runtime_floor_surfaces(_visible_floor_cells())
	_rebuild_runtime_ceiling_surfaces(_visible_ceiling_cells())
	if controller != null and controller.outdoor_town:
		_update_storefront_planes()
	_refresh_runtime_status(last_wall_entries.size())
	_show_tuning_readout("Depth gradient: %.1f px" % depth_dither_near_half_width_pixels)


func set_semantic_lattice_anisotropic_filter_enabled(enabled: bool) -> void:
	semantic_lattice_anisotropic_filter_enabled = enabled
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_refresh_runtime_status(last_wall_entries.size())
	_show_tuning_readout("Wallpaper EWA: %s" % ("ON" if enabled else "OFF"))


# _show_tuning_readout: Brief confirmation for the live wallpaper controls.
# It is separate from the debug panel so it remains legible even when that
# panel is hidden, and never persists longer than three seconds.
func _show_tuning_readout(message: String) -> void:
	if !is_instance_valid(tuning_readout):
		return
	tuning_readout.text = message
	tuning_readout.visible = true
	tuning_readout_remaining = 3.0


# set_wall_parallax_enabled: Lets the raised/recessed master-wall test be
# compared directly against the same projected quads without relief mapping.
func set_wall_parallax_enabled(enabled: bool) -> void:
	wall_parallax_enabled = enabled
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_refresh_runtime_status(last_wall_entries.size())


# set_ceiling_parallax_enabled: Retain the base ceiling texture but turn its
# independent transparent relief layer on/off for direct comparison.
func set_ceiling_parallax_enabled(enabled: bool) -> void:
	ceiling_parallax_enabled = enabled
	_rebuild_runtime_ceiling_surfaces(_visible_ceiling_cells())
	_refresh_runtime_status(last_wall_entries.size())


# set_layer_uv_edge_clamp_enabled: Extends an offset layer's outermost texel
# when its UV shift exits the source rectangle.  Unlike tiling, this never
# repeats windows or trim; it only prevents transparent fringe gaps at a wall.
func set_layer_uv_edge_clamp_enabled(enabled: bool) -> void:
	layer_uv_edge_clamp_enabled = enabled
	_rebuild_runtime_wall_surfaces(last_wall_entries)
	_refresh_runtime_status(last_wall_entries.size())


# get_parallax_tuning_value: Lets the shared F3 diagnostics display the
# current layer settings without creating a second, fixed-position overlay.
func get_parallax_tuning_value(key: String) -> float:
	match key:
		"depth": return parallax_max_texels
		"side": return parallax_side_multiplier
		"vertical": return parallax_vertical_multiplier
		"balance": return layer_movement_balance
		"ceiling_depth": return ceiling_parallax_max_texels
		"ceiling_side": return ceiling_parallax_side_multiplier
		"ceiling_forward": return ceiling_parallax_depth_multiplier
		"ceiling_balance": return ceiling_layer_movement_balance
	return 0.0


# set_parallax_tuning_value: Applies one F3 layer-tuning edit immediately.
func set_parallax_tuning_value(key: String, value: float) -> void:
	match key:
		"depth": parallax_max_texels = value
		"side": parallax_side_multiplier = value
		"vertical": parallax_vertical_multiplier = value
		"balance": layer_movement_balance = value
		"ceiling_depth": ceiling_parallax_max_texels = value
		"ceiling_side": ceiling_parallax_side_multiplier = value
		"ceiling_forward": ceiling_parallax_depth_multiplier = value
		"ceiling_balance": ceiling_layer_movement_balance = value
	if key.begins_with("ceiling_"):
		_rebuild_runtime_ceiling_surfaces(_visible_ceiling_cells())
	else:
		_rebuild_runtime_wall_surfaces(last_wall_entries)
	_refresh_runtime_status(last_wall_entries.size())

func _refresh_runtime_status(visible_wall_count: int) -> void:
	var layer_mode_available := wall_layer1_image != null and wall_layer2_image != null
	var displayed_texture_label := "Wall_Layer1+Layer2" if wall_parallax_enabled and layer_mode_available else active_wall_texture_label
	var ceiling_layers_available := ceiling_layer1_image != null and ceiling_layer2_image != null
	var render_backend := "GPU" if _can_use_gpu_wall_renderer() else "CPU"
	var status_text := "Coord %s | %d walls | %s | Wall:%s [G/K] | Floor:%s [M]\nT:%s  Y:%s  U:%s  H:%s  J:%s  B:%s  N:%s [/]  I:%s  O:%s  D-pad right:%s  P:%s  C:%s  L:%s  V:%s" % [_pose_key(), visible_wall_count, render_backend, displayed_texture_label, active_floor_texture_label, "ON" if show_runtime_walls else "OFF", "ON" if show_quad_outlines else "OFF", "ON" if integer_uv_scale_snap_enabled else "OFF", "ON" if wall_ewa_filter_enabled else "OFF", "SEM" if semantic_wall_material_enabled else "BMP", str(semantic_lattice_min_logical_line_width), "ON" if wall_depth_light_dither_enabled else "OFF", "ON" if wall_depth_light_dither_debug_enabled else "OFF", "ON" if semantic_lattice_anisotropic_filter_enabled else "OFF", "ON" if wall_parallax_enabled and layer_mode_available else "OFF", "ON" if ceiling_parallax_enabled and ceiling_layers_available else "OFF", "ON" if layer_uv_edge_clamp_enabled else "OFF", "ON" if gpu_wall_renderer_enabled else "OFF", "SEM" if semantic_floor_material_enabled else "BMP"]
	if is_instance_valid(status):
		status.text = status_text
	if is_instance_valid(runtime_status):
		runtime_status.text = status_text
		runtime_status.visible = controller != null and controller.debug_menu_open

func _rebuild_runtime_wall_surfaces(entries: Array[Dictionary]) -> int:
	if wall_render_image == null or wall_render_texture == null or wall_source_image == null:
		return 0
	if _can_use_gpu_wall_renderer():
		var gpu_started_us := Time.get_ticks_usec()
		var gpu_count := _rebuild_gpu_wall_surfaces(entries)
		# The visible raster work is now asynchronous GPU work.  Keep timing the
		# small uniform/sprite update so the CSV can show the CPU saving directly.
		profile_wall_raster_us = Time.get_ticks_usec() - gpu_started_us
		profile_upload_us = 0
		return gpu_count
	_set_gpu_wall_sprites_visible(false)
	wall_art_sprite.visible = true
	var raster_started_us := Time.get_ticks_usec()
	wall_render_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	# Entries are far-to-near, so nearer opaque texels naturally occlude farther
	# wall texels without requiring a separate depth buffer in this small test.
	for entry in entries:
		_rasterize_wall_entry(entry)
	profile_wall_raster_us = Time.get_ticks_usec() - raster_started_us
	var upload_started_us := Time.get_ticks_usec()
	wall_render_texture.update(wall_render_image)
	profile_upload_us += Time.get_ticks_usec() - upload_started_us
	return entries.size()


# get_wall_depth_debug_entries: Supplies the current projected wall quads and
# their exact Canvas depth layer to the controller's F3 readout. This is
# diagnostic data only; it does not participate in wall selection or drawing.
func get_wall_depth_debug_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in last_wall_entries:
		var depth := float(entry.get("depth", 0.0))
		result.append({
			"quad": entry.get("quad", PackedVector2Array()),
			"edge_key": entry.get("edge_key", ""),
			"facing_cell": entry.get("facing_cell", Vector2i(-1, -1)),
			"depth": depth,
			"z_index": int(entry.get("wall_draw_layer", (controller._character_layer_for_view_depth(float(entry.get("cell_draw_depth", depth))) + 1) if controller != null else 0)),
		})
	return result


# get_local_player_fan_draw_order_debug_entries: Supplies the exact visible
# wall segments and their final local-player painter decision.  The controller
# consumes this read-only snapshot for its F3 diagnostic; it never feeds back
# into wall selection, fading, or ordering.
func get_local_player_fan_draw_order_debug_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in last_wall_entries:
		result.append({
			"edge_key": String(entry.get("edge_key", "")),
			"a": Vector2(entry.get("world_a", Vector2.ZERO)),
			"b": Vector2(entry.get("world_b", Vector2.ZERO)),
			"fan_contact": bool(entry.get("local_player_fan_contact", false)),
			"wall_draw_layer": int(entry.get("wall_draw_layer", 0)),
		})
	return result


# runtime_wall_impact_layer: Returns the effect layer only when this camera is
# on the projectile's impact side of the retained wall. A shared thin wall
# blocks shots from both directions, but its impact art is not visible through
# the opposite/back face.
func _entry_matches_physical_edge(entry: Dictionary, edge_key: String) -> bool:
	var surface: Dictionary = town_impact_surfaces.get(edge_key, {})
	var shell_face := int(entry.get("storefront_footprint_face", -1))
	var render_key: String = entry.get("edge_key", "")
	return render_key == edge_key or render_key == surface.get("render_key", null) or (shell_face >= 0 and storefront_physical_face_indices.get(edge_key, -1) == shell_face)


func runtime_wall_impact_layer(edge_key: String, projectile_direction: Vector2) -> int:
	if controller == null or projectile_direction.length_squared() <= 0.000001:
		return -1
	var surface: Dictionary = town_impact_surfaces.get(edge_key, {})
	for entry in last_wall_entries:
		if not _entry_matches_physical_edge(entry, edge_key):
			continue
		var world_a: Vector2 = surface.get("a", entry["world_a"])
		var world_b: Vector2 = surface.get("b", entry["world_b"])
		var edge_direction := world_b - world_a
		if edge_direction.length_squared() <= 0.000001:
			return -1
		var normal := Vector2(-edge_direction.y, edge_direction.x).normalized()
		var midpoint := (world_a + world_b) * 0.5
		var viewer_side := (Vector2(entry.get("camera_origin", Vector2.ZERO)) - midpoint).dot(normal)
		var impact_side := -projectile_direction.normalized().dot(normal)
		if viewer_side * impact_side <= 0.0001:
			return -1
		if not surface.is_empty():
			return int(entry["wall_draw_layer"]) + 3
		var depth := float(entry.get("depth", 0.0))
		return controller._character_layer_for_view_depth(float(entry.get("cell_draw_depth", depth))) + 4
	return -1


# runtime_wall_impact_colors: Samples a 2Ãƒâ€”2 texel patch around the real wall contact so splinters can use nearby wood-color variation.
func runtime_wall_impact_colors(edge_key: String, hit_position: Vector2) -> Array[Color]:
	var fallback_colors: Array[Color] = [Color(0.45, 0.28, 0.12, 1.0), Color(0.38, 0.22, 0.09, 1.0), Color(0.52, 0.33, 0.15, 1.0), Color(0.31, 0.18, 0.07, 1.0)] # Keep four usable wood tones while the runtime image is unavailable.
	if wall_source_image == null:
		return fallback_colors                                                                     # Fall back only while the runtime source image is unavailable.
	for entry in last_wall_entries:
		if not _entry_matches_physical_edge(entry, edge_key):
			continue                                                                                 # Sample only the exact physical wall face that received this impact.
		var world_a: Vector2 = entry.get("world_a", Vector2.ZERO)
		var world_b: Vector2 = entry.get("world_b", Vector2.ZERO)
		var edge_vector := world_b - world_a
		if edge_vector.length_squared() <= 0.000001:
			break                                                                                    # Do not divide by a malformed zero-length edge.
		var u := clampf((hit_position - world_a).dot(edge_vector) / edge_vector.length_squared(), 0.0, 1.0) # Convert the actual contact point into the wall texture's left-to-right coordinate.
		var texture_x := clampi(roundi(u * float(wall_source_image.get_width() - 1)), 0, wall_source_image.get_width() - 1)
		var texture_y := clampi(roundi(float(wall_source_image.get_height() - 1) * 0.58), 0, wall_source_image.get_height() - 1) # Sample the stable mid-wall bullet-height band; the top-down hit has no independent vertical coordinate.
		var sampled_colors: Array[Color] = []
		for offset in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var sample_x := clampi(texture_x + offset.x, 0, wall_source_image.get_width() - 1)
			var sample_y := clampi(texture_y + offset.y, 0, wall_source_image.get_height() - 1)
			var sampled_color := wall_source_image.get_pixel(sample_x, sample_y)
			sampled_colors.append(sampled_color if sampled_color.a > 0.01 else fallback_colors[sampled_colors.size()]) # Retain all four nearby texel colors, replacing only transparent samples.
		return sampled_colors                                                                     # Let each chunk choose one actual color from the contact patch.
	return fallback_colors                                                                      # Keep four visible wood-color fallbacks if this frame's wall face is not retained.


# _visible_floor_cells: Produces one projected quad per real maze cell using
# the exact same camera origin and yaw basis as _visible_wall_entries.  The
# authored red dots are therefore a diagnostic of this data, not a fragile
# requirement: cells touching the player or screen boundary remain valid even
# when their corner dots lie offscreen or behind a nearer wall.
func _floor_cell_height(cell: Vector2i) -> float:
	if controller.outdoor_town and not _can_use_gpu_plane_renderer() and controller.town_storefront_at(cell) != null:
		return controller.STOREFRONT_STYLE.porch_height
	return 0.0


func _visible_floor_cells() -> Array[Dictionary]:
	if controller == null:
		return []
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var camera_origin := _runtime_camera_origin(forward, right)
	var result: Array[Dictionary] = []
	for y in range(int(controller.MAP_HEIGHT)):
		for x in range(int(controller.MAP_WIDTH)):
			var cell := Vector2i(x, y)
			var floor_height := _floor_cell_height(cell)
			var world_corners := [
				Vector2(cell.x, cell.y),
				Vector2(cell.x + 1, cell.y),
				Vector2(cell.x + 1, cell.y + 1),
				Vector2(cell.x, cell.y + 1),
			]
			var local_corners: Array[Vector2] = []
			var quad := PackedVector2Array()
			var nearest_depth := INF
			var farthest_depth := -INF
			for corner in world_corners:
				var local := _to_view(corner, camera_origin, forward, right)
				local_corners.append(local)
				nearest_depth = minf(nearest_depth, local.y)
				farthest_depth = maxf(farthest_depth, local.y)
				quad.append(_project_view_point(local, floor_height))
			# A cell wholly behind the level camera cannot contribute.  Do retain
			# cells that cross the near plane: their visible part is reconstructed
			# analytically in _rasterize_floor_cell instead of being dropped because
			# two authored dots are outside the frame.
			if farthest_depth <= 0.0 or nearest_depth >= _max_view_depth():
				continue
			var bounds := _quad_bounds(quad)
			if not bounds.intersects(Rect2(Vector2.ZERO, VIEW_SIZE)):
				continue
			result.append({
				"cell": cell,
				"quad": quad,
				"origin": camera_origin,
				"forward": forward,
				"right": right,
				"depth": clampf((maxf(nearest_depth, NEAR_CLIP) + maxf(farthest_depth, NEAR_CLIP)) * 0.5, NEAR_CLIP, _max_view_depth()),
			})
	# Far-to-near retains predictable ownership at shared cell borders.
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) > float(b["depth"]))
	return result


# _assign_overlapping_wall_draw_layers: Preserve the established camera-facing
# cell layer for every wall/actor relationship.  The only exception is a pair
# of wall faces whose projected quads overlap while their cell layers reverse
# their far-to-near face order; move only the farther wall backward.  This can
# never put that wall in front of an actor in its own camera-facing cell.
func _assign_overlapping_wall_draw_layers(entries: Array[Dictionary]) -> void:
	for index in range(entries.size()):
		var entry: Dictionary = entries[index]
		entry["quad_bounds"] = _quad_bounds(entry.get("quad", PackedVector2Array()))
		var cell_depth: float = float(entry.get("cell_draw_depth", entry.get("depth", 0.0)))
		entry["wall_draw_layer"] = int(controller._character_layer_for_view_depth(cell_depth)) + 1 if controller != null else index
	for nearer_index in range(1, entries.size()):
		var nearer: Dictionary = entries[nearer_index]
		var nearer_quad: PackedVector2Array = nearer.get("quad", PackedVector2Array())
		if nearer_quad.size() != 4:
			continue
		var nearer_layer: int = nearer["wall_draw_layer"]
		var nearer_bounds := _quad_bounds(nearer_quad)
		for farther_index in range(nearer_index):
			var farther: Dictionary = entries[farther_index]
			if int(farther["wall_draw_layer"]) <= nearer_layer:
				continue
			var farther_quad: PackedVector2Array = farther["quad"]
			if farther_quad.size() == 4 and nearer_bounds.intersects(farther["quad_bounds"]) and _wall_quads_overlap(farther_quad, nearer_quad):
				farther["wall_draw_layer"] = nearer_layer


# _apply_local_player_fan_draw_layers: Use the same solid, animated-silhouette
# fan that selects local cutaways to resolve the local player against every
# wall. A wall with no contact span cannot cover the body, so it belongs below
# the player; a contacting wall owns the camera-to-body ray and belongs above.
# This deliberately consumes the continuous segment-vs-triangle result, not a
# collection of sample rays or a wall/actor centre-depth shortcut.
func _apply_local_player_fan_draw_layers(entries: Array[Dictionary]) -> void:
	if controller == null or not bool(controller.get("continuous_third_person_camera")):
		return
	if not controller.has_method("_current_player_world_position") or not controller.has_method("_world_actor_draw_layer"):
		return
	var player_world: Vector2 = controller.call("_current_player_world_position")
	var player_layer: int = int(controller.call("_world_actor_draw_layer", player_world))
	for entry in entries:
		var wall_layer: int = int(entry.get("wall_draw_layer", 0))
		if bool(entry.get("local_player_fan_contact", false)):
			entry["wall_draw_layer"] = max(wall_layer, player_layer + 1)
		else:
			# Leave a layer for a town prop between the player and this background wall.
			var background_gap := 2 if controller.outdoor_town else 1
			entry["wall_draw_layer"] = min(wall_layer, player_layer - background_gap)


# A ray from the street meets porch timber before crossing its facade plane.
# The far-to-near centre sort can reverse that order on a strongly oblique
# view. Keep the glass, its reflection, and the casing together behind it.
func _order_town_porch_against_facade(entries: Array[Dictionary], origin: Vector2) -> void:
	var frontages: Dictionary = {}
	for entry in entries:
		var variant: Dictionary = entry["variant"]
		if variant.is_empty() or (variant["role"] != 1 and variant["role"] != 6 and variant["role"] != 10):
			continue
		var building: TownBuildingStyle = variant["style"]
		if not is_equal_approx(Vector2(entry["world_a"]).y, building.frontage()) or not is_equal_approx(Vector2(entry["world_b"]).y, building.frontage()):
			continue
		if not frontages.has(building):
			frontages[building] = []
		frontages[building].append(entry)
	for timber in entries:
		if timber["timber_batch"].is_empty():
			continue
		var building: TownBuildingStyle = timber["variant"]["style"]
		if (origin.y - building.frontage()) * building.direction() <= 0.0 or not frontages.has(building):
			continue
		var bounds: Rect2 = timber["quad_bounds"]
		for wall: Dictionary in frontages[building]:
			if bounds.intersects(wall["quad_bounds"]):
				wall["wall_draw_layer"] = mini(wall["wall_draw_layer"], timber["wall_draw_layer"] - 1)


# A door hinged on the shell cannot cross a shell face within its swing.
# Within the projected overlap, the wall is in front exactly when its plane
# separates the camera from the leaf. Keep the wall's own apertures and
# cutaway coverage by compositing the original carriers in that order.
func _order_gable_doors_against_shell(entries: Array[Dictionary], origin: Vector2) -> void:
	var leaves: Array[Dictionary] = []
	for entry in entries:
		if entry["storefront_open_leaf"] and entry["gable_door_building"] != null:
			leaves.append(entry)
	for leaf in leaves:
		var building: TownBuildingStyle = leaf["gable_door_building"]
		var center: Vector2 = (leaf["world_a"] + leaf["world_b"]) * 0.5
		var bounds: Rect2 = leaf["quad_bounds"]
		var count := entries.size()
		var leaf_index := entries.find(leaf)
		# Canvas orders by layer first, then by carrier submission order.
		var leaf_order := int(leaf["wall_draw_layer"]) * count + leaf_index
		var foreground_index := -1
		var foreground_order := leaf_order
		var background_index := -1
		var background_order := leaf_order
		var foreground_limit := 4096
		var background_limit := -4096
		for index in count:
			var wall := entries[index]
			var variant: Dictionary = wall["variant"]
			if variant.get("style") != building or variant.get("role") not in [1, 2, 3]:
				continue
			if not bounds.intersects(wall["quad_bounds"]) or not _wall_quads_overlap(leaf["quad"], wall["quad"]):
				continue
			var wall_start: Vector2 = wall["world_a"]
			var span: Vector2 = wall["world_b"] - wall_start
			var leaf_side := span.cross(center - wall_start)
			var camera_side := span.cross(origin - wall_start)
			if is_zero_approx(leaf_side) or is_zero_approx(camera_side):
				continue
			var wall_layer: int = wall["wall_draw_layer"]
			var order := wall_layer * count + index
			if leaf_side * camera_side < 0.0:
				foreground_limit = mini(foreground_limit, wall_layer - 2)
				if order < foreground_order:
					foreground_index = index
					foreground_order = order
			else:
				background_limit = maxi(background_limit, wall_layer + 2)
				if order > background_order:
					background_index = index
					background_order = order
		# Reserve a layer for world props between the leaf and the shell.
		# If there is no room, retain the wall-to-wall submission-order fallback.
		if background_limit <= foreground_limit:
			leaf["wall_draw_layer"] = clampi(leaf["wall_draw_layer"], background_limit, foreground_limit)
			continue
		var anchor := foreground_index if foreground_index >= 0 else background_index
		if anchor < 0:
			continue
		leaf["wall_draw_layer"] = entries[anchor]["wall_draw_layer"]
		entries.remove_at(leaf_index)
		var insertion := anchor - int(leaf_index < anchor) + int(foreground_index < 0)
		entries.insert(insertion, leaf)


func _project_town_timber_bounds(lower: Vector3, upper: Vector3, origin: Vector2, forward: Vector2, right: Vector2) -> PackedVector2Array:
	var minimum := Vector2.INF
	var maximum := -Vector2.INF
	for x: float in [lower.x, upper.x]:
		for y: float in [lower.y, upper.y]:
			var local := _to_view(Vector2(x, y), origin, forward, right)
			var top := _project_view_point(local, upper.z)
			var bottom := _project_view_point(local, lower.z)
			minimum = minimum.min(top)
			maximum = maximum.max(bottom)
	return PackedVector2Array([minimum, Vector2(maximum.x, minimum.y), maximum, Vector2(minimum.x, maximum.y)])


func _wall_quads_overlap(first: PackedVector2Array, second: PackedVector2Array) -> bool:
	return not Geometry2D.intersect_polygons(first, second).is_empty()


func _quad_bounds(quad: PackedVector2Array) -> Rect2:
	if quad.is_empty():
		return Rect2()
	var minimum := quad[0]
	var maximum := quad[0]
	for point in quad:
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	return Rect2(minimum, maximum - minimum)


# _rebuild_runtime_floor_surfaces: Rasterizes the independent floor texture
# below the wall pass.  Its inverse mapping is the floor-plane form of the
# same homography used for a four-corner floor quad: screen pixels are returned
# to the world plane, then sampled from the owning cell's complete texture.
func _rebuild_runtime_floor_surfaces(entries: Array[Dictionary]) -> int:
	if floor_render_image == null or floor_render_texture == null or floor_source_image == null:
		return 0
	if _can_use_gpu_plane_renderer() and floor_source_texture != null:
		var gpu_started_us := Time.get_ticks_usec()
		var gpu_count := _rebuild_gpu_floor_surfaces(entries)
		profile_floor_raster_us = Time.get_ticks_usec() - gpu_started_us
		return gpu_count
	_set_gpu_floor_sprites_visible(false)
	floor_art_sprite.visible = true
	var raster_started_us := Time.get_ticks_usec()
	floor_render_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for entry in entries:
		_rasterize_floor_cell(entry)
	profile_floor_raster_us = Time.get_ticks_usec() - raster_started_us
	var upload_started_us := Time.get_ticks_usec()
	floor_render_texture.update(floor_render_image)
	profile_upload_us += Time.get_ticks_usec() - upload_started_us
	return entries.size()


# _set_gpu_floor_sprites_visible: Retains allocated GPU plane materials while
# the CPU fallback is active for a future diagnostic comparison.
func _set_gpu_floor_sprites_visible(visible: bool) -> void:
	for sprite in gpu_floor_sprites:
		if is_instance_valid(sprite):
			sprite.visible = visible


# _apply_semantic_plane_ewa_tuning: Updates already-rendered plane materials
# so Inspector edits take effect immediately, even before the next camera pose.
func _apply_semantic_plane_ewa_tuning() -> void:
	for material in gpu_floor_materials:
		_apply_semantic_plane_ewa_tuning_to_material(material)
	for material in gpu_ceiling_materials:
		_apply_semantic_plane_ewa_tuning_to_material(material)
	for index in range(1, storefront_planes.size(), 3):
		_apply_semantic_floor_ewa_tuning_to_material(storefront_planes[index].material as ShaderMaterial)


func _apply_semantic_plane_ewa_tuning_to_material(material: ShaderMaterial) -> void:
	if material == null:
		return
	_apply_semantic_floor_ewa_tuning_to_material(material)
	material.set_shader_parameter("semantic_ceiling_ewa_min_major_footprint", semantic_ceiling_ewa_min_major_footprint)
	material.set_shader_parameter("semantic_ceiling_ewa_min_anisotropy", semantic_ceiling_ewa_min_anisotropy)
	material.set_shader_parameter("semantic_ceiling_ewa_flat_start_footprint", semantic_ceiling_ewa_flat_start_footprint)
	material.set_shader_parameter("semantic_ceiling_ewa_flat_end_footprint", maxf(semantic_ceiling_ewa_flat_end_footprint, semantic_ceiling_ewa_flat_start_footprint + 0.01))


func _apply_semantic_floor_ewa_tuning_to_material(material: ShaderMaterial) -> void:
	material.set_shader_parameter("use_semantic_plane_anisotropic_filter", semantic_plane_ewa_filter_enabled)
	material.set_shader_parameter("semantic_floor_ewa_min_major_footprint", semantic_floor_ewa_min_major_footprint)
	material.set_shader_parameter("semantic_floor_ewa_min_anisotropy", semantic_floor_ewa_min_anisotropy)
	material.set_shader_parameter("semantic_floor_ewa_flat_start_footprint", semantic_floor_ewa_flat_start_footprint)
	material.set_shader_parameter("semantic_floor_ewa_flat_end_footprint", maxf(semantic_floor_ewa_flat_end_footprint, semantic_floor_ewa_flat_start_footprint + 0.01))
	material.set_shader_parameter("semantic_plane_ewa_blend_footprint", semantic_plane_ewa_blend_footprint)
	material.set_shader_parameter("semantic_plane_ewa_blend_anisotropy", semantic_plane_ewa_blend_anisotropy)


# _rebuild_gpu_floor_surfaces: Assigns one live ray-to-plane material per
# visible floor cell; the GPU determines the owning cell from each world ray.
func _rebuild_gpu_floor_surfaces(entries: Array[Dictionary]) -> int:
	while gpu_floor_sprites.size() < entries.size():
		var sprite := Sprite2D.new()
		sprite.name = "GpuProjectedFloor%02d" % gpu_floor_sprites.size()
		sprite.centered = false
		sprite.texture = gpu_wall_dummy_texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var material := ShaderMaterial.new()
		material.shader = gpu_plane_shader
		sprite.material = material
		runtime_floor_layer.add_child(sprite)
		gpu_floor_sprites.append(sprite)
		gpu_floor_materials.append(material)
	var style: Resource = controller.STOREFRONT_STYLE
	var shadow_tuning := Vector2(style.foundation_shadow_reach, style.foundation_shadow_strength)
	for index in range(gpu_floor_sprites.size()):
		var sprite := gpu_floor_sprites[index]
		if not is_instance_valid(sprite):
			continue
		var is_active := index < entries.size()
		sprite.visible = is_active
		if not is_active:
			continue
		var entry := entries[index]
		var material := gpu_floor_materials[index]
		material.set_shader_parameter("canvas_size", VIEW_SIZE)
		var use_gpu_mips := integer_uv_scale_snap_enabled and gpu_floor_mip_texture != null
		material.set_shader_parameter("base_texture", gpu_floor_mip_texture if use_gpu_mips else floor_source_texture)
		material.set_shader_parameter("base_texture_size", Vector2(floor_source_image.get_size()))
		material.set_shader_parameter("layer_texture_size", Vector2(floor_source_image.get_size()))
		material.set_shader_parameter("use_integer_uv_scale_snap", use_gpu_mips)
		material.set_shader_parameter("use_anisotropic_bottom_filter", false)
		material.set_shader_parameter("camera_origin", Vector2(entry["origin"]))
		material.set_shader_parameter("camera_forward", Vector2(entry["forward"]))
		material.set_shader_parameter("camera_right", Vector2(entry["right"]))
		material.set_shader_parameter("cell_world", Vector2(Vector2i(entry["cell"])))
		material.set_shader_parameter("show_town_ground_grid", controller.outdoor_town and controller.show_town_ground_grid)
		material.set_shader_parameter("wall_edge_mask", _cell_wall_edge_mask(Vector2i(entry["cell"]), Vector2(entry["origin"])))
		material.set_shader_parameter("projection_offset", _overscan_projection_offset())
		material.set_shader_parameter("use_depth_light_dither", true)                            # Blend only the authored depth-light boundaries; texture ownership stays exact.
		_set_plane_dither_parameters(material)
		var daylight: bool = controller.outdoor_town and not controller.town_has_roof(Vector2i(entry["cell"]))
		_set_town_lighting(material)
		var ground := daylight
		if controller.outdoor_town:
			ground = ground or controller.town_storefront_at(Vector2i(entry["cell"])) != null
			if not ground:
				for building: TownBuildingStyle in controller.TOWN_BUILDINGS:
					if building.footprint.has_point(Vector2i(entry["cell"])):
						ground = true
						break
		material.set_shader_parameter("use_town_dirt", ground)
		if ground:
			material.set_shader_parameter("town_cast_shadow_length", town_cast_shadow_length)
			material.set_shader_parameter("town_foundation_bounds", town_foundation_bounds)
			material.set_shader_parameter("town_foundation_count", town_foundation_count)
			material.set_shader_parameter("storefront_shadow_tuning", shadow_tuning)
			material.set_shader_parameter("town_street_y", controller.TOWN_STREET_Y)
		material.set_shader_parameter("far_depth", _max_view_depth())
		material.set_shader_parameter("use_semantic_floor_material", semantic_floor_material_enabled and active_floor_texture_label == "WoodFloor2")
		material.set_shader_parameter("use_semantic_ceiling_material", false)
		_apply_semantic_plane_ewa_tuning_to_material(material)
		material.set_shader_parameter("semantic_plane_contrast_full_depth", semantic_plane_contrast_full_depth)
		material.set_shader_parameter("semantic_plane_contrast_flat_depth", maxf(semantic_plane_contrast_flat_depth, semantic_plane_contrast_full_depth + 0.01))
		material.set_shader_parameter("use_layers", false)
		material.set_shader_parameter("plane_height_delta", VIRTUAL_CAMERA_HEIGHT - _floor_cell_height(Vector2i(entry["cell"])))
	floor_art_sprite.visible = false
	return entries.size()


func _rasterize_floor_cell(entry: Dictionary) -> void:
	var quad: PackedVector2Array = entry["quad"]
	if quad.size() != 4:
		return
	var bounds := _quad_bounds(quad)
	var min_x := clampi(floori(bounds.position.x) - FLOOR_EDGE_OVERDRAW_PIXELS, 0, int(VIEW_SIZE.x) - 1)
	var min_y := clampi(floori(bounds.position.y) - FLOOR_EDGE_OVERDRAW_PIXELS, 0, int(VIEW_SIZE.y) - 1)
	var max_x := clampi(ceili(bounds.end.x) + FLOOR_EDGE_OVERDRAW_PIXELS, 0, int(VIEW_SIZE.x) - 1)
	var max_y := clampi(ceili(bounds.end.y) + FLOOR_EDGE_OVERDRAW_PIXELS, 0, int(VIEW_SIZE.y) - 1)
	var cell: Vector2i = entry["cell"]
	var origin: Vector2 = entry["origin"]
	var forward: Vector2 = entry["forward"]
	var right: Vector2 = entry["right"]
	for y in range(min_y, max_y + 1):
		var projection_offset := _overscan_projection_offset()
		var vertical_screen_delta := float(y) - HORIZON_Y - projection_offset.y
		if vertical_screen_delta <= 0.0001:
			continue
		var depth := (VIRTUAL_CAMERA_HEIGHT - _floor_cell_height(cell)) * FOCAL_LENGTH / vertical_screen_delta
		if depth <= 0.0 or depth > _max_view_depth():
			continue
		for x in range(min_x, max_x + 1):
			var side := (float(x) - VIEW_SIZE.x * 0.5 - projection_offset.x) * depth / FOCAL_LENGTH
			var world := origin + right * side + forward * depth
			var uv := world - Vector2(cell)
			# Expand ownership by the world-space width of one logical screen pixel.
			# Sampling the clamped edge texel fills fractional shared borders below
			# the GPU wall pass, while the wall itself remains the visible owner.
			var edge_margin := clampf(depth / FOCAL_LENGTH * float(FLOOR_EDGE_OVERDRAW_PIXELS + 1), 0.002, 0.05)
			if uv.x < -edge_margin or uv.x > 1.0 + edge_margin or uv.y < -edge_margin or uv.y > 1.0 + edge_margin:
				continue
			var outdoor_depth := town_outdoor_depth(origin, world, depth)
			var dirt: bool = controller.outdoor_town and not controller.town_has_roof(cell)
			var color := Color(0.74, 0.55, 0.29) if dirt else _sample_image_nearest(floor_source_image, uv.clamp(Vector2.ZERO, Vector2.ONE))
			var light := 1.0 if dirt else _floor_depth_light(depth - outdoor_depth, Vector2(x, y))
			color = Color(color.r * light, color.g * light, color.b * light, color.a)
			floor_render_image.set_pixel(x, y, _daylight_color(color, outdoor_depth))


# _floor_depth_light: Retains the authored depth-light palette while replacing each hard horizontal boundary with a 2x2 ordered dither.
func _floor_depth_light(depth: float, pixel: Vector2) -> float:
	var thresholds := [1.35, 2.5, 3.8, 4.8, 5.2]                                              # Preserve the existing floor-light distance breaks.
	var near_lights := [1.0, 0.78, 0.56, 0.36, 0.22]                                          # Keep every original brighter-side level.
	var far_lights := [0.78, 0.56, 0.36, 0.22, 0.10]                                          # Keep every original darker-side level.
	var depth_per_pixel := maxf(depth * depth / (VIRTUAL_CAMERA_HEIGHT * FOCAL_LENGTH), 0.0001) # Convert a logical screen-pixel width into local depth units.
	var near_weight := 1.0 - clampf(inverse_lerp(1.35, 5.2, depth), 0.0, 1.0)                  # Give the visually stronger near bands more room than the already-readable distant ones.
	var half_band := depth_per_pixel * lerpf(FLOOR_LIGHT_DITHER_FAR_HALF_WIDTH_PIXELS, FLOOR_LIGHT_DITHER_NEAR_HALF_WIDTH_PIXELS, near_weight) # Spread near Bayer transitions across six pixels and far transitions across two.
	for index in range(thresholds.size()):
		var threshold := float(thresholds[index])                                                 # Read one authored brightness boundary.
		if depth < threshold - half_band:
			return float(near_lights[index])                                                        # Stay fully bright before this boundary.
		if depth <= threshold + half_band:
			var coverage := clampf((depth - (threshold - half_band)) / (half_band * 2.0), 0.0, 1.0) # Progress through the perspective-adjusted transition strip.
			return _floor_depth_dithered_light(float(near_lights[index]), float(far_lights[index]), coverage, pixel) # Bayer-select only between neighboring gradient steps, never the full bright/dark jump.
	return 0.10                                                                                 # Preserve the original farthest-depth light.


# _floor_depth_bayer2_threshold: The stable ordered pattern used only at floor-light boundaries.
func _floor_depth_bayer2_threshold(pixel: Vector2) -> float:
	var x := posmod(floori(pixel.x), 2)                                                        # Repeat horizontally on the logical floor pixel grid.
	var y := posmod(floori(pixel.y), 2)                                                        # Repeat vertically on the logical floor pixel grid.
	return (float(2 * x + 3 * y - 4 * x * y) + 0.5) / 4.0                                     # Standard 2x2 Bayer thresholds: 0.125, 0.625, 0.875, 0.375.


# _floor_depth_dithered_light: Quantizes a gradual light fade into small ordered-dithered steps instead of checkerboarding the complete brightness jump.
func _floor_depth_dithered_light(near_light: float, far_light: float, coverage: float, pixel: Vector2) -> float:
	var scaled_step := coverage * float(FLOOR_LIGHT_DITHER_STEPS)                              # Divide the original light change into subtle intermediate values.
	var lower_step := clampi(floori(scaled_step), 0, FLOOR_LIGHT_DITHER_STEPS)                 # Keep the stable lower quantized brightness level.
	var upper_step := mini(lower_step + 1, FLOOR_LIGHT_DITHER_STEPS)                           # Compare it only with the immediately darker neighboring level.
	var fraction := scaled_step - float(lower_step)                                            # Read progress between those two neighbors.
	var selected_step := upper_step if fraction >= _floor_depth_bayer2_threshold(pixel) else lower_step # Use Bayer coverage for this small adjacent-level choice.
	return lerpf(near_light, far_light, float(selected_step) / float(FLOOR_LIGHT_DITHER_STEPS)) # Preserve the existing endpoint lights while making the route between them gradual.


# _visible_ceiling_cells: Ceiling cells share the grid x/y footprint of their
# floor partners but use WALL_HEIGHT in the same two-point projection.  This is
# why a ceiling polygon lands on the Blender-derived upper wireframe without
# needing every upper red dot to remain visible.
func _visible_ceiling_cells() -> Array[Dictionary]:
	if controller == null:
		return []
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var camera_origin := _runtime_camera_origin(forward, right)
	var result: Array[Dictionary] = []
	for y in range(int(controller.MAP_HEIGHT)):
		for x in range(int(controller.MAP_WIDTH)):
			var cell := Vector2i(x, y)
			if controller.outdoor_town and not controller.town_has_ceiling(cell):
				continue
			var world_corners := [
				Vector2(cell.x, cell.y),
				Vector2(cell.x + 1, cell.y),
				Vector2(cell.x + 1, cell.y + 1),
				Vector2(cell.x, cell.y + 1),
			]
			var quad := PackedVector2Array()
			var nearest_depth := INF
			var farthest_depth := -INF
			for corner in world_corners:
				var local := _to_view(corner, camera_origin, forward, right)
				nearest_depth = minf(nearest_depth, local.y)
				farthest_depth = maxf(farthest_depth, local.y)
				quad.append(_project_view_point(local, WALL_HEIGHT))
			if farthest_depth <= 0.0 or nearest_depth >= _max_view_depth():
				continue
			if not _quad_bounds(quad).intersects(Rect2(Vector2.ZERO, VIEW_SIZE)):
				continue
			result.append({
				"cell": cell,
				"quad": quad,
				"origin": camera_origin,
				"forward": forward,
				"right": right,
				"depth": clampf((maxf(nearest_depth, NEAR_CLIP) + maxf(farthest_depth, NEAR_CLIP)) * 0.5, NEAR_CLIP, _max_view_depth()),
			})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) > float(b["depth"]))
	return result


# _rebuild_runtime_ceiling_surfaces: Reconstructs an upper horizontal plane at
# native resolution.  Wall/floor ordering is explicit: background Ã¢â€ â€™ floor Ã¢â€ â€™
# ceiling Ã¢â€ â€™ vertical walls Ã¢â€ â€™ player/debug.
func _rebuild_runtime_ceiling_surfaces(entries: Array[Dictionary]) -> int:
	if ceiling_render_image == null or ceiling_render_texture == null or ceiling_layer1_image == null:
		return 0
	if _can_use_gpu_plane_renderer() and ceiling_layer1_texture != null:
		var gpu_started_us := Time.get_ticks_usec()
		var gpu_count := _rebuild_gpu_ceiling_surfaces(entries)
		profile_ceiling_raster_us = Time.get_ticks_usec() - gpu_started_us
		return gpu_count
	_set_gpu_ceiling_sprites_visible(false)
	ceiling_art_sprite.visible = true
	var raster_started_us := Time.get_ticks_usec()
	ceiling_render_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for entry in entries:
		_rasterize_ceiling_cell(entry)
	profile_ceiling_raster_us = Time.get_ticks_usec() - raster_started_us
	var upload_started_us := Time.get_ticks_usec()
	ceiling_render_texture.update(ceiling_render_image)
	profile_upload_us += Time.get_ticks_usec() - upload_started_us
	return entries.size()


# _set_gpu_ceiling_sprites_visible: Keeps GPU resources reusable whenever the
# CPU fallback is selected instead of freeing/recreating view surfaces.
func _set_gpu_ceiling_sprites_visible(visible: bool) -> void:
	for sprite in gpu_ceiling_sprites:
		if is_instance_valid(sprite):
			sprite.visible = visible


# _rebuild_gpu_ceiling_surfaces: Mirrors the floor ray-to-plane pass while
# preserving the authored two-layer ceiling parallax in each cell material.
func _rebuild_gpu_ceiling_surfaces(entries: Array[Dictionary]) -> int:
	while gpu_ceiling_sprites.size() < entries.size():
		var sprite := Sprite2D.new()
		sprite.name = "GpuProjectedCeiling%02d" % gpu_ceiling_sprites.size()
		sprite.centered = false
		sprite.texture = gpu_wall_dummy_texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var material := ShaderMaterial.new()
		material.shader = gpu_plane_shader
		sprite.material = material
		runtime_ceiling_layer.add_child(sprite)
		gpu_ceiling_sprites.append(sprite)
		gpu_ceiling_materials.append(material)
	for index in range(gpu_ceiling_sprites.size()):
		var sprite := gpu_ceiling_sprites[index]
		if not is_instance_valid(sprite):
			continue
		var is_active := index < entries.size()
		sprite.visible = is_active
		if not is_active:
			continue
		var entry := entries[index]
		var layer_offset := _ceiling_parallax_uv_offset(Vector2i(entry["cell"]), Vector2(entry["origin"]), Vector2(entry["forward"]), Vector2(entry["right"]))
		var layer1_weight := (ceiling_layer_movement_balance - 1.0) * 0.5
		var layer2_weight := (ceiling_layer_movement_balance + 1.0) * 0.5
		var material := gpu_ceiling_materials[index]
		material.set_shader_parameter("canvas_size", VIEW_SIZE)
		var use_gpu_mips := integer_uv_scale_snap_enabled and gpu_ceiling_layer1_mip_texture != null
		material.set_shader_parameter("base_texture", gpu_ceiling_layer1_mip_texture if use_gpu_mips else ceiling_layer1_texture)
		material.set_shader_parameter("base_texture_size", Vector2(ceiling_layer1_image.get_size()))
		material.set_shader_parameter("layer_texture_size", Vector2(ceiling_layer1_image.get_size()))
		material.set_shader_parameter("use_integer_uv_scale_snap", use_gpu_mips)
		material.set_shader_parameter("use_anisotropic_bottom_filter", use_gpu_mips)
		material.set_shader_parameter("camera_origin", Vector2(entry["origin"]))
		material.set_shader_parameter("camera_forward", Vector2(entry["forward"]))
		material.set_shader_parameter("camera_right", Vector2(entry["right"]))
		material.set_shader_parameter("cell_world", Vector2(Vector2i(entry["cell"])))
		material.set_shader_parameter("wall_edge_mask", _cell_wall_edge_mask(Vector2i(entry["cell"]), Vector2(entry["origin"])))
		material.set_shader_parameter("projection_offset", _overscan_projection_offset())
		material.set_shader_parameter("layer1_texture", gpu_ceiling_layer1_mip_texture if use_gpu_mips else ceiling_layer1_texture)
		material.set_shader_parameter("layer2_texture", gpu_ceiling_layer2_mip_texture if use_gpu_mips and gpu_ceiling_layer2_mip_texture != null else (ceiling_layer2_texture if ceiling_layer2_texture != null else ceiling_layer1_texture))
		material.set_shader_parameter("use_layers", ceiling_parallax_enabled and ceiling_layer2_texture != null)
		material.set_shader_parameter("use_depth_light_dither", true)                            # Use the same ordered transition as the floor so ceiling brightness bands do not form hard lines.
		_set_plane_dither_parameters(material)
		material.set_shader_parameter("use_semantic_floor_material", false)
		material.set_shader_parameter("use_semantic_ceiling_material", semantic_ceiling_material_enabled)
		_apply_semantic_plane_ewa_tuning_to_material(material)
		material.set_shader_parameter("semantic_plane_contrast_full_depth", semantic_plane_contrast_full_depth)
		material.set_shader_parameter("semantic_plane_contrast_flat_depth", maxf(semantic_plane_contrast_flat_depth, semantic_plane_contrast_full_depth + 0.01))
		material.set_shader_parameter("layer1_offset", layer_offset * layer1_weight)
		material.set_shader_parameter("layer2_offset", layer_offset * layer2_weight)
		material.set_shader_parameter("far_depth", _max_view_depth())
		_set_town_lighting(material)
		material.set_shader_parameter("plane_height_delta", VIRTUAL_CAMERA_HEIGHT - WALL_HEIGHT)
	ceiling_art_sprite.visible = false
	return entries.size()


func _rasterize_ceiling_cell(entry: Dictionary) -> void:
	var quad: PackedVector2Array = entry["quad"]
	if quad.size() != 4:
		return
	var bounds := _quad_bounds(quad)
	var min_x := clampi(floori(bounds.position.x), 0, int(VIEW_SIZE.x) - 1)
	var min_y := clampi(floori(bounds.position.y), 0, int(VIEW_SIZE.y) - 1)
	var max_x := clampi(ceili(bounds.end.x), 0, int(VIEW_SIZE.x) - 1)
	var max_y := clampi(ceili(bounds.end.y), 0, int(VIEW_SIZE.y) - 1)
	var cell: Vector2i = entry["cell"]
	var origin: Vector2 = entry["origin"]
	var forward: Vector2 = entry["forward"]
	var right: Vector2 = entry["right"]
	var layer_offset := _ceiling_parallax_uv_offset(cell, origin, forward, right)
	var layer1_weight := (ceiling_layer_movement_balance - 1.0) * 0.5
	var layer2_weight := (ceiling_layer_movement_balance + 1.0) * 0.5
	var height_delta := VIRTUAL_CAMERA_HEIGHT - WALL_HEIGHT
	for y in range(min_y, max_y + 1):
		var projection_offset := _overscan_projection_offset()
		var vertical_screen_delta := float(y) - HORIZON_Y - projection_offset.y
		if absf(vertical_screen_delta) <= 0.0001:
			continue
		var depth := height_delta * FOCAL_LENGTH / vertical_screen_delta
		if depth <= 0.0 or depth > _max_view_depth():
			continue
		for x in range(min_x, max_x + 1):
			var side := (float(x) - VIEW_SIZE.x * 0.5 - projection_offset.x) * depth / FOCAL_LENGTH
			var world := origin + right * side + forward * depth
			var uv := world - Vector2(cell)
			if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
				continue
			var color := _sample_ceiling_layers(uv, layer_offset, layer1_weight, layer2_weight)
			if color.a <= 0.0:
				continue
			var outdoor_depth := town_outdoor_depth(origin, world, depth)
			var light := _depth_light(depth - outdoor_depth)
			color = Color(color.r * light, color.g * light, color.b * light, color.a)
			ceiling_render_image.set_pixel(x, y, _daylight_color(color, outdoor_depth))


func _sample_ceiling_layers(uv: Vector2, layer_offset: Vector2, layer1_weight: float, layer2_weight: float) -> Color:
	if ceiling_layer1_image == null:
		return Color.TRANSPARENT
	if not ceiling_parallax_enabled or ceiling_layer2_image == null:
		return _sample_image_nearest(ceiling_layer1_image, uv)
	var bottom_uv := (uv + layer_offset * layer1_weight).clamp(Vector2.ZERO, Vector2.ONE)
	var top_uv := (uv + layer_offset * layer2_weight).clamp(Vector2.ZERO, Vector2.ONE)
	var bottom := _sample_image_nearest(ceiling_layer1_image, bottom_uv)
	var top := _sample_image_nearest(ceiling_layer2_image, top_uv)
	return _alpha_over(bottom, top)


# _ceiling_parallax_uv_offset: On a horizontal plane the meaningful obliqueness
# is the direction from the camera's floor footprint toward this cell.  The
# side and forward responses are independently exposed in the O panel.
func _ceiling_parallax_uv_offset(cell: Vector2i, origin: Vector2, forward: Vector2, right: Vector2) -> Vector2:
	if ceiling_layer1_image == null:
		return Vector2.ZERO
	var center_local := _to_view(Vector2(cell) + Vector2(0.5, 0.5), origin, forward, right)
	var view_distance := maxf(center_local.length(), NEAR_CLIP)
	return Vector2(
		center_local.x / view_distance * ceiling_parallax_side_multiplier * ceiling_parallax_max_texels / float(ceiling_layer1_image.get_width()),
		center_local.y / view_distance * ceiling_parallax_depth_multiplier * ceiling_parallax_max_texels / float(ceiling_layer1_image.get_height())
	)

func _rasterize_wall_entry(entry: Dictionary) -> void:
	var quad: PackedVector2Array = entry["quad"]
	if quad.size() != 4:
		return
	var inverse := _inverse_homography(quad[0], quad[1], quad[2], quad[3])
	if inverse.size() != 3:
		return
	var min_x := int(VIEW_SIZE.x) - 1
	var min_y := int(VIEW_SIZE.y) - 1
	var max_x := 0
	var max_y := 0
	for point in quad:
		min_x = mini(min_x, floori(point.x))
		min_y = mini(min_y, floori(point.y))
		max_x = maxi(max_x, ceili(point.x))
		max_y = maxi(max_y, ceili(point.y))
	min_x = clampi(min_x, 0, int(VIEW_SIZE.x) - 1)
	min_y = clampi(min_y, 0, int(VIEW_SIZE.y) - 1)
	max_x = clampi(max_x, 0, int(VIEW_SIZE.x) - 1)
	max_y = clampi(max_y, 0, int(VIEW_SIZE.y) - 1)
	var row0: Vector3 = inverse[0]
	var row1: Vector3 = inverse[1]
	var row2: Vector3 = inverse[2]
	var depths: Vector2 = entry["depths"]
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var uv := _inverse_homography_uv(row0, row1, row2, Vector2(x, y))
			if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
				continue
			var color := _sample_projected_wall(entry, row0, row1, row2, Vector2(x, y), uv)
			if color.a <= 0.0:
				continue
			var depth := lerpf(depths.x, depths.y, uv.x)
			var world := Vector2(entry["world_a"]).lerp(Vector2(entry["world_b"]), uv.x)
			var outdoor_depth := town_outdoor_depth(Vector2(entry["camera_origin"]), world, depth)
			var exterior: bool = controller.outdoor_town and not controller.town_has_roof(Vector2i(entry["facing_cell"]))
			var light := 1.0 if exterior else _floor_depth_light(depth - outdoor_depth, Vector2(x, y))
			color = _daylight_color(Color(color.r * light, color.g * light, color.b * light, color.a), outdoor_depth)
			color.a *= float(entry.get("camera_cutaway_opacity", 1.0))
			if bool(entry.get("camera_cutaway_fade", false)):
				var coverage := _camera_cutaway_pixel_coverage(entry, uv)
				color.a *= 1.0 if coverage >= _camera_cutaway_bayer2_threshold(Vector2(x, y)) else 0.0
			wall_render_image.set_pixel(x, y, _alpha_over(wall_render_image.get_pixel(x, y), color))


# _camera_cutaway_pixel_opacity: CPU counterpart to the GPU contact mask.
# A wall is invisible around the camera-fan contact, then restores smoothly
# over the configured visible-PNG-width band across connected wall faces.
func _camera_cutaway_pixel_coverage(entry: Dictionary, source_uv: Vector2) -> float:
	if not bool(entry.get("camera_cutaway_fade", false)):
		return 1.0
	var world_a := Vector2(entry.get("world_a", Vector2.ZERO))
	var world_b := Vector2(entry.get("world_b", Vector2.ZERO))
	var contact_a := Vector2(entry.get("camera_cutaway_contact_a", Vector2.ZERO))
	var contact_b := Vector2(entry.get("camera_cutaway_contact_b", contact_a))
	var inner_radius := float(entry.get("camera_cutaway_inner_radius", 0.0))
	var fade_width := maxf(float(entry.get("camera_cutaway_fade_width", 0.01)), 0.0001)
	return smoothstep(inner_radius, inner_radius + fade_width, sqrt(_point_to_segment_distance_squared(world_a.lerp(world_b, source_uv.x), contact_a, contact_b)))


func _camera_cutaway_bayer2_threshold(pixel: Vector2) -> float:
	var x := posmod(floori(pixel.x), 2)
	var y := posmod(floori(pixel.y), 2)
	return (float(2 * x + 3 * y - 4 * x * y) + 0.5) / 4.0


# _inverse_homography_uv: Evaluates the inverse projective map at a screen
# pixel.  Keeping it separate lets the filter inspect neighboring UVs without
# changing any of the quad geometry or visibility code.
func _inverse_homography_uv(row0: Vector3, row1: Vector3, row2: Vector3, pixel: Vector2) -> Vector2:
	var denominator := row2.x * pixel.x + row2.y * pixel.y + row2.z
	if absf(denominator) < 0.00001:
		return Vector2(-1.0, -1.0)
	return Vector2(
		(row0.x * pixel.x + row0.y * pixel.y + row0.z) / denominator,
		(row1.x * pixel.x + row1.y * pixel.y + row1.z) / denominator
	)


# _sample_projected_wall: Projects two authored surfaces independently.  The
# visible base is Layer 1; transparent Layer 2 is then alpha-composited over
# it.  Their relative UV shift is driven solely by view obliqueness, not a
# height field, so an artist can control relief directly in the two bitmaps.
func _sample_projected_wall(entry: Dictionary, row0: Vector3, row1: Vector3, row2: Vector3, pixel: Vector2, uv: Vector2) -> Color:
	if bool(entry.get("lintel", false)):
		return Color(0.34, 0.23, 0.14) if uv.y <= 0.17 else Color.TRANSPARENT
	if controller.outdoor_town and _is_exterior_wall_entry(entry):
		# The CPU diagnostic projects the same two rails on a flat face.
		var height := (1.0 - uv.y) * WALL_HEIGHT
		var heights := _town_fence_heights()
		var near_post: bool = minf(uv.x, 1.0 - uv.x) <= controller.STOREFRONT_STYLE.fence_post_half_width
		var rail_index := floori((height - heights.x) / heights.y)
		var rail_top := heights.x + heights.y * rail_index + heights.z
		var rail := rail_index >= 0 and rail_index < 2 and height <= rail_top
		return Color(0.32, 0.235, 0.153) if (near_post and height <= heights.w) or rail else Color.TRANSPARENT
	if wall_parallax_enabled and wall_layer1_image != null and wall_layer2_image != null:
		var view_offset := _layer_parallax_uv_offset(entry)
		# -1 = Layer 1 moves and Layer 2 stays; 0 = equal/opposite; +1 = Layer
		# 1 stays and Layer 2 moves.  This makes the requested movement sharing a
		# single continuous control rather than an all-or-nothing inversion.
		var layer1_weight := (layer_movement_balance - 1.0) * 0.5
		var layer2_weight := (layer_movement_balance + 1.0) * 0.5
		var bottom := _sample_projected_image(wall_layer1_image, wall_layer1_mip_images, row0, row1, row2, pixel, uv + view_offset * layer1_weight, layer_uv_edge_clamp_enabled)
		var top := _sample_projected_image(wall_layer2_image, wall_layer2_mip_images, row0, row1, row2, pixel, uv + view_offset * layer2_weight, layer_uv_edge_clamp_enabled)
		return _alpha_over(bottom, top)
	return _sample_projected_image(wall_source_image, wall_mip_images, row0, row1, row2, pixel, uv)


func _layer_parallax_uv_offset(entry: Dictionary) -> Vector2:
	var first: Vector2 = entry.get("first_local", Vector2.ZERO)
	var second: Vector2 = entry.get("second_local", Vector2.ZERO)
	var tangent := second - first
	if tangent.length_squared() < 0.00001 or wall_layer1_image == null:
		return Vector2.ZERO
	tangent = tangent.normalized()
	var center := (first + second) * 0.5
	var view_distance := maxf(center.length(), NEAR_CLIP)
	var sideways_view := clampf(-center.dot(tangent) / view_distance, -1.0, 1.0)
	var vertical_view := clampf((VIRTUAL_CAMERA_HEIGHT - WALL_HEIGHT * 0.5) / maxf(center.y, NEAR_CLIP), -0.35, 0.35)
	return Vector2(
		sideways_view * parallax_side_multiplier * parallax_max_texels / float(wall_layer1_image.get_width()),
		vertical_view * parallax_vertical_multiplier * parallax_max_texels / float(wall_layer1_image.get_height())
	)


func _town_fence_heights() -> Vector4:
	return TOWN_FENCE_HEIGHTS + Vector4(0.0, 0.0, controller.STOREFRONT_STYLE.fence_rail_height, 0.0)


# Clockwise ownership gives every perimeter joint exactly one post,
# including the four joints shared by perpendicular fence runs.
func _town_fence_post(a: Vector2, b: Vector2) -> Vector2:
	if is_equal_approx(a.y, b.y):
		return a.min(b) if is_zero_approx(a.y) else a.max(b)
	return a.min(b) if a.x > 0.0 else a.max(b)


func _is_exterior_wall_entry(entry: Dictionary) -> bool:
	var world_a: Vector2 = entry.get("world_a", Vector2.ZERO)
	var world_b: Vector2 = entry.get("world_b", Vector2.ZERO)
	var horizontal := absf(world_a.y - world_b.y) < 0.001
	if horizontal:
		return world_a.y < 0.001 or world_a.y > float(controller.MAP_HEIGHT) - 0.001
	return world_a.x < 0.001 or world_a.x > float(controller.MAP_WIDTH) - 0.001


func _wall_entry_gets_window(entry: Dictionary) -> bool:
	if int(entry.get("storefront_paint", 0)) != 0 or not entry.get("variant", {}).is_empty():
		return false
	if controller.outdoor_town:
		if controller.town_has_roof(Vector2i(entry["facing_cell"])) or _is_exterior_wall_entry(entry):
			return false
		var a := Vector2i(entry["world_a"])
		var b := Vector2i(entry["world_b"])
		return posmod(mini(a.x, b.x) + mini(a.y, b.y), 2) == 0
	if not _is_exterior_wall_entry(entry):
		return false
	# Alternate by the physical segment's map position, rather than a hash: this
	# guarantees one window on every other exterior segment around the building.
	var world_a: Vector2 = entry.get("world_a", Vector2.ZERO)
	var world_b: Vector2 = entry.get("world_b", Vector2.ZERO)
	var horizontal := absf(world_a.y - world_b.y) < 0.001
	var segment_index := floori(minf(world_a.x, world_b.x)) if horizontal else floori(minf(world_a.y, world_b.y))
	# Opposite building sides have inverse phase so adjacent corner facades do
	# not always both start with a window.
	var phase := 0
	if horizontal:
		phase = 0 if world_a.y < 0.001 else 1
	else:
		phase = 1 if world_a.x < 0.001 else 0
	return posmod(segment_index + phase, 2) == 0


func _sample_projected_image(source_image: Image, mip_chain: Array[Image], row0: Vector3, row1: Vector3, row2: Vector3, pixel: Vector2, sample_uv: Vector2, clamp_to_edge := false) -> Color:
	if source_image == null:
		return Color.TRANSPARENT
	if clamp_to_edge:
		sample_uv = sample_uv.clamp(Vector2.ZERO, Vector2.ONE)
	elif sample_uv.x < 0.0 or sample_uv.x > 1.0 or sample_uv.y < 0.0 or sample_uv.y > 1.0:
		return Color.TRANSPARENT
	if not integer_uv_scale_snap_enabled and not wall_ewa_filter_enabled:
		return _sample_image_nearest(source_image, sample_uv)
	var uv := _inverse_homography_uv(row0, row1, row2, pixel)
	var uv_x := _inverse_homography_uv(row0, row1, row2, pixel + Vector2.RIGHT)
	var uv_y := _inverse_homography_uv(row0, row1, row2, pixel + Vector2.DOWN)
	if uv_x.x < 0.0 or uv_y.x < 0.0:
		return _sample_image_nearest(source_image, sample_uv)
	var source_size := Vector2(source_image.get_width(), source_image.get_height())
	var texel_span_x := (uv_x - uv) * source_size
	var texel_span_y := (uv_y - uv) * source_size
	var length_x := texel_span_x.length()
	var length_y := texel_span_y.length()
	var minor_footprint := maxf(1.0, minf(length_x, length_y))
	if integer_uv_scale_snap_enabled:
		minor_footprint = maxf(1.0, roundf(minor_footprint))
	var mip_level := _mip_level_for_footprint(minor_footprint, mip_chain)
	var source := mip_chain[mip_level] if not mip_chain.is_empty() else source_image
	if not wall_ewa_filter_enabled:
		return _sample_image_nearest(source, sample_uv)
	var major_uv := (uv_x - uv) if length_x >= length_y else (uv_y - uv)
	var major_length := maxf(length_x, length_y)
	var sample_count := clampi(ceili(major_length / minor_footprint), 1, 8)
	if sample_count == 1:
		return _sample_image_nearest(source, sample_uv)
	var accumulated := Color(0.0, 0.0, 0.0, 0.0)
	var total_weight := 0.0
	for index in range(sample_count):
		var t := (float(index) + 0.5) / float(sample_count) - 0.5
		var tap_uv := sample_uv + major_uv * t
		if clamp_to_edge:
			tap_uv = tap_uv.clamp(Vector2.ZERO, Vector2.ONE)
		elif tap_uv.x < 0.0 or tap_uv.x > 1.0 or tap_uv.y < 0.0 or tap_uv.y > 1.0:
			continue
		var weight := 1.0 - absf(t) * 1.5
		accumulated += _sample_image_nearest(source, tap_uv) * weight
		total_weight += weight
	return accumulated / total_weight if total_weight > 0.0 else _sample_image_nearest(source, sample_uv)


func _alpha_over(bottom: Color, top: Color) -> Color:
	var output_alpha := top.a + bottom.a * (1.0 - top.a)
	if output_alpha <= 0.0:
		return Color.TRANSPARENT
	return Color(
		(top.r * top.a + bottom.r * bottom.a * (1.0 - top.a)) / output_alpha,
		(top.g * top.a + bottom.g * bottom.a * (1.0 - top.a)) / output_alpha,
		(top.b * top.a + bottom.b * bottom.a * (1.0 - top.a)) / output_alpha,
		output_alpha
	)


func _sample_image_nearest(image: Image, uv: Vector2) -> Color:
	var sample_x := clampi(floori(uv.x * float(image.get_width() - 1)), 0, image.get_width() - 1)
	var sample_y := clampi(floori(uv.y * float(image.get_height() - 1)), 0, image.get_height() - 1)
	return image.get_pixel(sample_x, sample_y)


func _mip_level_for_footprint(footprint: float, mip_chain: Array[Image]) -> int:
	if mip_chain.is_empty() or footprint <= 1.0:
		return 0
	var level := floori(log(footprint) / log(2.0))
	return clampi(level, 0, mip_chain.size() - 1)


# _rebuild_wall_mip_chain: Builds small CPU mip levels once per source-texture
# change.  The 160Ãƒâ€”120 render then reads these prefiltered images instead of
# averaging full-resolution texels every output pixel.
func _rebuild_wall_mip_chain() -> void:
	wall_mip_images = _build_mip_chain(wall_source_image)


# _rebuild_gpu_wall_sampling_textures: Creates GPU resources with native
# mipmaps.  Each visible wall shares these three textures; no per-wall image
# allocation or CPU rasterization happens during regular gameplay.
func _rebuild_gpu_wall_sampling_textures() -> void:
	gpu_wall_base_mip_texture = _create_mipmapped_texture(wall_source_image)
	gpu_wall_layer1_mip_texture = _create_mipmapped_texture(wall_layer1_image)
	gpu_wall_layer2_mip_texture = _create_mipmapped_texture(wall_layer2_image)


func _rebuild_gpu_plane_sampling_textures() -> void:
	gpu_floor_mip_texture = _create_mipmapped_texture(floor_source_image)
	gpu_ceiling_layer1_mip_texture = _create_mipmapped_texture(ceiling_layer1_image)
	gpu_ceiling_layer2_mip_texture = _create_mipmapped_texture(ceiling_layer2_image)


func _create_mipmapped_texture(source_image: Image) -> Texture2D:
	if source_image == null:
		return null
	var mipmapped := source_image.duplicate()
	var mip_error: int = mipmapped.generate_mipmaps()
	if mip_error != OK:
		push_warning("Could not generate GPU wall mipmaps; using base texture sampling.")
		return ImageTexture.create_from_image(source_image)
	return ImageTexture.create_from_image(mipmapped)


func _build_mip_chain(source_image: Image) -> Array[Image]:
	var mip_chain: Array[Image] = []
	if source_image == null:
		return mip_chain
	var current := source_image
	mip_chain.append(current)
	while current.get_width() > 1 or current.get_height() > 1:
		var next_width := maxi(1, current.get_width() / 2)
		var next_height := maxi(1, current.get_height() / 2)
		var next := Image.create(next_width, next_height, false, Image.FORMAT_RGBA8)
		for y in range(next_height):
			for x in range(next_width):
				var color_sum := Color(0.0, 0.0, 0.0, 0.0)
				var samples := 0
				for offset_y in range(2):
					for offset_x in range(2):
						var source_x := mini(current.get_width() - 1, x * 2 + offset_x)
						var source_y := mini(current.get_height() - 1, y * 2 + offset_y)
						color_sum += current.get_pixel(source_x, source_y)
						samples += 1
				next.set_pixel(x, y, color_sum / float(samples))
		mip_chain.append(next)
		current = next
	return mip_chain

# Posts and rails keep their existing movement span. Paint the visible
# faces of a rectangular cross section around that span.
func _expand_storefront_box_faces(edges: Array, camera_origin: Vector2) -> Array:
	var faces := []
	for edge: Dictionary in edges:
		var thickness := float(edge.get("thickness", 0.0))
		if thickness <= 0.0:
			faces.append(edge)
			continue
		var a: Vector2 = edge["a"]
		var b: Vector2 = edge["b"]
		var half_width := (b - a).orthogonal().normalized() * (thickness * 0.5)
		var corners := [a + half_width, b + half_width, b - half_width, a - half_width]
		var center := (a + b) * 0.5
		var visible_faces: Array[bool] = []
		for index in corners.size():
			var midpoint: Vector2 = (corners[index] + corners[(index + 1) % 4]) * 0.5
			visible_faces.append((camera_origin - midpoint).dot(midpoint - center) > 0.0)
		for index in range(corners.size()):
			if not visible_faces[index]:
				continue
			var start: Vector2 = corners[index]
			var end: Vector2 = corners[(index + 1) % corners.size()]
			var face := edge.duplicate()
			face["a"] = start
			face["b"] = end
			face["key"] = "%s:face%d" % [edge["key"], index]
			face["blocking_key"] = edge["key"]
			face["porch_cap"] = Rect2(a.min(b) - half_width.abs(), (b - a).abs() + 2.0 * half_width.abs())
			face["face_tone"] = 1.12 if index % 2 == 0 else 0.87
			# Paint the shared corner only on its lit face so it stays one pixel wide.
			var highlight_end := 0.0
			if index % 2 == 0:
				if visible_faces[(index + 3) % 4]:
					highlight_end = -1.0
				elif visible_faces[(index + 1) % 4]:
					highlight_end = 1.0
			face["porch_timber"] = Vector3(highlight_end, float(edge.get("overhang_height", 0.0)), 1.0)
			faces.append(face)
	return faces


func _initialize_storefront_footprint(physical_edges: Array) -> void:
	for style: Resource in controller.town_storefronts():
		for face: Dictionary in style.footprint_faces():
			var index := storefront_footprint_faces.size()
			face["key"] = "storefront_footprint_%d" % index
			face["footprint_face"] = index
			face["storefront_style"] = style
			storefront_footprint_faces.append(face)
			var a: Vector2 = face["a"]
			var b: Vector2 = face["b"]
			for edge: Dictionary in physical_edges:
				if edge.get("storefront_style") != style or int(edge.get("paint", 1)) != 1:
					continue
				var start: Vector2 = edge["a"]
				var end: Vector2 = edge["b"]
				if start.distance_squared_to(Geometry2D.get_closest_point_to_segment(start, a, b)) < 0.000001 and end.distance_squared_to(Geometry2D.get_closest_point_to_segment(end, a, b)) < 0.000001:
					storefront_physical_face_indices[edge["key"]] = index


func _town_lintel_key(a: Vector2, b: Vector2) -> String:
	return "lintel:" + controller._physical_edge_key(a, b)


func _initialize_town_building_walls(physical: Array) -> void:
	for edge: Dictionary in physical:
		if edge.has("town_shell_span"):
			var span: PackedVector2Array = edge["town_shell_span"]
			town_impact_surfaces[edge["key"]] = {"a": edge["a"], "b": edge["b"], "render_key": _town_lintel_key(span[0], span[1])}
	for definition in controller.TOWN_BUILDINGS:
		var building: TownBuildingStyle = definition
		var roof_top := building.eave + building.rise
		for entry: Dictionary in physical:
			var role := building.wall_role(entry["a"], entry["b"])
			if role != 0 and not entry.has("variant_style") and not entry.get("generated_door", false) and not entry.get("variant_collision_only", false):
				var top := maxf(building.facade_height + 0.22, roof_top + 0.03) if role == 1 else (roof_top if role == 2 or building.coffee_kit != null else building.eave)
				if building.blueprint_gable:
					top = building.facade_height if role == 1 else (roof_top if role == 2 else building.eave)
					if role == 3 and (is_equal_approx(Vector2(entry["a"]).y, building.frontage())
							or is_equal_approx(Vector2(entry["b"]).y, building.frontage())):
						# The side carrier also paints the tall facade post's return.
						top = building.facade_height
				town_variant_walls[entry["key"]] = {"style": building, "role": role, "top": top}
		for door in building.exterior_door_cells():
			var span := building.door_edge(door)
			var role := building.wall_role(span[0], span[1])
			var top := maxf(building.facade_height + 0.22, roof_top + 0.03) if role == 1 else roof_top
			var along := (span[0].x + span[1].x) * 0.5 if door.w != 0 else (span[0].y + span[1].y) * 0.5
			if building.blueprint_gable:
				top = building.facade_height if role == 1 else roof_top
				along = building.door_x()
			town_variant_walls[_town_lintel_key(span[0], span[1])] = {"style": building, "role": role, "top": top, "door_center": along}
		if building.porch_depth <= 0.0:
			continue
		_append_town_timber_batches(building)
		var porch := building.porch_faces()
		var rails := building.porch_rail_spans()
		var details: Array[Dictionary] = []
		for index in rails.size():
			var span := rails[index]
			if Vector2(span["a"]).is_equal_approx(span["b"]):
				continue
			var face := porch[0 if index < 2 else index - 1].duplicate()
			face["a"] = span["a"]
			face["b"] = span["b"]
			face["physical"] = true
			details.append(face)
		var gate := porch[0].duplicate()
		gate["a"] = rails[0]["b"]
		gate["b"] = rails[1]["a"]
		details.append(gate)
		var step := building.step_bounds()
		if step.has_area():
			var step_y := step.end.y if building.faces_south else step.position.y
			details.append({"a": Vector2(step.position.x, step_y), "b": Vector2(step.end.x, step_y), "top": 0.026, "role": 7})
		for geometry in details:
			var index := town_variant_porch_faces.size()
			var key := "town_porch_%d" % index
			if geometry.get("physical", false):
				key = controller._physical_edge_key(geometry["a"], geometry["b"])
			town_variant_porch_faces.append({
				"key": key, "a": geometry["a"], "b": geometry["b"],
				"variant": {"style": building, "role": geometry["role"], "top": geometry["top"]},
			})


# Keep the depth-correct timber cage as four short runs per porch, rather than
# expanding every baluster into independent wall faces and painter constraints.
func _append_town_timber_batches(building: TownBuildingStyle) -> void:
	var porch := building.porch()
	var edge := building.frontage() + building.direction() * building.porch_depth
	var groups: Array[Array] = [[], [], [], []]
	var geometry := {}
	var all_lower := PackedVector4Array()
	var all_upper := PackedVector4Array()
	var minimums := PackedVector3Array()
	var maximums := PackedVector3Array()
	var counts := Vector4i.ZERO
	all_lower.resize(4 * 48)
	all_upper.resize(4 * 48)
	minimums.resize(4)
	maximums.resize(4)
	var members := building.porch_members()
	if not town_porch_supports.has(building):
		_cache_town_support_boxes(building, members)
	for member in members:
		var a: Vector2 = member["a"]
		var b: Vector2 = member["b"]
		var center := (a + b) * 0.5
		var side := absf(a.y - b.y) > absf(a.x - b.x)
		var right := center.x > porch.get_center().x
		var group := (2 if side else 0) + int(right)
		groups[group].append(member)
	for group_index in groups.size():
		var group := groups[group_index]
		if group.is_empty():
			continue
		var count := group.size()
		assert(count <= 48)
		var render_key := "town_timber_run_%d" % town_variant_porch_faces.size()
		var group_min := Vector3.INF
		var group_max := -Vector3.INF
		for index in count:
			var member: Dictionary = group[index]
			if member.get("porch_post", false) or member.get("porch_guard", false):
				var corners := TownBuildingStyle.porch_timber_corners(member)
				for side in corners.size():
					var start := corners[side]
					var end := corners[(side + 1) % corners.size()]
					town_impact_surfaces[controller._physical_edge_key(start, end)] = {"a": start, "b": end, "render_key": render_key}
			var a: Vector2 = member["a"]
			var b: Vector2 = member["b"]
			var padding := (b - a).orthogonal().normalized().abs() * float(member["thickness"]) * 0.5
			var first := a.min(b) - padding
			var last := a.max(b) + padding
			var bottom: float = member["bottom"]
			var top: float = member["variant"]["top"]
			var slope := Vector2.ZERO
			if member.has("brace"):
				var ramp: Vector2 = member["brace"]
				var run := b - a
				slope = run * ((ramp.y - ramp.x) / run.length_squared())
				var ramp_half := float(member.get("ramp_half", 0.023))
				bottom = ramp.x + slope.dot(first - a) - ramp_half
				top = bottom + ramp_half * 2.0
			var rise := slope * (last - first)
			var minimum_z := bottom + minf(rise.x, 0.0) + minf(rise.y, 0.0)
			var maximum_z := top + maxf(rise.x, 0.0) + maxf(rise.y, 0.0)
			group_min = group_min.min(Vector3(first.x, first.y, minimum_z))
			group_max = group_max.max(Vector3(last.x, last.y, maximum_z))
			all_lower[group_index * 48 + index] = Vector4(first.x, first.y, bottom, slope.x)
			all_upper[group_index * 48 + index] = Vector4(last.x, last.y, top, slope.y)
		minimums[group_index] = group_min
		maximums[group_index] = group_max
		counts[group_index] = count
		var across := group_index < 2
		var a := Vector2(group_min.x, edge) if across else Vector2((group_min.x + group_max.x) * 0.5, group_min.y)
		var b := Vector2(group_max.x, edge) if across else Vector2(a.x, group_max.y)
		town_variant_porch_faces.append({
			"key": render_key, "a": a, "b": b,
			"variant": {"style": building, "role": 9, "top": group_max.z},
			"timber_batch": {"geometry": geometry, "run": group_index, "count": count, "minimum": group_min, "maximum": group_max},
		})
	geometry["lower"] = all_lower
	geometry["upper"] = all_upper
	geometry["minimum"] = minimums
	geometry["maximum"] = maximums
	geometry["counts"] = counts


func _visible_wall_entries() -> Array[Dictionary]:
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var camera_origin := _runtime_camera_origin(forward, right)
	var cutaway_data := get_camera_cutaway_debug_data(camera_origin)
	var local_player_fan_keys: Dictionary = cutaway_data.get("blocked_keys", {})
	var result: Array[Dictionary] = []
	var all_physical_edges: Array = controller._all_physical_wall_edges()
	var use_footprint := {}
	if controller.outdoor_town and _can_use_gpu_wall_renderer() and local_player_fan_keys.is_empty():
		var player_world: Vector2 = controller._current_player_world_position()
		for shop: Resource in controller.town_storefronts():
			var footprint := Rect2(shop.FOOTPRINT)
			if not footprint.has_point(camera_origin) and not footprint.has_point(player_world):
				use_footprint[shop] = true
		if not use_footprint.is_empty() and storefront_footprint_faces.is_empty():
			_initialize_storefront_footprint(all_physical_edges)
	# The first-hit ray fan is still useful for ordinary visibility, but it can
	# miss a wall that only enters through the extreme left or right edge between
	# two rays. Start with those ray-visible edges, then supplement them with
	# every authoritative map edge that geometrically intersects the same frustum.
	var edges_by_key := {}
	var ray_visible_edge_keys := {}
	# Semantic town faces and the fence use their own edge shading. Their
	# continuous frustum test below already supplies every usable carrier.
	if not controller.outdoor_town or not _can_use_gpu_wall_renderer():
		for ray_visible_edge in controller._visible_physical_wall_edges_for_basis(camera_origin, forward, right):
			var ray_visible_key := String(ray_visible_edge["key"])
			ray_visible_edge_keys[ray_visible_key] = true
			if not use_footprint.has(ray_visible_edge.get("storefront_style")) or not storefront_physical_face_indices.has(ray_visible_key):
				edges_by_key[ray_visible_key] = ray_visible_edge
	for physical_edge in all_physical_edges:
		if use_footprint.has(physical_edge.get("storefront_style")) and storefront_physical_face_indices.has(physical_edge["key"]):
			continue
		var first_candidate := _to_view(Vector2(physical_edge["a"]), camera_origin, forward, right)
		var second_candidate := _to_view(Vector2(physical_edge["b"]), camera_origin, forward, right)
		var margin := _town_edge_visibility_margin(physical_edge)
		if _segment_intersects_view_frustum(first_candidate, second_candidate, margin):
			edges_by_key[String(physical_edge["key"])] = physical_edge
	var physical_edges: Array = edges_by_key.values()
	if controller.outdoor_town and _can_use_gpu_wall_renderer():
		if town_variant_walls.is_empty():
			_initialize_town_building_walls(all_physical_edges)
		physical_edges.append_array(town_variant_porch_faces)
	for face in storefront_footprint_faces:
		if use_footprint.has(face["storefront_style"]):
			physical_edges.append(face)
	if controller.outdoor_town:
		for doorway: Array in controller.town_doorways:
			if controller.town_storefront_at(doorway[0]) != null:
				continue
			var cell: Vector2i = doorway[0]
			var span: Array = controller._physical_cell_edge_segment(cell, doorway[1] - cell)
			physical_edges.append({"key": _town_lintel_key(span[0], span[1]), "a": span[0], "b": span[1], "lintel": true})
		var trim_index := 0
		for shop: Resource in controller.town_storefronts():
			for trim: Dictionary in shop.trim_spans():
				if trim.get("partial", false):
					continue
				trim["key"] = "storefront_trim_%d" % trim_index
				trim["storefront_style"] = shop
				trim_index += 1
				if not use_footprint.has(shop) or trim.get("door_casing_ends") != Vector2.ONE:
					physical_edges.append(trim)
	if controller.outdoor_town:
		physical_edges = _expand_storefront_box_faces(physical_edges, camera_origin)
	for edge in physical_edges:
		if edge.get("variant_collision_only", false) and _can_use_gpu_wall_renderer():
			continue
		# Keep the source wall's complete physical endpoints.  A ray-visible span
		# may tell us that only half this wall is exposed, but shortening the quad
		# here incorrectly remaps the *entire* master texture into that half.  The
		# Canvas viewport naturally clips the projected offscreen portion instead.
		var first_local := _to_view(Vector2(edge["a"]), camera_origin, forward, right)
		var second_local := _to_view(Vector2(edge["b"]), camera_origin, forward, right)
		if not _segment_intersects_view_frustum(first_local, second_local, _town_edge_visibility_margin(edge)):
			continue
		var face_top := Vector2.ONE * WALL_HEIGHT
		var face_bottom := float(edge.get("visual_bottom", edge.get("bottom", 0.0)))
		var storefront_paint := 0
		var variant: Dictionary = {}
		if controller.outdoor_town:
			var style: Resource = edge.get("storefront_style", controller.STOREFRONT_STYLE)
			var footprint: Rect2i = style.FOOTPRINT
			var a := Vector2(edge["a"])
			var b := Vector2(edge["b"])
			variant = edge.get("variant", town_variant_walls.get(edge["key"], {}))
			if edge.has("town_partition"):
				variant = {"style": edge["town_partition"], "role": 8, "top": WALL_HEIGHT}
				face_bottom = TownBuildingStyle.DOOR_HEIGHT if edge.get("room_lintel", false) else TownBuildingStyle.FLOOR_HEIGHT
			if edge.has("variant_style"):
				variant = {"style": edge["variant_style"], "role": 10 if edge.get("saloon_gate", false) else 6, "top": edge["height"]}
			if not variant.is_empty():
				face_top = Vector2.ONE * float(variant["top"])
				if variant["role"] in [6, 10]:
					face_bottom = float(edge.get("bottom", TownBuildingStyle.FLOOR_HEIGHT))
			elif edge.has("height"):
				face_top = Vector2.ONE * float(edge["height"])
				storefront_paint = int(edge.get("paint", 1))
			elif is_equal_approx(a.x, b.x) and (is_equal_approx(a.x, footprint.position.x) or is_equal_approx(a.x, footprint.end.x)) and minf(a.y, b.y) >= footprint.position.y and maxf(a.y, b.y) <= footprint.end.y:
				face_top = Vector2(style.roof_height(a.y), style.roof_height(b.y))
				storefront_paint = 1
		var batch: Dictionary = edge.get("timber_batch", {})
		var quad := _project_wall_quad(first_local, second_local, face_top, face_bottom)
		if not batch.is_empty():
			quad = _project_town_timber_bounds(batch["minimum"], batch["maximum"], camera_origin, forward, right)
		var average_depth := (maxf(first_local.y, NEAR_CLIP) + maxf(second_local.y, NEAR_CLIP)) * 0.5
		var facing_cell := _wall_facing_cell(Vector2(edge["a"]), Vector2(edge["b"]), camera_origin)
		var facing_center := Vector2(float(facing_cell.x) + 0.5, float(facing_cell.y) + 0.5)
		# A camera-facing wall belongs to this grid cell, but cells must be ordered
		# by the camera's forward axis, not radial distance from the camera. A
		# neighbouring actor can be in front of this wall's endpoint while farther
		# away diagonally; radial grouping incorrectly hid that actor.
		var cell_draw_depth := maxf((facing_center - camera_origin).dot(forward), NEAR_CLIP)
		var casing_ends: Vector2 = edge.get("door_casing_ends", Vector2.ZERO)
		var projected_entry := {
			"edge_key": String(edge["key"]),
			"variant": variant,
			"timber_batch": batch,
			"door_casing_ends": casing_ends,
			"lintel": bool(edge.get("lintel", false)),
			"face_top": face_top,
			"face_bottom": face_bottom,
			"storefront_paint": storefront_paint,
			"storefront_window": bool(edge.get("window", false)),
			"storefront_window_span": edge.get("window_span", Vector2(0.0, 1.0)),
			"storefront_doorway": edge.get("doorway", Vector2.ZERO),
			"storefront_footprint_face": int(edge.get("footprint_face", -1)),
			"storefront_open_leaf": bool(edge.get("open_leaf", false)),
			"storefront_style": edge.get("storefront_style", controller.STOREFRONT_STYLE),
			"generated_door": bool(edge.get("generated_door", false)),
			"gable_door_building": edge.get("gable_door_building"),
			"gable_door_kit": edge.get("gable_door_kit"),
			"gable_knob_uv": edge.get("gable_knob_uv", Vector2.ZERO),
			"gable_knob_normal": edge.get("gable_knob_normal", Vector2.ZERO),
			"storefront_front_door": bool(edge.get("front_door", false)),
			"porch_timber": edge.get("porch_timber", Vector3.ZERO),
			"storefront_face_tone": float(edge.get("face_tone", 1.0)),
			"porch_cap": edge.get("porch_cap", Rect2()),
			"porch_box_key": String(edge.get("blocking_key", "")),
			"camera_origin": camera_origin,
			"world_a": Vector2(edge["a"]),
			"world_b": Vector2(edge["b"]),
			"quad": quad,
			"first_local": first_local,
			"second_local": second_local,
			"depths": Vector2(maxf(first_local.y, NEAR_CLIP), maxf(second_local.y, NEAR_CLIP)),
			"depth": average_depth,
			"cell_draw_depth": cell_draw_depth,
			"facing_cell": facing_cell,
			"light": _depth_light(average_depth),
			"corner_tone_a": 0.0 if ray_visible_edge_keys.is_empty() or not variant.is_empty() or casing_ends.x > 0.0 else _wall_endpoint_corner_tone(String(edge["key"]), Vector2(edge["a"]), Vector2(edge["b"]) - Vector2(edge["a"]), facing_cell, ray_visible_edge_keys),
			"corner_tone_b": 0.0 if ray_visible_edge_keys.is_empty() or not variant.is_empty() or casing_ends.y > 0.0 else _wall_endpoint_corner_tone(String(edge["key"]), Vector2(edge["b"]), Vector2(edge["b"]) - Vector2(edge["a"]), facing_cell, ray_visible_edge_keys),
			"local_player_fan_contact": local_player_fan_keys.has(String(edge.get("blocking_key", edge["key"]))),
		}
		if local_player_fan_keys.is_empty():
			result.append(projected_entry)
			continue
		# Fade outward from the actual camera-fan contact, not from the player's
		# centre. That keeps a still-occluding wall clear after the player backs
		# away, and carries the transition seamlessly across connected wall faces.
		var edge_a := Vector2(edge["a"])
		var edge_b := Vector2(edge["b"])
		var dither_contact := _segment_contact_points_in_cutaway_fan(edge_a, edge_b, camera_origin, Vector2(cutaway_data.get("dither_fan_left", Vector2.ZERO)), Vector2(cutaway_data.get("dither_fan_right", Vector2.ZERO)))
		# Pre-arm the immediately connected wall face before the moving fan reaches
		# its seam. This avoids a one-segment dither hitch while keeping unrelated
		# side walls outside the camera fan opaque.
		if dither_contact.is_empty() and not _is_camera_cutaway_neighbor_edge(edge_a, edge_b, cutaway_data.get("blocked_edges", [])):
			result.append(projected_entry)
			continue
		var inner_radius := float(cutaway_data.get("dither_inner_radius", 0.01))
		var fade_width := float(cutaway_data.get("dither_fade_width", 0.01))
		var nearest_contact := _nearest_camera_cutaway_contact(Vector2(edge["a"]), Vector2(edge["b"]), cutaway_data.get("blocked_contact_spans", []))
		if not nearest_contact.is_empty() and float(nearest_contact["distance"]) <= inner_radius + fade_width:
			projected_entry["camera_cutaway_fade"] = true
			projected_entry["camera_cutaway_contact_a"] = Vector2(nearest_contact["a"])
			projected_entry["camera_cutaway_contact_b"] = Vector2(nearest_contact["b"])
			projected_entry["camera_cutaway_inner_radius"] = inner_radius
			projected_entry["camera_cutaway_fade_width"] = fade_width
		result.append(projected_entry)
	# Retain the nearest useful walls if the full physical set exceeds the GPU
	# budget, then put that retained set back into far-to-near order for Canvas
	# compositing.  The previous one-step far-to-near sort accidentally kept the
	# farthest entries first whenever the map grew past MAX_WALLS.
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) < float(b["depth"]))
	var wall_budget := MAX_WALLS
	if controller.outdoor_town:
		for entry in result:
			# Keep perimeter spans connected when nearer building walls fill the budget.
			wall_budget += int(entry["storefront_paint"] != 0 or not entry["variant"].is_empty() or _is_exterior_wall_entry(entry))
	if result.size() > wall_budget:
		result = result.slice(0, wall_budget)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) > float(b["depth"]))
	_assign_overlapping_wall_draw_layers(result)
	_apply_local_player_fan_draw_layers(result)
	if controller.outdoor_town:
		_order_town_porch_against_facade(result, camera_origin)
		# Leave a layer for props between each facade and its railing.
		for entry in result:
			var shop: Resource = entry["storefront_style"]
			var front: float = shop.FOOTPRINT.position.y
			var a: Vector2 = entry["world_a"]
			var b: Vector2 = entry["world_b"]
			if camera_origin.y < front and int(entry["storefront_paint"]) in [1, 3] and is_equal_approx(a.y, front) and is_equal_approx(b.y, front) and not entry["local_player_fan_contact"]:
				entry["wall_draw_layer"] -= 2
		if _can_use_gpu_wall_renderer():
			_order_gable_doors_against_shell(result, camera_origin)
	return result


# _cell_wall_edge_mask: Give plane shaders only the camera-facing side of each
# physical wall. The reverse-side cell would otherwise add a second overlapping
# AO contour, making a one-pixel corner line look wide and unstable.
func _cell_wall_edge_mask(cell: Vector2i, camera_origin: Vector2) -> Vector4:
	if controller == null:
		return Vector4.ZERO
	return Vector4(
		_cell_has_camera_facing_wall_edge(cell, Vector2i(0, -1), camera_origin),
		_cell_has_camera_facing_wall_edge(cell, Vector2i(1, 0), camera_origin),
		_cell_has_camera_facing_wall_edge(cell, Vector2i(0, 1), camera_origin),
		_cell_has_camera_facing_wall_edge(cell, Vector2i(-1, 0), camera_origin)
	)


func _cell_has_camera_facing_wall_edge(cell: Vector2i, delta: Vector2i, camera_origin: Vector2) -> float:
	if controller == null or not controller._has_wall_edge(cell, delta):
		return 0.0
	if controller.outdoor_town and not controller._is_open_cell(cell + delta):
		return 0.0
	var segment: Array = controller._physical_cell_edge_segment(cell, delta)
	return 1.0 if _wall_facing_cell(Vector2(segment[0]), Vector2(segment[1]), camera_origin) == cell else 0.0


# _wall_endpoint_corner_tone: A wall face knows whether a connected
# perpendicular face is on the camera-facing cell (a recessed/concave join) or
# outside it (an exposed/convex join). Straight runs stay unlined; a free cap
# is treated as an exposed edge.
func _wall_endpoint_corner_tone(edge_key: String, endpoint: Vector2, edge_direction: Vector2, facing_cell: Vector2i, ray_visible_edge_keys: Dictionary) -> float:
	if controller == null or edge_direction.length_squared() <= 0.00001:
		return 0.0
	var normalized_direction := edge_direction.normalized()
	var has_collinear_neighbor := false
	var has_perpendicular_neighbor := false
	for candidate in controller._all_physical_wall_edges():
		var candidate_key := String(candidate.get("key", ""))
		if candidate_key == edge_key:
			continue
		var candidate_a := Vector2(candidate.get("a", Vector2.ZERO))
		var candidate_b := Vector2(candidate.get("b", Vector2.ZERO))
		if endpoint.distance_squared_to(candidate_a) > 0.00001 and endpoint.distance_squared_to(candidate_b) > 0.00001:
			continue
		var candidate_direction := candidate_b - candidate_a
		if candidate_direction.length_squared() <= 0.00001:
			continue
		if absf(normalized_direction.dot(candidate_direction.normalized())) > 0.99:
			has_collinear_neighbor = true
			continue
		# A branch hidden behind this face at a T intersection cannot create a
		# corner on the visible side. Only first-hit faces from this camera's ray
		# fan may participate in the perpendicular endpoint relationship.
		if not ray_visible_edge_keys.has(candidate_key):
			continue
		has_perpendicular_neighbor = true
		break
	if not has_perpendicular_neighbor:
		# A continuous straight wall has two physical one-cell segments meeting at
		# this endpoint. It is not an exposed cap and must receive no accent line.
		return 0.0 if has_collinear_neighbor else 1.0
	# If the visible cell owns another physical edge at the same vertex, the two
	# surfaces meet around its interior: dark crevice. Otherwise the neighbor is
	# around the outside of the turn: bright convex highlight.
	for delta in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		if not controller._has_wall_edge(facing_cell, delta):
			continue
		var segment: Array = controller._physical_cell_edge_segment(facing_cell, delta)
		var local_key := String(controller._physical_edge_key(Vector2(segment[0]), Vector2(segment[1])))
		if local_key == edge_key:
			continue
		if endpoint.distance_squared_to(Vector2(segment[0])) <= 0.00001 or endpoint.distance_squared_to(Vector2(segment[1])) <= 0.00001:
			return -1.0
	return 1.0


# _local_camera_obstruction_edge_keys: Finds every real thin wall crossed by a
# small camera-to-cowboy cone. The free third-person camera is intentionally
# allowed to sit beyond a wall to preserve its useful follow distance; locally
# cutting only obstruction faces is less disruptive than snapping the camera
# into the cowboy and losing the new framing. The fan covers the displayed body
# width, so a near wall begins to clear before it swallows the center pixel.
func _local_camera_obstruction_edge_keys(camera_origin: Vector2) -> Dictionary:
	return get_camera_cutaway_debug_data(camera_origin).get("blocked_keys", {})


# get_camera_cutaway_debug_data: Returns the exact visual-only camera fan used
# for wall fading. F3 consumes this data without changing selection, collision,
# or gameplay line-of-sight.
func begin_view_visibility() -> void:
	view_cutaway_cache_enabled = true
	view_cutaway_cache_origin = Vector2.INF


func end_view_visibility() -> void:
	view_cutaway_cache_enabled = false
	view_cutaway_cache = {}


func get_camera_cutaway_debug_data(camera_origin: Vector2) -> Dictionary:
	if not view_cutaway_cache_enabled:
		return _compute_camera_cutaway(camera_origin)
	if view_cutaway_cache_origin != camera_origin:
		view_cutaway_cache = _compute_camera_cutaway(camera_origin)
		view_cutaway_cache_origin = camera_origin
	return view_cutaway_cache


func _compute_camera_cutaway(camera_origin: Vector2) -> Dictionary:
	if not bool(controller.get("continuous_third_person_camera")) or not controller.has_method("_current_player_world_position"):
		return {}
	var camera_right: Vector2 = controller._view_right_vector().normalized()
	var player_world: Vector2 = controller._current_player_world_position()
	var player_depth := (player_world - camera_origin).dot(controller._view_forward_vector().normalized())
	if player_depth <= 0.01:
		return {}
	# This is the entire character silhouette as seen from the camera: apex at
	# the camera, with a far edge matching the current PNG frame's displayed
	# width at the player's depth. It replaces the player-origin rear fan.
	var player_half_width := _camera_cutaway_visible_player_half_width(player_depth)
	# Detection follows each frame's visible pixels. The dither field deliberately
	# uses fixed reference pixel widths, avoiding animation-frame shimmer.
	var world_units_per_pixel := player_depth / FOCAL_LENGTH
	var side_guard := minf(CAMERA_CUTAWAY_SILHOUETTE_SIDE_GUARD_PIXELS * world_units_per_pixel, player_half_width * 0.45)
	var detection_half_width := player_half_width - side_guard
	var fan_left := player_world - camera_right * detection_half_width
	var fan_right := player_world + camera_right * detection_half_width
	var dither_half_width := CAMERA_CUTAWAY_DITHER_HALF_WIDTH_PIXELS * world_units_per_pixel
	var dither_fan_left := player_world - camera_right * dither_half_width
	var dither_fan_right := player_world + camera_right * dither_half_width
	var blocked_keys := {}
	var blocked_edges: Array[Dictionary] = []
	var blocked_edge_keys := {}
	var blocked_contact_positions: Array[Vector2] = []
	var blocked_contact_spans: Array[Dictionary] = []
	# Only the owning cowboy determines presentation cutaways. Opponents use
	# the regular back-to-front drawing order, including through a faded wall.
	# Test every physical wall against the solid camera-to-sprite triangle. A
	# wall only fades when it overlaps actual character pixels in this view.
	for edge in controller._all_physical_wall_edges():
		if edge.get("projectile_only", false):
			continue
		var contact_positions := _segment_contact_points_in_cutaway_fan(Vector2(edge["a"]), Vector2(edge["b"]), camera_origin, fan_left, fan_right)
		if contact_positions.is_empty():
			continue
		blocked_keys[String(edge["key"])] = true
		blocked_contact_positions.append_array(contact_positions)
		blocked_contact_spans.append({"edge_key": String(edge["key"]), "a": contact_positions.front(), "b": contact_positions.back()})
		if not blocked_edge_keys.has(String(edge["key"])):
			blocked_edge_keys[String(edge["key"])] = true
			blocked_edges.append(edge)
	return {"camera_origin": camera_origin, "player_world": player_world, "player_half_width": player_half_width, "detection_half_width": detection_half_width, "fan_left": fan_left, "fan_right": fan_right, "dither_fan_left": dither_fan_left, "dither_fan_right": dither_fan_right, "dither_inner_radius": CAMERA_CUTAWAY_DITHER_INNER_PIXELS * world_units_per_pixel, "dither_fade_width": CAMERA_CUTAWAY_DITHER_FADE_PIXELS * world_units_per_pixel, "blocked_keys": blocked_keys, "blocked_edges": blocked_edges, "blocked_contact_positions": blocked_contact_positions, "blocked_contact_spans": blocked_contact_spans}


# _camera_cutaway_visible_player_half_width: Converts the current frame's
# displayed PNG width back into camera-side world units at player depth.
func _camera_cutaway_visible_player_half_width(player_depth: float) -> float:
	var displayed_width := 34.0
	var sprite := controller.get("player_sprite") as AnimatedSprite2D
	if sprite != null and sprite.sprite_frames != null:
		var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		if texture != null:
			displayed_width = _camera_cutaway_opaque_texture_width(texture) * absf(sprite.scale.x)
	return maxf(displayed_width * 0.5 * player_depth / FOCAL_LENGTH, 0.005)


# _camera_cutaway_opaque_texture_width: Measures only the non-transparent x
# span of one PNG frame, then caches it. Transparent animation padding must not
# make the camera silhouette fan wider than the visible character pixels.
func _camera_cutaway_opaque_texture_width(texture: Texture2D) -> float:
	var cache_key := texture.resource_path if texture.resource_path != "" else str(texture.get_rid())
	if camera_cutaway_opaque_width_cache.has(cache_key):
		return float(camera_cutaway_opaque_width_cache[cache_key])
	var image := texture.get_image()
	if image == null:
		return float(texture.get_width())
	var minimum_x := image.get_width()
	var maximum_x := -1
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			if image.get_pixel(x, y).a <= 0.01:
				continue
			minimum_x = mini(minimum_x, x)
			maximum_x = maxi(maximum_x, x)
	var opaque_width := float(maximum_x - minimum_x + 1) if maximum_x >= minimum_x else float(texture.get_width())
	camera_cutaway_opaque_width_cache[cache_key] = opaque_width
	return opaque_width


# _segment_contact_points_in_cutaway_fan: Clips a wall segment to the solid
# camera-to-sprite fan triangle. Returning its contact endpoints makes the F3
# debug view show the same continuous test the renderer used to select a wall.
func _segment_contact_points_in_cutaway_fan(a: Vector2, b: Vector2, apex: Vector2, fan_left: Vector2, fan_right: Vector2, clip_far_edge := true) -> Array[Vector2]:
	var winding := signf((fan_left - apex).cross(fan_right - apex))
	if absf(winding) < 0.00001:
		return []
	var segment := b - a
	var interval_start := 0.0
	var interval_end := 1.0
	var triangle := PackedVector2Array([apex, fan_left, fan_right])
	for index in triangle.size():
		# Footprint layering also needs walls beyond the cone's support points.
		if index == 1 and not clip_far_edge:
			continue
		var edge_start := triangle[index]
		var edge_end := triangle[(index + 1) % triangle.size()]
		var edge_direction := edge_end - edge_start
		var value_at_start := winding * edge_direction.cross(a - edge_start)
		var value_slope := winding * edge_direction.cross(segment)
		if absf(value_slope) < 0.00001:
			if value_at_start < -0.00001:
				return []
			continue
		var crossing := (-0.00001 - value_at_start) / value_slope
		if value_slope > 0.0:
			interval_start = maxf(interval_start, crossing)
		else:
			interval_end = minf(interval_end, crossing)
		if interval_start > interval_end:
			return []
	var contact_start := a + segment * clampf(interval_start, 0.0, 1.0)
	var contact_end := a + segment * clampf(interval_end, 0.0, 1.0)
	if contact_start.distance_squared_to(contact_end) < 0.00000001:
		return [contact_start]
	return [contact_start, contact_end]


# _nearest_camera_cutaway_contact: Finds the closest fan-contact span to a
# drawable wall edge. Nearby connected faces inherit that span so their fade
# does not snap at a physical segment seam.
func _nearest_camera_cutaway_contact(edge_a: Vector2, edge_b: Vector2, contact_spans: Array) -> Dictionary:
	var nearest := {}
	var nearest_distance_squared := INF
	for span in contact_spans:
		var contact_a := Vector2(span.get("a", Vector2.ZERO))
		var contact_b := Vector2(span.get("b", contact_a))
		var distance_squared := _segment_to_segment_distance_squared(edge_a, edge_b, contact_a, contact_b)
		if distance_squared >= nearest_distance_squared:
			continue
		nearest_distance_squared = distance_squared
		nearest = {"a": contact_a, "b": contact_b, "distance": sqrt(nearest_distance_squared)}
	return nearest


# _is_camera_cutaway_neighbor_edge: An edge sharing a real endpoint with a
# currently camera-blocking face receives the dither a moment early. Physical
# adjacency is deliberate here: proximity alone would spill the effect onto a
# separate wall on the other side of a corridor.
func _is_camera_cutaway_neighbor_edge(edge_a: Vector2, edge_b: Vector2, blocked_edges: Array) -> bool:
	const ENDPOINT_EPSILON_SQUARED := 0.00001
	for blocked_edge in blocked_edges:
		var blocked_a := Vector2(blocked_edge.get("a", Vector2.ZERO))
		var blocked_b := Vector2(blocked_edge.get("b", Vector2.ZERO))
		if edge_a.distance_squared_to(blocked_a) <= ENDPOINT_EPSILON_SQUARED or edge_a.distance_squared_to(blocked_b) <= ENDPOINT_EPSILON_SQUARED or edge_b.distance_squared_to(blocked_a) <= ENDPOINT_EPSILON_SQUARED or edge_b.distance_squared_to(blocked_b) <= ENDPOINT_EPSILON_SQUARED:
			return true
	return false


func _segment_to_segment_distance_squared(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(a0, a1, b0, b1) != null:
		return 0.0
	var endpoint_distance_a := minf(_point_to_segment_distance_squared(a0, b0, b1), _point_to_segment_distance_squared(a1, b0, b1))
	var endpoint_distance_b := minf(_point_to_segment_distance_squared(b0, a0, a1), _point_to_segment_distance_squared(b1, a0, a1))
	return minf(endpoint_distance_a, endpoint_distance_b)


func _point_to_segment_distance_squared(point: Vector2, a: Vector2, b: Vector2) -> float:
	var segment := b - a
	var length_squared := segment.length_squared()
	if length_squared <= 0.00000001:
		return point.distance_squared_to(a)
	var amount := clampf((point - a).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_squared_to(a + segment * amount)
# runtime_world_point_has_clear_camera_line_for_current_pose: Uses the same
# cutaway-wall decision as this renderer's wall pass. Combat VFX calls this
# instead of independently treating a locally hidden camera obstruction as
# opaque, while every other real wall remains a visual blocker.
func runtime_world_point_has_clear_camera_line_for_current_pose(target_world: Vector2,
		see_through_porch_rail := false, projectile_height := -1.0, see_through_town_fence := false) -> bool:
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var camera_origin := _runtime_camera_origin(forward, right)
	var camera_to_target := target_world - camera_origin
	var target_distance := camera_to_target.length()
	if target_distance <= 0.002:
		return true
	var direction := camera_to_target / target_distance
	var ignored_obstruction_keys := _local_camera_obstruction_edge_keys(camera_origin)
	var maximum_distance := maxf(target_distance - 0.002, 0.0)
	var lo := camera_origin.min(target_world)
	var hi := camera_origin.max(target_world)
	for edge in controller._all_physical_wall_edges():
		var a: Vector2 = edge["a"]
		var b: Vector2 = edge["b"]
		if maxf(a.x, b.x) < lo.x or minf(a.x, b.x) > hi.x or maxf(a.y, b.y) < lo.y or minf(a.y, b.y) > hi.y:
			continue
		if projectile_height < 0.0 and edge.get("projectile_only", false):
			continue
		if ignored_obstruction_keys.has(String(edge["key"])) or (see_through_porch_rail and edge.get("porch_rail", false)):
			continue
		if see_through_town_fence and controller.outdoor_town and _is_exterior_wall_entry({"world_a": a, "world_b": b}):
			continue
		var hit_distance: float = controller._ray_segment_hit_distance_limited(camera_origin, direction, Vector2(edge["a"]), Vector2(edge["b"]), maximum_distance)
		if hit_distance >= 0.0 and hit_distance < target_distance - 0.002:
			if projectile_height >= 0.0 or edge.has("town_window") or edge.get("window", false):
				var target_height := projectile_height if projectile_height >= 0.0 else VIRTUAL_CAMERA_HEIGHT
				var hit_height := lerpf(VIRTUAL_CAMERA_HEIGHT, target_height, hit_distance / target_distance)
				var hit_world := camera_origin + direction * hit_distance
				if controller.town_window_has_opening(edge, hit_world, hit_height):
					continue
				if projectile_height >= 0.0 and not controller._projectile_edge_blocks_at_height(edge, hit_world, hit_height):
					continue
			return false
	return true


# _wall_facing_cell: A visible thin wall belongs to the cell on the camera side
# of its plane. Its opposite side is the wall's back, so it must not participate
# in that adjacent cell's draw group.
func _wall_facing_cell(world_a: Vector2, world_b: Vector2, camera_origin: Vector2) -> Vector2i:
	var midpoint := (world_a + world_b) * 0.5
	if is_equal_approx(world_a.x, world_b.x):
		return Vector2i(floori(world_a.x) if camera_origin.x >= world_a.x else floori(world_a.x) - 1, floori(midpoint.y))
	return Vector2i(floori(midpoint.x), floori(world_a.y) if camera_origin.y >= world_a.y else floori(world_a.y) - 1)

func _wall_edge_points(cell: Vector2i, edge: int) -> Array[Vector2]:
	match edge:
		0: return [Vector2(cell.x, cell.y), Vector2(cell.x + 1, cell.y)]
		1: return [Vector2(cell.x + 1, cell.y), Vector2(cell.x + 1, cell.y + 1)]
		2: return [Vector2(cell.x + 1, cell.y + 1), Vector2(cell.x, cell.y + 1)]
		_: return [Vector2(cell.x, cell.y + 1), Vector2(cell.x, cell.y)]

func _to_view(point: Vector2, origin: Vector2, forward: Vector2, right: Vector2) -> Vector2:
	var relative := point - origin
	return Vector2(relative.dot(right), relative.dot(forward))

func _edge_can_be_seen(first: Vector2, second: Vector2) -> bool:
	# Do not test only the endpoints and midpoint here.  A wall can cross the
	# camera frustum while all three of those samples lie outside it (most often
	# when a near side wall continues off either screen edge).  That old shortcut
	# incorrectly discarded the entire quad, leaving the black wedges reported at
	# the edges of the view.  Clip the *segment* against the view cone instead;
	# the full-frame GPU wall sprite then clips its projected quad naturally to
	# the actual screen without changing its perspective or UV mapping.
	return _segment_intersects_view_frustum(first, second)


# Keep the solid post in view when its owning fence span just misses the frustum.
func _town_edge_visibility_margin(edge: Dictionary) -> float:
	if not controller.outdoor_town:
		return 0.0
	var batch: Dictionary = edge.get("timber_batch", {})
	if not batch.is_empty():
		var lower: Vector3 = batch["minimum"]
		var upper: Vector3 = batch["maximum"]
		var a: Vector2 = edge["a"]
		var across := 0 if is_equal_approx(a.x, Vector2(edge["b"]).x) else 1
		return maxf(a[across] - lower[across], upper[across] - a[across])
	return 0.065 if _is_exterior_wall_entry({"world_a": edge["a"], "world_b": edge["b"]}) else 0.0


# _segment_intersects_view_frustum: Liang-Barsky-style interval clipping for a
# world-space wall edge against the finite 2D camera cone.  The local view axes
# are X = camera side and Y = camera depth.
func _segment_intersects_view_frustum(first: Vector2, second: Vector2, margin := 0.0) -> bool:
	var direction := second - first
	var interval_start := 0.0
	var interval_end := 1.0
	# Every entry is the half-plane normal.dot(point) <= limit.  Together they
	# form the near plane, distance cap, and the left/right sides of the cone.
	var active_fov_ratio := maxf(FOV_RATIO, VIEW_SIZE.x * 0.5 / FOCAL_LENGTH + 0.05)
	var half_planes := [
		{"normal": Vector2(0.0, -1.0), "limit": -NEAR_CLIP},
		{"normal": Vector2(0.0, 1.0), "limit": _max_view_depth()},
		{"normal": Vector2(1.0, -active_fov_ratio), "limit": 0.0},
		{"normal": Vector2(-1.0, -active_fov_ratio), "limit": 0.0},
	]
	for plane in half_planes:
		var normal: Vector2 = plane["normal"]
		var limit: float = plane["limit"] + margin * normal.length()
		var origin_value := normal.dot(first)
		var slope := normal.dot(direction)
		if absf(slope) < 0.000001:
			if origin_value > limit:
				return false
			continue
		var crossing := (limit - origin_value) / slope
		if slope > 0.0:
			interval_end = minf(interval_end, crossing)
		else:
			interval_start = maxf(interval_start, crossing)
		if interval_start > interval_end:
			return false
	return interval_end >= 0.0 and interval_start <= 1.0

func _project_wall_quad(first: Vector2, second: Vector2, top := Vector2(WALL_HEIGHT, WALL_HEIGHT), bottom := 0.0) -> PackedVector2Array:
	# Vertex order follows the source wall texture: top-left, top-right,
	# bottom-right, bottom-left.  Each projected world vertical stays vertical
	# because yaw is the only camera rotation.
	var top_a := _project_view_point(first, top.x)
	var top_b := _project_view_point(second, top.y)
	var bottom_b := _project_view_point(second, bottom)
	var bottom_a := _project_view_point(first, bottom)
	return PackedVector2Array([top_a, top_b, bottom_b, bottom_a])

func _project_view_point(point: Vector2, world_height: float) -> Vector2:
	return _project_view_point_unframed(point, world_height) + _overscan_projection_offset()


# _project_view_point_unframed: The calibrated 160Ãƒâ€”120 projector before the
# overscan window is applied.  The crop controller samples this once for the
# local player's real world feet, then shifts the *whole* camera image by that
# same amount.
func _project_view_point_unframed(point: Vector2, world_height: float) -> Vector2:
	var depth := maxf(point.y, NEAR_CLIP)
	return Vector2(
		VIEW_SIZE.x * 0.5 + point.x / depth * FOCAL_LENGTH,
		HORIZON_Y + (VIRTUAL_CAMERA_HEIGHT - world_height) / depth * FOCAL_LENGTH
	)


func _overscan_crop_origin() -> Vector2:
	if not coordinate_overscan_test_enabled or controller == null or not controller.has_method("_current_player_world_position"):
		return OVERSCAN_REFERENCE_CROP_ORIGIN
	if bool(controller.get("continuous_third_person_camera")):
		# Free-camera mode deliberately decouples the crop from intra-cell movement.
		# Keep its framing neutral while the vertical-look experiment is disabled.
		# The authored blue and magenta rectangles remain reference artwork only.
		var maximum_origin := OVERSCAN_SIZE - VIEW_SIZE
		return Vector2(OVERSCAN_REFERENCE_CROP_ORIGIN.x, clampf(OVERSCAN_REFERENCE_CROP_ORIGIN.y, 0.0, maximum_origin.y))
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var cell_center := Vector2(controller.grid_position) + Vector2(0.5, 0.5)
	var player_world_position: Vector2 = controller._current_player_world_position()
	var within_cell: Vector2 = player_world_position - cell_center
	var half_extent := maxf(float(controller.LOCAL_TILE_WORLD_HALF_EXTENT), 0.001)
	# The player begins at this cell center, so the green rectangle is the
	# neutral crop. Moving rearward pans down; moving left/right pans to the
	# magenta/blue guide rectangles. These are camera-window limits, applied once
	# to the shared projection rather than separately to a cowboy sprite.
	var side_fraction := clampf(within_cell.dot(right) / half_extent, -1.0, 1.0)
	var rear_fraction := clampf(-within_cell.dot(forward) / half_extent, 0.0, 1.0)
	var horizontal_limit := clampf(float(controller.near_overscan_pan_limit_x_pixels), 0.0, 80.0)
	var rear_limit := clampf(float(controller.near_overscan_pan_limit_y_pixels), 0.0, 80.0)
	var desired_origin := OVERSCAN_REFERENCE_CROP_ORIGIN + Vector2(side_fraction * horizontal_limit, rear_fraction * rear_limit)
	var maximum_origin := OVERSCAN_SIZE - VIEW_SIZE
	return Vector2(
		clampf(roundf(desired_origin.x), 0.0, maximum_origin.x),
		clampf(roundf(desired_origin.y), 0.0, maximum_origin.y)
	)


func _overscan_projection_offset() -> Vector2:
	# Moving the output window across the 320Ãƒâ€”240 sheet is equivalent to a
	# principal-point translation. Do this after perspective projection so it
	# affects every depth equally and cannot bend a projectile trajectory.
	return OVERSCAN_REFERENCE_CROP_ORIGIN - _overscan_crop_origin()


# _overscan_calibrated_camera_origin: Solves the physical camera point that
# places the local player's feet at the corresponding point on the virtual
# 320Ãƒâ€”240 overscan canvas. The resulting camera is used by every render and
# culling path; this is deliberately not a local-cowboy screen correction.
func _overscan_calibrated_camera_origin(base_origin: Vector2, forward: Vector2, right: Vector2) -> Vector2:
	if not coordinate_overscan_test_enabled or controller == null or not controller.has_method("_current_player_world_position"):
		return base_origin
	# Do not blend this stable-pose calibration into the authored between-cell
	# capture frames. Those frames already own an independently animated camera
	# path and must remain byte-for-byte compatible with their source images.
	if int(controller.forward_step) != 0 or int(controller.strafe_step) != 0 or diagonal_forward_active:
		return base_origin
	var cell_center := Vector2(controller.grid_position) + Vector2(0.5, 0.5)
	var home_local := _to_view(cell_center, base_origin, forward, right)
	var home_foot := _project_view_point_unframed(home_local, 0.0)
	# Green is the zero-motion camera window. At the rear corners, the desired
	# virtual foot shifts by exactly the green-to-magenta/blue crop displacement.
	# After the selected 160Ãƒâ€”120 crop is removed, the cowboy remains in the same
	# safe on-screen presentation while the entire visible world shares the pan.
	var virtual_target_foot := home_foot + (_overscan_crop_origin() - OVERSCAN_REFERENCE_CROP_ORIGIN)
	if bool(controller.get("continuous_third_person_camera")):
		# Place feet high enough that the upright 48Ãƒâ€”64 cowboy is visible from hat
		# to boots at neutral/down look. The crop then supplies right-stick up/down
		# presentation without applying a special transform to the cowboy alone.
		virtual_target_foot = Vector2(VIEW_SIZE.x * 0.5, 112.0)
	var vertical_delta := virtual_target_foot.y - HORIZON_Y
	if vertical_delta <= 0.0001:
		return base_origin
	var target_depth := VIRTUAL_CAMERA_HEIGHT * FOCAL_LENGTH / vertical_delta
	if target_depth <= NEAR_CLIP:
		return base_origin
	var target_side := (virtual_target_foot.x - VIEW_SIZE.x * 0.5) * target_depth / FOCAL_LENGTH
	var player_world_position: Vector2 = controller._current_player_world_position()
	# Solve player = camera + right * side + forward * depth. This is a full
	# world-space camera translation, so all shared effects retain one transform.
	return player_world_position - right * target_side - forward * target_depth

func _template_camera_origin(forward: Vector2) -> Vector2:
	# Mirror Blender's Camera_Pivot/camera-child layout exactly: rotate around
	# the current cell centre while the level camera remains 0.49 cells behind
	# that pivot.  The original controller uses 0.46 for its sprite renderer;
	# that is intentionally not reused for authored coordinate-frame matching.
	var center := Vector2(controller.grid_position) + Vector2(0.5, 0.5)
	return center - forward.normalized() * TEMPLATE_CAMERA_REAR_OFFSET

func _runtime_camera_origin(forward: Vector2, right: Vector2) -> Vector2:
	# Stable poses use the Blender-calibrated camera.  The existing controller
	# only stores authored transition stage numbers, so this renderer turns those
	# stages into the matching camera positions before projecting walls.  Without
	# this offset, the coordinate image changed but the wall pass stayed frozen at
	# the source cell until the final grid-position snap.
	var origin := _template_camera_origin(forward)
	if int(controller.forward_step) != 0:
		var is_backward := String(controller.forward_transition_name) == "backward"
		# Backward playback shows the authored art in reverse (Fwd 2 then Fwd 1),
		# but its camera positions must still progress away from the source cell.
		# Convert the displayed stage back to chronological camera stage before
		# choosing the quarter/half distance.
		var chronological_stage := 3 - int(controller.forward_step) if is_backward else int(controller.forward_step)
		var forward_fraction := 0.25 if chronological_stage == 1 else 0.50
		if is_backward:
			forward_fraction = -forward_fraction
		return origin + forward * forward_fraction
	if int(controller.strafe_step) != 0:
		var chronological_stage := 4 - int(controller.strafe_step) if String(controller.strafe_transition_name) == "strafe_left" else int(controller.strafe_step)
		var strafe_fraction: float = [0.25, 0.50, 0.75][chronological_stage - 1]
		if String(controller.strafe_transition_name) == "strafe_left":
			strafe_fraction = -strafe_fraction
		return origin + right * strafe_fraction
	if diagonal_forward_active and diagonal_forward_source_cell.x > -900:
		var source_center := Vector2(diagonal_forward_source_cell) + Vector2(0.5, 0.5)
		var target_center := Vector2(diagonal_forward_target_cell) + Vector2(0.5, 0.5)
		return (source_center.lerp(target_center, _diagonal_forward_fraction())) - forward * TEMPLATE_CAMERA_REAR_OFFSET
	return _overscan_calibrated_camera_origin(origin, forward, right)


# runtime_camera_origin_for_current_pose: exposes the exact camera point used
# by runtime walls, floors, and ceilings. Character projection uses this during
# authored translation stages so opponents advance with the same camera instead
# of staying at the source-cell position until the final snap.
func runtime_camera_origin_for_current_pose() -> Vector2:
	if controller == null:
		return Vector2.ZERO
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	return _runtime_camera_origin(forward, right)


# runtime_project_world_point_for_current_pose: a shared bridge for players,
# pickups, projectiles, and impacts.  Its camera pose is exactly the pose used
# by the wall, floor, and ceiling quads for all authored transition frames.
func runtime_project_world_point_for_current_pose(world_position: Vector2, object_height := WORLD_ACTOR_HEIGHT, allow_protected_near_debug := false, protect_near_display := true) -> Dictionary:
	if controller == null:
		return {"visible": false}
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var origin := _runtime_camera_origin(forward, right)
	var local := _to_view(world_position, origin, forward, right)
	var raw_depth := local.y
	# Keep the actor in the same forward-facing display volume as the local
	# player.  A body genuinely behind the camera should still be discarded.
	if raw_depth <= WORLD_ACTOR_NEAR_VISIBILITY_DEPTH and not allow_protected_near_debug:
		return {"visible": false, "view_depth": raw_depth, "view_side": local.x}
	# Keep world movement continuous.  Discrete LOD bands affect only the source
	# pixel grid; they must never make an opponent jog in place then lurch.
	var display_local := Vector2(local.x, maxf(raw_depth, WORLD_ACTOR_PROTECTED_DISPLAY_DEPTH) if protect_near_display else raw_depth) # Keep actors stable in the protected near cell, but let explicitly world-space effects continue through it.
	var walk_height: float = controller.town_walk_height(world_position)
	var feet := _project_view_point(display_local, walk_height)
	var head := _project_view_point(display_local, walk_height + object_height)
	var visual_depth := maxf(raw_depth - TEMPLATE_CAMERA_REAR_OFFSET, 0.0)
	var continuous_actor_height := maxf(absf(feet.y - head.y), 1.0)
	var actor_height := WORLD_ACTOR_LOD_MAX_HEIGHT if raw_depth <= WORLD_ACTOR_NEAREST_CELL_DEPTH else continuous_actor_height
	return {
		"visible": (allow_protected_near_debug or raw_depth >= WORLD_ACTOR_NEAR_VISIBILITY_DEPTH) and raw_depth <= _max_view_depth() + 0.75,
		"screen_x": feet.x,
		"feet_y": feet.y,
		"head_x": head.x,
		"head_y": head.y,
		"screen_y": (feet.y + head.y) * 0.5,
		"actor_height": actor_height,
		"continuous_actor_height": continuous_actor_height,
		"view_depth": raw_depth,
		"visual_depth": visual_depth,
		"view_side": local.x,
		"corridor_width": maxf(FOCAL_LENGTH / raw_depth, 1.0),
		"camera_origin": origin,
		"forward": forward,
		"right": right,
	}


# runtime_project_world_effect_point_for_current_pose: Projects a point-sized world effect through the live camera without the actor-only near-cell display clamp.
func runtime_project_world_effect_point_for_current_pose(world_position: Vector2) -> Dictionary:
	return runtime_project_world_point_for_current_pose(world_position, WORLD_ACTOR_HEIGHT, false, false) # Preserve the same camera, walls, and far clip while allowing a bullet/trail to cross the local cell continuously.


func _max_view_depth() -> float:
	return TOWN_MAX_DEPTH if controller.outdoor_town else MAX_DEPTH


# The three world-space planes share the same logical camera as the wall cage.
func _update_storefront_planes() -> void:
	_prepare_town_building_planes()
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var origin := _runtime_camera_origin(forward, right)
	var shops: Array[Resource] = controller.town_storefronts()
	var coffee_bounds := PackedVector4Array()
	var coffee_heights := PackedVector2Array()
	if shops.is_empty():
		coffee_bounds.resize(3)
		coffee_heights.resize(3)
	else:
		for rect in _storefront_plane_rects(shops[0]):
			coffee_bounds.append(_town_rect_vector(rect))
		coffee_heights = _storefront_plane_heights(shops[0])
	for index in shops.size():
		_update_storefront_instance_planes(shops[index], index, origin, forward, right, coffee_bounds, coffee_heights)
	_update_town_building_planes(origin, forward, right, coffee_bounds, coffee_heights)


func _storefront_plane_rects(style: Resource) -> Array[Rect2]:
	return [Rect2(style.FOOTPRINT).grow(0.025), style.floor_rect(), style.porch_rect()]


func _storefront_plane_heights(style: Resource) -> PackedVector2Array:
	var roof := Rect2(style.FOOTPRINT).grow(0.025)
	return PackedVector2Array([
		Vector2(style.roof_height(roof.position.y), style.roof_height(roof.end.y)),
		Vector2.ONE * float(style.porch_height),
		Vector2(style.AWNING_FRONT, style.AWNING_BACK),
	])


func _update_storefront_instance_planes(style: Resource, shop_index: int, origin: Vector2,
		forward: Vector2, right: Vector2, coffee_bounds: PackedVector4Array, coffee_heights: PackedVector2Array) -> void:
	var bounds := _storefront_plane_rects(style)
	var heights := _storefront_plane_heights(style)
	var first := shop_index * bounds.size()
	while storefront_planes.size() < first + bounds.size():
		var plane := ColorRect.new()
		plane.size = VIEW_SIZE
		plane.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plane.z_index = 3
		var material := ShaderMaterial.new()
		material.shader = STOREFRONT_PLANE_SHADER
		plane.material = material
		controller.environment_layer.add_child(plane)
		storefront_planes.append(plane)
		if storefront_planes.size() % 3 == 2:
			_apply_semantic_floor_ewa_tuning_to_material(material)
	for index in range(bounds.size()):
		var material := storefront_planes[first + index].material as ShaderMaterial
		var rect: Rect2 = bounds[index]
		_set_town_lighting(material)
		material.set_shader_parameter("bounds", Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y))
		material.set_shader_parameter("edge_heights", heights[index])
		material.set_shader_parameter("camera_origin", origin)
		material.set_shader_parameter("camera_forward", forward)
		material.set_shader_parameter("camera_right", right)
		material.set_shader_parameter("projection_center", Vector2(VIEW_SIZE.x * 0.5, HORIZON_Y) + _overscan_projection_offset())
		material.set_shader_parameter("canvas_size", VIEW_SIZE)
		material.set_shader_parameter("focal_length", FOCAL_LENGTH)
		material.set_shader_parameter("camera_height", VIRTUAL_CAMERA_HEIGHT)
		material.set_shader_parameter("far_depth", _max_view_depth())
		material.set_shader_parameter("metal", index != 1)
		material.set_shader_parameter("show_town_ground_grid", controller.show_town_ground_grid)
		if index == 1:
			_set_plane_dither_parameters(material)
			var use_mips := integer_uv_scale_snap_enabled and gpu_floor_mip_texture != null
			material.set_shader_parameter("floor_texture", gpu_floor_mip_texture if use_mips else floor_source_texture)
			material.set_shader_parameter("floor_texture_size", Vector2(floor_source_texture.get_size()))
			material.set_shader_parameter("use_floor_mips", use_mips)
			material.set_shader_parameter("use_semantic_floor_material", semantic_floor_material_enabled and active_floor_texture_label == "WoodFloor2")
		material.set_shader_parameter("facade_y", float(style.FOOTPRINT.position.y))
		material.set_shader_parameter("floor_door_opening", Vector2(style.FOOTPRINT.end.x - style.FRONT_DOOR.y, style.FOOTPRINT.end.x - style.FRONT_DOOR.x))
		if controller.generated_town != null and index == 1:
			var swing := absf(float(controller.storefront_open_doors.get(style.instance_prefix + "front", 0.0)))
			material.set_shader_parameter("floor_door_open_fraction", swing)
		material.set_shader_parameter("roof_rib_count", float(style.roof_rib_count))
		material.set_shader_parameter("roof_rib_contrast", style.roof_rib_contrast)
		material.set_shader_parameter("roof_top_light", style.roof_top_light)
		material.set_shader_parameter("roof_rust_color", style.roof_rust_color)
		material.set_shader_parameter("ledge_shadow", style.ledge_shadow)
		material.set_shader_parameter("surface_color", style.roof_color)
		if shop_index > 0:
			material.set_shader_parameter("use_coffee_plane_occlusion", true)
			material.set_shader_parameter("coffee_plane_bounds", coffee_bounds)
			material.set_shader_parameter("coffee_plane_heights", coffee_heights)
		material.set_shader_parameter("town_ceiling_height", WALL_HEIGHT)
		material.set_shader_parameter("town_variant_plane_bounds", town_variant_plane_bounds)
		material.set_shader_parameter("town_variant_plane_heights", town_variant_plane_heights)
		material.set_shader_parameter("town_variant_plane_count", town_plane_occluder_count)



func _town_rect_vector(rect: Rect2) -> Vector4:
	return Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y)


func _prepare_town_building_planes() -> void:
	if not town_variant_plane_specs.is_empty():
		return
	for definition in controller.TOWN_BUILDINGS:
		var building: TownBuildingStyle = definition
		for spec in building.roof_planes():
			spec["style"] = building
			town_variant_plane_specs.append(spec)
			town_variant_plane_bounds.append(_town_rect_vector(spec["rect"]))
			var heights: Vector2 = spec["heights"]
			town_variant_plane_heights.append(Vector4(heights.x, heights.y, float(spec.get("slope_x", false)), 0.0))
	for shop: Resource in controller.town_storefronts().slice(1):
		var rects := _storefront_plane_rects(shop)
		var heights := _storefront_plane_heights(shop)
		for index in rects.size():
			town_variant_plane_bounds.append(_town_rect_vector(rects[index]))
			town_variant_plane_heights.append(Vector4(heights[index].x, heights[index].y, 0.0, 0.0))
	town_plane_occluder_count = town_variant_plane_bounds.size()
	town_variant_plane_bounds.resize(TownBuildingStyle.PLANE_LIMIT)
	town_variant_plane_heights.resize(TownBuildingStyle.PLANE_LIMIT)


func _bind_town_building_wall(material: ShaderMaterial, building: TownBuildingStyle, entry: Dictionary) -> void:
	var origin: Vector2 = entry["camera_origin"]
	var lot := Rect2(building.footprint)
	var text_bits := PackedInt32Array()
	for character in building.sign_text.to_upper().left(16):
		text_bits.append(_town_glyph(character))
	text_bits.resize(16)
	material.set_shader_parameter("town_variant_bounds", _town_rect_vector(lot))
	material.set_shader_parameter("town_variant_form", Vector4(building.eave, building.rise, building.facade_height, building.direction()))
	material.set_shader_parameter("town_variant_porch", Vector4(building.frontage(), building.porch_depth, building.door_x(), building.awning_heights().x if building.faces_south else building.awning_heights().y))
	material.set_shader_parameter("town_variant_options", Vector3(float(building.second_story), float(building.balcony), float(building.framed_sign)))
	var corner_width := building.porch_post_width() if building.blueprint_gable else building.CORNER_POST_WIDTH
	material.set_shader_parameter("town_variant_support", Vector2(corner_width, building.FLOOR_APRON_BOTTOM))
	material.set_shader_parameter("town_porch_awning_shadow", building.porch_awning_shadow)
	if int(entry["variant"]["role"]) in [4, 5]:
		_bind_town_support_boxes(material, building)
	material.set_shader_parameter("town_wallpaper", building.wallpaper)
	material.set_shader_parameter("town_variant_timber", building.timber)
	material.set_shader_parameter("town_variant_board", building.sign_board)
	material.set_shader_parameter("town_variant_ink", building.sign_ink)
	material.set_shader_parameter("town_variant_sign_rect", _town_rect_vector(building.sign_bounds()))
	material.set_shader_parameter("town_variant_glyphs", text_bits)
	material.set_shader_parameter("town_variant_glyph_count", mini(building.sign_text.length(), 16))
	material.set_shader_parameter("town_variant_outside", not lot.has_point(origin))
	var kit: TownCoffeeKit = building.coffee_kit
	var door_gap := building.door_half_width()
	var door_center := building.door_x()
	if kit != null:
		var variant: Dictionary = entry["variant"]
		door_gap = door_gap if variant.has("door_center") else 0.0
		door_center = variant.get("door_center", 0.0)
	material.set_shader_parameter("town_variant_generated", kit != null)
	material.set_shader_parameter("town_variant_shed_roof", kit != null and not building.blueprint_gable)
	material.set_shader_parameter("town_gable_blueprint", building.blueprint_gable)
	if building.blueprint_gable:
		material.set_shader_parameter("town_gable_outline", kit.gable_outline)
		material.set_shader_parameter("town_gable_roof_metal", building.metal)
		material.set_shader_parameter("town_gable_room_view", lot.has_point(origin) or lot.has_point(controller._current_player_world_position()))
		material.set_shader_parameter("town_gable_joinery", Vector2(kit.gable_door_sill, kit.gable_frame_width))
		material.set_shader_parameter("town_gable_siding_profile", kit.gable_siding_profile)
		material.set_shader_parameter("town_gable_lining_drop", kit.gable_lining_drop)
	material.set_shader_parameter("town_variant_door_center", door_center)
	material.set_shader_parameter("town_variant_opening", Vector2(door_gap, building.exterior_door_top()))
	var bounds := PackedVector4Array()
	var broken_mask := 0
	var role: int = entry["variant"]["role"]
	var face := "front"
	if role == 3:
		face = "west" if is_equal_approx(Vector2(entry["world_a"]).x, lot.position.x) else "east"
	if kit == null:
		var windows: Array[Rect2] = []
		if role == 1 or role == 3:
			windows = building.ground_windows(face)
		for window in windows:
			var index := bounds.size()
			bounds.append(_town_rect_vector(window))
			if controller.town_broken_windows.has(building.window_id(index, face)):
				broken_mask |= 1 << index
	else:
		var physical_key: String = controller._physical_edge_key(entry["world_a"], entry["world_b"])
		var pane: Dictionary = controller.town_window_edges.get(physical_key, {})
		if not pane.is_empty():
			var panes: Array = [pane]
			panes.append_array(pane.get("more", []))
			for window: Dictionary in panes:
				var index := bounds.size()
				bounds.append(_town_rect_vector(window["rect"]))
				if controller.town_broken_windows.has(window["id"]):
					broken_mask |= 1 << index
	material.set_shader_parameter("town_variant_window_count", bounds.size())
	bounds.resize(2)
	material.set_shader_parameter("town_variant_windows", bounds)
	material.set_shader_parameter("town_variant_broken_windows", broken_mask)
	material.set_shader_parameter("town_variant_window_trim", TownBuildingStyle.WINDOW_TRIM if kit == null else kit.window_trim)
	material.set_shader_parameter("town_variant_front_view", (origin.y - building.frontage()) * building.direction() > 0.0)


# Five rows of five bits, top to bottom. Adjacent cells are joined in the shader.
func _town_glyph(character: String) -> int:
	const GLYPHS := {
		"A": 0b1111110001111111000110001, "B": 0b1111110001111101000111111,
		"C": 0b1111110000100001000011111, "D": 0b1111010001100011000111110,
		"E": 0b1111110000111101000011111, "F": 0b1111110000111101000010000,
		"G": 0b1111110000101111000111111, "H": 0b1000110001111111000110001,
		"I": 0b1111100100001000010011111, "J": 0b0011100010000101001011110,
		"K": 0b1000110010111001001010001, "L": 0b1000010000100001000011111,
		"M": 0b1000111011101011000110001, "N": 0b1000111001101011001110001,
		"O": 0b0111010001100011000101110, "P": 0b1111110001111111000010000,
		"Q": 0b0111010001100011001101111, "R": 0b1111110001111101001010001,
		"S": 0b1111110000111110000111111, "T": 0b1111100100001000010000100,
		"U": 0b1000110001100011000111111, "V": 0b1000110001100010101000100,
		"W": 0b1000110001101011101110001, "X": 0b1000101010001000101010001,
		"Y": 0b1000101010001000010000100, "Z": 0b1111100010001000100011111,
	}
	return GLYPHS.get(character, 0)


func _bind_gable_porch_wall_occlusion(material: ShaderMaterial, building: TownBuildingStyle, origin: Vector2) -> void:
	var room := Rect2(building.footprint)
	var frontage := building.frontage()
	var looking_from_room := (origin.y - frontage) * building.direction() < 0.0
	var room_view := room.has_point(origin) or room.has_point(controller._current_player_world_position())
	var lintel := maxf(building.exterior_door_top(), building.coffee_kit.gable_window.end.y)
	material.set_shader_parameter("gable_porch_behind_wall", looking_from_room and room_view)
	material.set_shader_parameter("gable_porch_wall", Vector4(frontage, lintel, room.position.x, room.end.x))


func _update_town_building_planes(origin: Vector2, forward: Vector2, right: Vector2, coffee_bounds: PackedVector4Array, coffee_heights: PackedVector2Array) -> void:
	_prepare_town_building_planes()
	while town_variant_planes.size() < town_variant_plane_specs.size():
		var plane := ColorRect.new()
		plane.size = VIEW_SIZE
		plane.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plane.z_index = 3
		var material := ShaderMaterial.new()
		material.shader = STOREFRONT_PLANE_SHADER
		var spec: Dictionary = town_variant_plane_specs[town_variant_planes.size()]
		if spec.get("porch_deck", false):
			var building: TownBuildingStyle = spec["style"]
			var rails := PackedVector4Array()
			material.set_shader_parameter("deck_rail_shadow_plumb", building.blueprint_gable)
			for span in building.porch_rail_spans():
				var a: Vector2 = span["a"]
				var b: Vector2 = span["b"]
				if a.distance_to(b) < 0.145:
					continue
				var rail_width := building.porch_post_width() if building.blueprint_gable else building.RAIL_WIDTH
				var half_width := (b - a).orthogonal().normalized().abs() * rail_width * 0.5
				var lower := a.min(b) - half_width
				var upper := a.max(b) + half_width
				rails.append(Vector4(lower.x, lower.y, upper.x, upper.y))
			material.set_shader_parameter("deck_rail_count", rails.size())
			rails.resize(4)
			material.set_shader_parameter("deck_rails", rails)
			material.set_shader_parameter("deck_rail_rise", building.porch_rail_top() - building.FLOOR_HEIGHT)
			if building.blueprint_gable:
				var feet := PackedVector4Array()
				for member in building.porch_members():
					var bottom: float = member["bottom"]
					var top: float = member["variant"]["top"]
					if bottom > building.FLOOR_HEIGHT || top < building.FLOOR_HEIGHT + 0.12:
						continue
					var a: Vector2 = member["a"]
					var b: Vector2 = member["b"]
					var half_width := (b - a).orthogonal().normalized().abs() * float(member["thickness"]) * 0.5
					var lower := a.min(b) - half_width
					var upper := a.max(b) + half_width
					feet.append(Vector4(lower.x, lower.y, upper.x, upper.y))
				material.set_shader_parameter("deck_foot_count", mini(feet.size(), building.SUPPORT_LIMIT))
				feet.resize(building.SUPPORT_LIMIT)
				material.set_shader_parameter("deck_feet", feet)
		plane.material = material
		controller.environment_layer.add_child(plane)
		town_variant_planes.append(plane)
		_apply_semantic_floor_ewa_tuning_to_material(material)
	for index in town_variant_plane_specs.size():
		var spec := town_variant_plane_specs[index]
		var building: TownBuildingStyle = spec["style"]
		var plane := town_variant_planes[index]
		var material := plane.material as ShaderMaterial
		var rect: Rect2 = spec["rect"]
		_set_town_lighting(material)
		material.set_shader_parameter("bounds", town_variant_plane_bounds[index])
		material.set_shader_parameter("edge_heights", spec["heights"])
		material.set_shader_parameter("slope_along_x", spec.get("slope_x", false))
		material.set_shader_parameter("camera_origin", origin)
		material.set_shader_parameter("camera_forward", forward)
		material.set_shader_parameter("camera_right", right)
		material.set_shader_parameter("projection_center", Vector2(VIEW_SIZE.x * 0.5, HORIZON_Y) + _overscan_projection_offset())
		material.set_shader_parameter("canvas_size", VIEW_SIZE)
		material.set_shader_parameter("focal_length", FOCAL_LENGTH)
		material.set_shader_parameter("camera_height", VIRTUAL_CAMERA_HEIGHT)
		material.set_shader_parameter("far_depth", _max_view_depth())
		material.set_shader_parameter("metal", not spec.get("wood", false))
		material.set_shader_parameter("show_town_ground_grid", controller.show_town_ground_grid)
		if bool(spec.get("wood", false)):
			_bind_town_support_boxes(material, building)
		material.set_shader_parameter("facade_y", building.frontage())
		material.set_shader_parameter("floor_inward", -building.direction())
		material.set_shader_parameter("porch_deck_depth", building.porch_depth)
		material.set_shader_parameter("porch_deck_shadow", building.porch_deck_shadow)
		material.set_shader_parameter("floor_door_opening", Vector2(building.door_x() - building.door_half_width(), building.door_x() + building.door_half_width()))
		if controller.generated_town != null and spec.get("wood", false):
			var swing := 0.0
			for door in building.exterior_door_cells():
				if door.w == int(building.direction()):
					swing = absf(float(controller.storefront_open_doors.get("exterior_%s" % door, 0.0)))
					break
			material.set_shader_parameter("floor_door_open_fraction", swing)
		var ribs := (rect.size.y if spec.get("slope_x", false) else rect.size.x) * 17.0
		if building.blueprint_gable:
			ribs = float(building.coffee_kit.gable_roof_ribs)
		material.set_shader_parameter("roof_rib_count", ribs)
		material.set_shader_parameter("roof_rib_contrast", 0.27)
		material.set_shader_parameter("roof_top_light", spec.get("light", 1.0))
		if building.blueprint_gable:
			material.set_shader_parameter("gable_roof_ink", building.coffee_kit.gable_outline)
			material.set_shader_parameter("ink_gable_awning", spec.get("gable_awning", false))
			if spec.get("gable_awning", false):
				_bind_gable_porch_wall_occlusion(material, building, origin)
		if building.blueprint_gable and spec.get("slope_x", false):
			var kit := building.coffee_kit
			var room := Rect2(building.footprint)
			material.set_shader_parameter("gable_room_bounds", _town_rect_vector(room))
			material.set_shader_parameter("gable_room_view", room.has_point(origin) or room.has_point(controller._current_player_world_position()))
			material.set_shader_parameter("gable_ceiling_heights", Vector2(building.eave, building.eave + building.rise) - Vector2.ONE * kit.gable_lining_drop)
			material.set_shader_parameter("gable_rafter_positions", kit.gable_rafter_positions)
			material.set_shader_parameter("gable_rafter_section", kit.gable_rafter_section)
			material.set_shader_parameter("gable_ceiling_wood", kit.gable_ceiling_wood)
			material.set_shader_parameter("gable_ceiling_timber", kit.gable_ceiling_timber)
		material.set_shader_parameter("roof_rust_color", building.metal.lerp(Color("#835c40"), 0.48))
		material.set_shader_parameter("ledge_shadow", 0.40)
		material.set_shader_parameter("surface_color", building.metal)
		material.set_shader_parameter("town_variant_plane_bounds", town_variant_plane_bounds)
		material.set_shader_parameter("town_variant_plane_heights", town_variant_plane_heights)
		material.set_shader_parameter("town_variant_plane_count", town_plane_occluder_count)
		material.set_shader_parameter("town_ceiling_height", WALL_HEIGHT)
		material.set_shader_parameter("town_variant_plane_index", index)
		material.set_shader_parameter("coffee_plane_bounds", coffee_bounds)
		material.set_shader_parameter("coffee_plane_heights", coffee_heights)
		if spec.get("wood", false):
			_set_plane_dither_parameters(material)
			var use_mips := integer_uv_scale_snap_enabled and gpu_floor_mip_texture != null
			material.set_shader_parameter("floor_texture", gpu_floor_mip_texture if use_mips else floor_source_texture)
			material.set_shader_parameter("floor_texture_size", Vector2(floor_source_texture.get_size()))
			material.set_shader_parameter("use_floor_mips", use_mips)
			material.set_shader_parameter("use_semantic_floor_material", semantic_floor_material_enabled and active_floor_texture_label == "WoodFloor2")


func _set_town_lighting(material: ShaderMaterial) -> void:
	if controller.outdoor_town:
		material.set_shader_parameter("use_town_lighting", true)
		material.set_shader_parameter("town_roof_bounds", town_roof_bounds)
		material.set_shader_parameter("town_ceiling_mask", town_ceiling_mask)
		material.set_shader_parameter("use_town_room_shading",
			controller.generated_town != null and controller.town_room_shading_enabled)


func town_outdoor_depth(origin: Vector2, target: Vector2, depth: float) -> float:
	if town_roof_bounds.is_empty():
		return 0.0
	var delta := target - origin
	var covered := 0.0
	for bounds in town_roof_bounds:
		var enter := 0.0
		var exit := 1.0
		for axis in range(2):
			if absf(delta[axis]) < 0.00001:
				if origin[axis] <= bounds[axis] or origin[axis] >= bounds[axis + 2]:
					exit = 0.0
			else:
				var a := (bounds[axis] - origin[axis]) / delta[axis]
				var b := (bounds[axis + 2] - origin[axis]) / delta[axis]
				enter = maxf(enter, minf(a, b))
				exit = minf(exit, maxf(a, b))
		covered += maxf(exit - enter, 0.0)
	return depth * clampf(1.0 - covered, 0.0, 1.0)


func _daylight_color(color: Color, depth: float) -> Color:
	if depth <= 0.85:
		return color
	# Match coordinate_frame_daylight.gdshaderinc in the CPU painter.
	var dust := 1.0 - exp(-maxf(depth - 0.85, 0.0) * 0.16)
	var luma := color.r * 0.299 + color.g * 0.587 + color.b * 0.114
	var neutral := Color(luma, luma, luma, color.a)
	var horizon := Color(218.0 / 255.0, 171.0 / 255.0, 109.0 / 255.0, color.a)
	return color.lerp(neutral, dust * 0.14).lerp(horizon, dust)


func _depth_light(depth: float) -> float:
	# Deep extra bands make the extended sixth-cell combat test visibly recede before the 5.5 depth clip.
	if depth < 1.35: return 1.0
	if depth < 2.5: return 0.78
	if depth < 3.8: return 0.56
	if depth < 4.8: return 0.36
	if depth < 5.2: return 0.22
	return 0.10

func _inverse_homography(p00: Vector2, p10: Vector2, p11: Vector2, p01: Vector2) -> Array[Vector3]:
	var dx1 := p10.x - p11.x
	var dx2 := p01.x - p11.x
	var dx3 := p00.x - p10.x + p11.x - p01.x
	var dy1 := p10.y - p11.y
	var dy2 := p01.y - p11.y
	var dy3 := p00.y - p10.y + p11.y - p01.y
	var determinant := dx1 * dy2 - dx2 * dy1
	if absf(determinant) < 0.00001:
		return []
	var g := (dx3 * dy2 - dx2 * dy3) / determinant
	var h := (dx1 * dy3 - dx3 * dy1) / determinant
	var a := p10.x - p00.x + g * p10.x
	var b := p01.x - p00.x + h * p01.x
	var c := p00.x
	var d := p10.y - p00.y + g * p10.y
	var e := p01.y - p00.y + h * p01.y
	var f := p00.y
	var det := a * (e - f * h) - b * (d - f * g) + c * (d * h - e * g)
	if absf(det) < 0.00001:
		return []
	return [
		Vector3((e - f * h) / det, (c * h - b) / det, (b * f - c * e) / det),
		Vector3((f * g - d) / det, (a - c * g) / det, (c * d - a * f) / det),
		Vector3((d * h - e * g) / det, (b * g - a * h) / det, (a * e - b * d) / det),
	]

func _pose_key() -> String:
	if int(controller.turn_step) == 1: return "turn NÃ¢â€ â€™22.5Ã‚Â°"
	if int(controller.turn_step) == 2: return "turn NE 45Ã‚Â°"
	if int(controller.turn_step) == 3: return "turn NEÃ¢â€ â€™66.5Ã‚Â°"
	if int(controller.forward_step) == 1: return "forward quarter"
	if int(controller.forward_step) == 2: return "forward half"
	if int(controller.strafe_step) == 1: return "strafe quarter"
	if int(controller.strafe_step) == 2: return "strafe half"
	if int(controller.strafe_step) == 3: return "strafe three-quarter"
	return "stable"

func _coordinate_frame_for_current_pose() -> Dictionary:
	# These frames describe the screen-relative camera pose, not a particular
	# world compass direction.  One cardinal (N) and one diagonal (NE) template
	# therefore cover the equivalent screen pose in every compass rotation.
	# Local-left motion reuses the right-stride drawing mirrored horizontally.
	var flip_h := false
	if int(controller.turn_step) == 1:
		flip_h = int(controller.turn_45_direction) < 0
		return {"path": TEMPLATE_ROOT + "coord_turn_n_22p5.png", "flip_h": flip_h}
	if int(controller.turn_step) == 3:
		flip_h = int(controller.turn_45_direction) < 0
		return {"path": TEMPLATE_ROOT + "coord_turn_ne_66p5.png", "flip_h": flip_h}

	# Step 2 is the stable mobile diagonal camera, not an interruption of
	# movement.  Let it select its own authored forward/strafe coordinate frames.
	var diagonal := int(controller.turn_45_direction) != 0 and int(controller.turn_step) == 2
	if int(controller.forward_step) == 1:
		return {"path": TEMPLATE_ROOT + ("coord_ne_forward_quarter.png" if diagonal else "coord_n_forward_quarter.png"), "flip_h": false}
	if int(controller.forward_step) == 2:
		return {"path": TEMPLATE_ROOT + ("coord_ne_forward_half.png" if diagonal else "coord_n_forward_half.png"), "flip_h": false}
	if diagonal:
		var diagonal_transition_frame := _diagonal_transition_frame_name()
		if not diagonal_transition_frame.is_empty():
			return {"path": TEMPLATE_ROOT + diagonal_transition_frame, "flip_h": diagonal_transition_flip_h}
	if int(controller.strafe_step) != 0:
		flip_h = String(controller.strafe_transition_name) == "strafe_left"
		var stage_name: String = ["", "quarter", "half", "three_quarter"][int(controller.strafe_step)]
		var prefix := "coord_ne_right_se_" if diagonal else "coord_n_strafe_east_"
		return {"path": TEMPLATE_ROOT + prefix + stage_name + ".png", "flip_h": flip_h}
	return {"path": TEMPLATE_ROOT + ("coord_ne_stable.png" if diagonal else "coord_n_stable.png"), "flip_h": false}

func _diagonal_transition_frame_name() -> String:
	# Diagonal movement crosses real grid edges continuously, so the controller
	# has no authored phase state to select a coordinate frame.  Watch one actual
	# cell change and use the Blender capture that matches its path.  The NE-east
	# set is mirrored for NE-north (and, after the camera-basis rotation, for the
	# equivalent adjacent-cardinal move from every other diagonal view).
	if not diagonal_forward_active:
		return ""
	var prefix := "coord_ne_forward_" if diagonal_transition_kind == "forward" else "coord_ne_east_"
	if diagonal_forward_clock < DIAGONAL_FRAME_SECONDS:
		return prefix + "quarter.png"
	if diagonal_forward_clock < DIAGONAL_FRAME_SECONDS * 2.0:
		return prefix + "half.png"
	if diagonal_forward_clock < DIAGONAL_FRAME_SECONDS * 3.0:
		return prefix + "three_quarter.png"
	return ""

func _diagonal_forward_fraction() -> float:
	if not diagonal_forward_active:
		return 0.0
	if diagonal_forward_clock < DIAGONAL_FRAME_SECONDS:
		return 0.25
	if diagonal_forward_clock < DIAGONAL_FRAME_SECONDS * 2.0:
		return 0.50
	return 0.75

func _update_diagonal_forward_animation(delta: float) -> void:
	var diagonal := int(controller.turn_45_direction) != 0 and int(controller.turn_step) == 2
	if not diagonal:
		diagonal_forward_clock = 0.0
		diagonal_forward_active = false
		diagonal_transition_kind = ""
		diagonal_transition_flip_h = false
		diagonal_forward_cell = controller.grid_position
		return
	if diagonal_forward_cell.x < -900:
		diagonal_forward_cell = controller.grid_position
		return
	# A captured transition belongs to one actual diagonal-view cell crossing,
	# never the duration of a held stick.  This covers both a true diagonal move
	# and the previously missing single-cardinal move to either side of a diagonal
	# view (for example NE -> E and NE -> N).
	var crossed_cells: Vector2i = controller.grid_position - diagonal_forward_cell
	if abs(crossed_cells.x) == 1 and abs(crossed_cells.y) == 1:
		diagonal_forward_source_cell = diagonal_forward_cell
		diagonal_forward_target_cell = controller.grid_position
		diagonal_forward_clock = 0.0
		diagonal_forward_active = true
		diagonal_transition_kind = "forward"
		diagonal_transition_flip_h = false
		diagonal_forward_cell = controller.grid_position
	elif crossed_cells != Vector2i.ZERO:
		# The Blender NE-east capture supplies one adjacent cardinal path.  Its
		# mirror supplies the other: classify the world edge using the active
		# camera-right vector instead of hard-coding N/E, so all four diagonals use
		# the same authored image pair correctly.
		diagonal_forward_source_cell = diagonal_forward_cell
		diagonal_forward_target_cell = controller.grid_position
		diagonal_forward_clock = 0.0
		diagonal_forward_active = true
		diagonal_transition_kind = "east"
		diagonal_transition_flip_h = Vector2(crossed_cells).dot(controller._view_right_vector()) < 0.0
		diagonal_forward_cell = controller.grid_position
	if diagonal_forward_active:
		diagonal_forward_clock += delta
		if diagonal_forward_clock >= DIAGONAL_FRAME_SECONDS * 3.0:
			diagonal_forward_active = false
			diagonal_forward_clock = 0.0
			diagonal_transition_kind = ""
			diagonal_transition_flip_h = false

func _update_coordinate_background() -> void:
	if controller.outdoor_town:
		var sky_material := runtime_black_backdrop.material as ShaderMaterial
		sky_material.set_shader_parameter("projection_center", Vector2(VIEW_SIZE.x * 0.5, HORIZON_Y) + _overscan_projection_offset())
		var forward: Vector2 = controller._view_forward_vector()
		var right: Vector2 = controller._view_right_vector()
		sky_material.set_shader_parameter("camera_origin", _runtime_camera_origin(forward, right))
		sky_material.set_shader_parameter("camera_forward", forward)
		sky_material.set_shader_parameter("camera_right", right)
		sky_material.set_shader_parameter("camera_turn", atan2(forward.x, -forward.y) / TAU + 0.35)
		coordinate_background.visible = false
		coordinate_screen_overlay.visible = false
		return
	# Public gameplay uses procedural surfaces; coordinate guides are local diagnostics.
	if OS.has_feature("web") or bool(get_tree().get_meta("grudge_public_build", false)):
		coordinate_background.visible = false
		coordinate_screen_overlay.visible = false
		return
	var frame := _coordinate_frame_for_current_pose()
	var path := String(frame["path"])
	var use_overscan_sheet := coordinate_overscan_test_enabled and path.ends_with("coord_n_stable.png")
	if use_overscan_sheet:
		path = OVERSCAN_STABLE_PATH
	var texture := _template_texture(path)
	# Retain the last valid coordinate image for the fraction of a frame during
	# any import/load delay.  A pose transition must never flash the blank legacy
	# playfield between authored coordinate images.
	if texture != null:
		coordinate_background.texture = texture
		coordinate_screen_overlay.texture = texture
	coordinate_background.flip_h = bool(frame["flip_h"])
	coordinate_screen_overlay.flip_h = bool(frame["flip_h"])
	coordinate_background.region_enabled = use_overscan_sheet
	coordinate_screen_overlay.region_enabled = use_overscan_sheet
	if use_overscan_sheet:
		coordinate_background.region_rect = Rect2(_overscan_crop_origin(), VIEW_SIZE)
		coordinate_screen_overlay.region_rect = Rect2(_overscan_crop_origin(), VIEW_SIZE)
	var player_is_inside_playable_map: bool = controller != null and controller._is_open_cell(controller.grid_position)
	# The coordinate sheet is calibration/reference art, not an environmental
	# surface. The live floor, ceiling, and wall passes own every in-map pixel;
	# leaving the overscan sheet visible behind them leaked its blue/red/green
	# guide pixels through distant gaps that must read as darkness.
	coordinate_background.visible = coordinate_background.texture != null and not player_is_inside_playable_map
	coordinate_screen_overlay.visible = coordinate_screen_overlay_debug_enabled and coordinate_screen_overlay.texture != null


# set_coordinate_screen_overlay_debug_enabled: Controls a true screen-blend
# overlay. Black guide pixels leave the game untouched; brighter source pixels
# progressively brighten the already-rendered game view.
func set_coordinate_screen_overlay_debug_enabled(enabled: bool) -> void:
	coordinate_screen_overlay_debug_enabled = enabled
	if coordinate_screen_overlay != null:
		coordinate_screen_overlay.visible = enabled and coordinate_screen_overlay.texture != null

func _hide_legacy_environment() -> void:
	for item in legacy_environment_nodes:
		if is_instance_valid(item):
			item.visible = false

func _preload_coordinate_templates() -> void:
	for file_name in [
		"coord_n_stable_overscan.png",
		"coord_n_stable.png", "coord_n_forward_quarter.png", "coord_n_forward_half.png", "coord_n_forward_three_quarter.png", "coord_n_forward_next_cell.png",
		"coord_n_strafe_east_quarter.png", "coord_n_strafe_east_half.png", "coord_n_strafe_east_three_quarter.png", "coord_n_strafe_east_next_cell.png",
		"coord_n_diagonal_ne_quarter.png", "coord_n_diagonal_ne_half.png", "coord_n_diagonal_ne_three_quarter.png",
		"coord_ne_stable.png", "coord_ne_forward_quarter.png", "coord_ne_forward_half.png", "coord_ne_forward_three_quarter.png", "coord_ne_forward_next_cell.png",
		"coord_ne_right_se_quarter.png", "coord_ne_right_se_half.png", "coord_ne_right_se_three_quarter.png", "coord_ne_right_se_next_cell.png",
		"coord_ne_east_quarter.png", "coord_ne_east_half.png", "coord_ne_east_three_quarter.png", "coord_ne_east_next_cell.png",
		"coord_turn_n_22p5.png", "coord_turn_ne_66p5.png",
	]:
		var path: String = TEMPLATE_ROOT + String(file_name)
		var texture := load(path) as Texture2D
		if texture != null:
			template_textures[path] = texture

func _template_texture(path: String) -> Texture2D:
	var cached := template_textures.get(path) as Texture2D
	if cached != null:
		return cached
	# Do not leave a blank viewport if Godot's asynchronous import cache did not
	# populate this dictionary before a pose is first requested.
	var fallback := load(path) as Texture2D
	if fallback != null:
		template_textures[path] = fallback
	return fallback

func _update_debug_outlines(entries: Array[Dictionary]) -> void:
	_remove_environment_debug_node("CoordinateFrameQuadDebug")
	var cheat_wireframe := bool(controller.get("continuous_third_person_camera")) and bool(controller.get("walk_through_walls_cheat"))
	if not show_quad_outlines and not cheat_wireframe:
		return
	# Use only stock CanvasItems here.  The prior custom draw script could fail
	# while Godot was hot-reloading it, which made the Y diagnostic toggle able to
	# terminate the running game.  These child polygons/lines are equally clear
	# and have no runtime script state.
	var debug := Node2D.new()
	debug.name = "CoordinateFrameQuadDebug"
	debug.z_index = 61
	if show_quad_outlines:
		for entry in entries:
			var quad: PackedVector2Array = entry["quad"]
			var depth := float(entry["depth"])
			var light := clampf(1.0 - (depth - 0.3) / 5.3, 0.20, 1.0)
			var fill := Polygon2D.new()
			fill.polygon = quad
			fill.color = Color(0.03, 0.90 * light, 0.18 * light, 0.22)
			debug.add_child(fill)
			var outline := Line2D.new()
			outline.points = PackedVector2Array([quad[0], quad[1], quad[2], quad[3], quad[0]])
			outline.width = 1.0
			outline.default_color = Color(0.05, 0.95 * light, 0.25 * light, 0.78)
			outline.antialiased = false
			debug.add_child(outline)
	if bool(controller.get("continuous_third_person_camera")):
		# The texture renderer only has finite maze faces to outline.  The free
		# camera also needs a coordinate-frame cage outside that finite map so the
		# walk-through-walls cheat remains a useful projection diagnostic.
		_append_continuous_world_wireframe(debug)
	controller.environment_layer.add_child(debug)


# _update_world_footprint_view_debug: Draws each current floor-world item's
# one authoritative lime footprint in the actual camera projection.
func _update_world_footprint_view_debug() -> void:
	_remove_environment_debug_node("CoordinateFrameWorldFootprintsDebug")
	if controller == null or not bool(controller.get("show_world_footprints_debug")) or not controller.has_method("_world_occlusion_footprints"):
		return
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var origin := _runtime_camera_origin(forward, right)
	var debug := Node2D.new()
	debug.name = "CoordinateFrameWorldFootprintsDebug"
	debug.z_index = 62
	for footprint in controller.call("_world_occlusion_footprints"):
		var center := Vector2(footprint.get("position", Vector2.ZERO))
		var footprint_color := Color(0.30, 1.0, 0.38, 0.92)
		var radius := float(footprint.get("radius", 0.0))
		_append_world_footprint_camera_circle(debug, center, radius, footprint_color, origin, forward, right)
	controller.environment_layer.add_child(debug)


func _append_world_footprint_camera_circle(debug: Node2D, center: Vector2, radius: float, color: Color, origin: Vector2, forward: Vector2, right: Vector2) -> void:
	var line := Line2D.new()
	line.width = 1.0
	line.default_color = color
	line.antialiased = false
	for index in range(17):
		var world_point := center + Vector2(cos(TAU * float(index) / 16.0), sin(TAU * float(index) / 16.0)) * radius
		var local := _to_view(world_point, origin, forward, right)
		if local.y <= NEAR_CLIP:
			return
		line.add_point(_project_view_point(local, 0.012))
	debug.add_child(line)


# _update_camera_cutaway_view_debug: Draws the cutaway decision directly over
# the player view, including the floor-projected camera-to-sprite silhouette
# fan and the selected wall quads.
func _update_camera_cutaway_view_debug(entries: Array[Dictionary]) -> void:
	_remove_environment_debug_node("CoordinateFrameCameraCutawayDebug")
	if controller == null or not bool(controller.get("show_camera_cutaway_debug")):
		return
	var data := get_camera_cutaway_debug_data(_runtime_camera_origin(controller._view_forward_vector().normalized(), controller._view_right_vector().normalized()))
	if data.is_empty():
		return
	var debug := Node2D.new()
	debug.name = "CoordinateFrameCameraCutawayDebug"
	debug.z_index = 63
	_append_camera_cutaway_floor_fan(debug, data)
	var blocked_keys: Dictionary = data.get("blocked_keys", {})
	for entry in entries:
		if not blocked_keys.has(String(entry.get("edge_key", ""))):
			continue
		var quad: PackedVector2Array = entry.get("quad", PackedVector2Array())
		if quad.size() != 4:
			continue
		var fill := Polygon2D.new()
		fill.polygon = quad
		fill.color = Color(1.0, 0.05, 0.80, 0.07)
		debug.add_child(fill)
		var outline := Line2D.new()
		outline.points = PackedVector2Array([quad[0], quad[1], quad[2], quad[3], quad[0]])
		outline.width = 2.0
		outline.default_color = Color(1.0, 0.12, 0.86, 0.98)
		outline.antialiased = false
		debug.add_child(outline)
	controller.environment_layer.add_child(debug)


# _append_camera_cutaway_floor_fan: Projects the finite part of the exact
# camera-origin fan onto the rendered floor. The camera apex itself cannot be
# projected at depth zero, so the wedge begins at the normal near clip plane.
func _append_camera_cutaway_floor_fan(debug: Node2D, data: Dictionary) -> void:
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var origin := Vector2(data.get("camera_origin", Vector2.ZERO))
	var left_local := _to_view(Vector2(data.get("fan_left", origin)), origin, forward, right)
	var right_local := _to_view(Vector2(data.get("fan_right", origin)), origin, forward, right)
	if left_local.y <= NEAR_CLIP or right_local.y <= NEAR_CLIP:
		return
	var near_left := left_local * (NEAR_CLIP / left_local.y)
	var near_right := right_local * (NEAR_CLIP / right_local.y)
	var floor_height := 0.002
	var polygon := PackedVector2Array([
		_project_view_point(near_left, floor_height),
		_project_view_point(near_right, floor_height),
		_project_view_point(right_local, floor_height),
		_project_view_point(left_local, floor_height),
	])
	var fill := Polygon2D.new()
	fill.name = "CameraCutawayFloorFan"
	fill.polygon = polygon
	fill.color = Color(0.0, 0.90, 1.0, 0.14)
	debug.add_child(fill)
	var outline := Line2D.new()
	outline.points = PackedVector2Array([polygon[0], polygon[1], polygon[2], polygon[3], polygon[0]])
	outline.width = 1.25
	outline.default_color = Color(0.0, 1.0, 1.0, 0.92)
	outline.antialiased = false
	debug.add_child(outline)


# _append_continuous_world_wireframe: Draws the current camera's infinite
# projected grid cage, rather than replaying an authored PNG wireframe.  It is
# intentionally generated from the same origin/basis/projector as walls so it
# remains meaningful after yawing or walking beyond the textured maze.
func _append_continuous_world_wireframe(debug: Node2D) -> void:
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var origin := _runtime_camera_origin(forward, right)
	var anchor_x := floori(origin.x)
	var anchor_y := floori(origin.y)
	var world_min_x := anchor_x - 7
	var world_max_x := anchor_x + 8
	var world_min_y := anchor_y - 4
	var world_max_y := anchor_y + 10
	# Floor, ceiling, and vertical posts form the black-and-white vector room
	# even where there are no authored texture walls beyond the playable maze.
	for world_x in range(world_min_x, world_max_x + 1):
		_append_wire_segment(debug, Vector2(world_x, world_min_y), 0.0, Vector2(world_x, world_max_y), 0.0, Color(0.92, 0.95, 1.0, 0.78))
		_append_wire_segment(debug, Vector2(world_x, world_min_y), WALL_HEIGHT, Vector2(world_x, world_max_y), WALL_HEIGHT, Color(0.45, 0.52, 0.62, 0.52))
	for world_y in range(world_min_y, world_max_y + 1):
		_append_wire_segment(debug, Vector2(world_min_x, world_y), 0.0, Vector2(world_max_x, world_y), 0.0, Color(0.92, 0.95, 1.0, 0.78))
		_append_wire_segment(debug, Vector2(world_min_x, world_y), WALL_HEIGHT, Vector2(world_max_x, world_y), WALL_HEIGHT, Color(0.45, 0.52, 0.62, 0.52))
	for world_x in range(world_min_x, world_max_x + 1):
		for world_y in range(world_min_y, world_max_y + 1):
			_append_wire_segment(debug, Vector2(world_x, world_y), 0.0, Vector2(world_x, world_y), WALL_HEIGHT, Color(1.0, 1.0, 1.0, 0.66))


# _append_wire_segment: Adds only safely projectable portions of one wire.  A
# segment touching the near plane is skipped instead of becoming a giant line
# through the view; the neighboring grid segments still describe the room.
func _append_wire_segment(debug: Node2D, first_world: Vector2, first_height: float, second_world: Vector2, second_height: float, color: Color) -> void:
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var origin := _runtime_camera_origin(forward, right)
	var first_local := _to_view(first_world, origin, forward, right)
	var second_local := _to_view(second_world, origin, forward, right)
	if first_local.y <= NEAR_CLIP or second_local.y <= NEAR_CLIP:
		return
	if not _edge_can_be_seen(first_local, second_local):
		return
	var line := Line2D.new()
	line.points = PackedVector2Array([_project_view_point(first_local, first_height), _project_view_point(second_local, second_height)])
	line.width = 1.0
	line.default_color = color
	line.antialiased = false
	debug.add_child(line)

func _update_projection_point_debug() -> void:
	_remove_environment_debug_node("CoordinateFrameProjectionPoints")
	if not show_projection_points:
		return
	var frame := _coordinate_frame_for_current_pose()
	var expected := _red_control_points(_template_texture(String(frame["path"])))
	var forward: Vector2 = controller._view_forward_vector().normalized()
	var right: Vector2 = controller._view_right_vector().normalized()
	var camera_origin := _runtime_camera_origin(forward, right)
	var projected: Array[Vector2] = []
	var anchor_x := floori(camera_origin.x)
	var anchor_y := floori(camera_origin.y)
	for world_y in range(anchor_y - 2, anchor_y + 8):
		for world_x in range(anchor_x - 6, anchor_x + 7):
			var local := _to_view(Vector2(world_x, world_y), camera_origin, forward, right)
			for height in [0.0, 1.0]:
				var point := _project_view_point(local, height)
				if Rect2(Vector2(-4, -4), VIEW_SIZE + Vector2(8, 8)).has_point(point):
					projected.append(point)
	var debug = preload("res://scripts/coordinate_frame_point_debug.gd").new()
	debug.name = "CoordinateFrameProjectionPoints"
	debug.z_index = 62
	debug.expected_points = expected
	debug.projected_points = projected
	controller.environment_layer.add_child(debug)

func _remove_environment_debug_node(node_name: String) -> void:
	# There may be legacy duplicates from the earlier deferred-cleanup version.
	# Free every matching node immediately before another debug redraw is added.
	for child in controller.environment_layer.get_children():
		if child.name == node_name:
			child.free()

func _red_control_points(texture: Texture2D) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if texture == null:
		return result
	var image := texture.get_image()
	if image == null:
		return result
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel := image.get_pixel(x, y)
			if pixel.r > 0.7 and pixel.g < 0.35 and pixel.b < 0.35:
				result.append(Vector2(x, y))
	return result

func _render_signature() -> String:
	var continuous_world_position: Vector2 = controller._current_player_world_position() if controller.has_method("_current_player_world_position") else Vector2.ZERO
	var continuous_yaw := float(controller.get("continuous_camera_yaw")) if bool(controller.get("continuous_third_person_camera")) else 0.0
	return "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [controller.grid_position, controller.facing, controller.turn_step, controller.turn_45_direction, controller.forward_step, controller.forward_transition_name, controller.strafe_step, controller.strafe_transition_name, _diagonal_forward_fraction(), diagonal_forward_source_cell, diagonal_transition_kind, diagonal_transition_flip_h, controller.wall_edges.hash(), coordinate_overscan_test_enabled, _overscan_crop_origin(), continuous_world_position, continuous_yaw, bool(controller.get("walk_through_walls_cheat"))] + "|%s|%s|%s|%s|%s" % [controller.storefront_open_doors.hash(), controller.storefront_glass_broken, controller.storefront_window_vaulted, controller.town_broken_windows.hash(), controller.show_town_ground_grid]
