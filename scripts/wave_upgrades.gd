extends RefCounted

const CARDS := {
	"health": ["Bigger Heart", "+1 maximum heart and restore that heart.", true],
	"speed": ["Quick Feet", "+12% movement speed.", true],
	"ammo": ["Extra Chamber", "+1 capacity and loaded round per gun. Two-Gun Outlaw gains +2 total.", true],
	"interrupt": ["Quick Draw", "Press fire to interrupt a reload once a round is loaded.", false],
	"faster": ["Fast Hands", "Each reload step takes 20% less time.", true],
	"half_heal": ["Second Wind", "Restore half your maximum health, rounded up.", true],
	"full_heal": ["First Aid", "Restore all missing hearts.", true],
	"enemy_health": ["Field Medic", "Enemies drop health more often.", true],
	"enemy_gold": ["Bounty", "Enemies drop one extra gold.", true],
	"enemy_guns": ["Spoils of Battle", "Enemies drop dual pistols more often.", true],
	"prop_health": ["Hidden Medicine", "Breakable props drop health more often.", true],
	"prop_gold": ["Hidden Stash", "Breakable props drop one extra gold.", true],
	"prop_guns": ["Hidden Hardware", "Breakable props drop dual pistols more often.", true],
	"spread": ["Scattershot", "Fire one extra projectile in a spread for each round spent.", true],
	"auto": ["Semi-Auto", "Hold the trigger to keep firing through the magazine.", false],
	"permanent_dual": ["Two-Gun Outlaw", "Keep dual pistols for the run with 12 rounds to start. Weapon upgrades apply to both guns.", false],
	"infinite": ["Infinite Chamber", "Never reload the revolver or your Two-Gun Outlaw pistols.", false],
	"speedload": ["Speedloader", "The first inserted round fills the entire revolver.", false],
	"fire": ["Flaming Bullets", "Set enemies on fire and ignite breakable props until they break.", false],
	"regen": ["Recovery", "Regenerate one heart every 10 seconds while hurt.", false],
	"kill_heal": ["Heart Hunter", "Restore one heart each time you kill an enemy.", false],
	"kill_reload": ["Dead Man’s Reload", "Instantly refill your weapon on each kill.", false],
	"prop_respawn": ["Restocked", "Broken props return between waves when their spot is clear.", false],
	"prop_one_shot": ["Demolition Shot", "One bullet breaks any breakable prop it hits.", false],
	"roll_reload": ["Rolling Reload", "Starting a dodge roll instantly reloads your equipped gun or guns.", false],
	"roll_fire": ["Rolling Gunfire", "Fire at any point during a dodge roll.", false],
	"roll_break": ["Wrecking Roll", "Dodge rolling into a breakable prop smashes it.", false],
	"roll_speed": ["Quick Roll", "Roll 25% faster with the same seven invincible animation frames.", false],
	"roll_distance": ["Long Roll", "Dodge rolls cover 25% more distance.", false],
	"roll_invincible": ["Untouchable Roll", "Stay invincible through the entire dodge roll.", false],
	"roll_recovery": ["Quick Recovery", "Stand up two animation frames sooner after a dodge roll.", false],
	"ricochet": ["Ricochet", "Bullets bounce horizontally off walls, props, and enemies. Each rank adds one bounce.", true],
}

var ranks: Dictionary = {}


func rank(id: String) -> int:
	return int(ranks.get(id, 0))


func offer(health: int, maximum_health: int) -> Array[String]:
	var eligible: Array[String] = []
	var permanent_dual := rank("permanent_dual") > 0
	for id: String in CARDS:
		if not CARDS[id][2] and rank(id) > 0:
			continue
		if id in ["half_heal", "full_heal"] and health >= maximum_health:
			continue
		if permanent_dual and id in ["enemy_guns", "prop_guns"]:
			continue
		if rank("infinite") > 0 and id in ["ammo", "interrupt", "faster", "speedload", "kill_reload", "roll_reload"]:
			continue
		eligible.append(id)
	eligible.shuffle()
	return eligible.slice(0, 2)


static func labeled_upgrades(upgrades: Dictionary, empty_label: String) -> String:
	var entries := PackedStringArray()
	for id: String in upgrades:
		var rank := int(upgrades[id])
		var suffix := " ×%d" % rank if rank > 1 else ""
		entries.append((String(CARDS[id][0]) + suffix).replace(" ", "\u00a0"))
	return "   ".join(entries) if not entries.is_empty() else empty_label
