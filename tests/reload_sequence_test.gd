extends SceneTree

const Controller = preload("res://scripts/xybots_character_controller.gd")

func _initialize() -> void:
 var game = Controller.new()
 var state = {"pistol_ammo": 0, "machine_gun_ammo": 0}
 game._start_pistol_reload(state)
 assert(state.reload_frame == 1 and state.reload_phase == "open")
 var expected = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17]
 for frame in expected:
  game._advance_pistol_reload(state, float(state.reload_timer) + 0.001)
  assert(state.reload_frame == frame, "Expected frame %d got %d" % [frame, state.reload_frame])
 game._advance_pistol_reload(state, 0.19)
 assert(state.reload_phase == "close" and state.pistol_ammo == 6)
 game._advance_pistol_reload(state, 0.23)
 assert(state.reload_phase == "")
 state = {"pistol_ammo": 3, "machine_gun_ammo": 0}
 game._start_pistol_reload(state)
 assert(state.reload_frame == 8)
 game._advance_pistol_reload(state, 0.201)
 assert(state.reload_frame == 9 and state.reload_phase == "turn")
 state = {"pistol_ammo": 0, "machine_gun_ammo": 12}
 game._start_pistol_reload(state)
 assert(not state.has("reload_phase"))
 var expanded = {"player_index": 0, "pistol_ammo": 0, "pistol_capacity": 8}
 game._start_pistol_reload(expanded)
 while expanded.reload_phase != "":
  game._advance_pistol_reload(expanded, float(expanded.reload_timer) + 0.001)
  assert(expanded.reload_frame >= 1 and expanded.reload_frame <= 17)
  assert(ResourceLoader.exists("res://assets/UI/Reload/reload%d.png" % expanded.reload_frame), "Every intermediate reload frame must have artwork")
 assert(expanded.pistol_ammo == 8)
 game.wave_upgrades.ranks["permanent_dual"] = 1
 var dual = {"player_index": 0, "pistol_ammo": 8, "machine_gun_ammo": 0, "pistol_capacity": 8}
 game._start_pistol_reload(dual)
 while dual.reload_phase != "":
  game._advance_pistol_reload(dual, float(dual.reload_timer) + 0.001)
  assert(dual.reload_frame >= 1 and dual.reload_frame <= 17)
 assert(dual.machine_gun_ammo == 16)
 game.wave_upgrades.ranks.erase("permanent_dual")
 # Starting a partial reload above six rounds must also keep valid art.
 expanded.pistol_ammo = 7
 game._start_pistol_reload(expanded)
 while expanded.reload_phase != "":
  game._advance_pistol_reload(expanded, float(expanded.reload_timer) + 0.001)
  assert(expanded.reload_frame <= 17)
 assert(expanded.pistol_ammo == 8)
 game.wave_upgrades.ranks["speedload"] = 1
 expanded.pistol_ammo = 0
 game._start_pistol_reload(expanded)
 game._advance_pistol_reload(expanded, 0.21)
 assert(expanded.pistol_ammo == 8 and expanded.reload_phase == "bullet")
 game.free()
 print("Reload sequence checks passed")
 quit()
