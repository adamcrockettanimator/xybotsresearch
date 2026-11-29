extends RefCounted
class_name GeneratedTown

var size: Vector2i
var spawn: Vector2i
var spawn_facing: int
var street_center_y: float
var populate_pickups := true
var prototype: Resource
var prototype_copy: Resource
var buildings: Array[TownBuildingStyle] = []
var cover: Array[Dictionary] = []
var cover_walkways: PackedVector4Array = []
var benches: PackedVector2Array = []
var high_back_benches: Array[Dictionary] = []
var cactus_positions: PackedVector2Array = []
var grass_clumps: PackedVector4Array = []
var textured_exterior_ground := false
var dining: PackedVector2Array = []
