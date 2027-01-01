class_name Upgrades
extends RefCounted
## Roguelike upgrades and versus modifier cards.
##
## Solo / co-op: after every cleared wave the player picks one of three upgrade
## cards. Versus: after every round the losers pick one modifier card from
## three offers; the round winner gets no card. Every effect is a pure stat
## change on the local player, and the same card ids drive remote throws in
## multiplayer (the card list travels in the player state packet, so every peer
## spawns the attacker's snowball with the same size, damage and homing life).

const UPGRADE_IDS: Array[String] = [
	"big_homing", "long_homing", "all_homing", "heart", "damage", "resistance",
	"dash", "big_snowball", "speed", "rapid", "homing_charge",
	"second_wind", "quick_dash", "do_u_lift",
]

## Cards offered to the losers between versus rounds. `dash` and `all_homing`
## are solo upgrades: versus rounds keep the movement controls unchanged.
const VS_CARD_IDS: Array[String] = [
	"heart", "damage", "resistance", "big_snowball", "long_homing", "rapid", "speed", "homing_charge",
]

const CARDS := {
	"big_homing": {
		"name": "BIG HOMING SNOWBALL",
		"desc": "Homing snowballs are 45% bigger, hit +1 harder and fly 1.2 s longer.",
		"color": Color("c4b5fd"),
	},
	"long_homing": {
		"name": "LASTING HOMING",
		"desc": "Homing snowballs last 2.0 s longer and turn 25% sharper.",
		"color": Color("a78bfa"),
	},
	"all_homing": {
		"name": "ALL SNOWBALLS HOMING",
		"desc": "Every snowball you throw (tap, aim and lob) homes in on the nearest rival.",
		"color": Color("f472b6"),
	},
	"heart": {
		"name": "+1 HEART",
		"desc": "One more heart in your life bar and heal one heart now.",
		"color": Color("fb7185"),
	},
	"damage": {
		"name": "+1 DAMAGE",
		"desc": "Every snowball hit deals +1 damage.",
		"color": Color("fbbf24"),
	},
	"resistance": {
		"name": "+1 RESISTANCE",
		"desc": "Each hit you take deals 1 less damage (never less than 1).",
		"color": Color("38bdf8"),
	},
	"dash": {
		"name": "SWAP JUMP FOR DASH",
		"desc": "Double-tap A becomes a quick snow dash that slips through snowballs. No more jumping.",
		"color": Color("34d399"),
	},
	"big_snowball": {
		"name": "BIGGER SNOWBALLS",
		"desc": "All your snowballs are 25% bigger and easier to land.",
		"color": Color("e0f2fe"),
	},
	"speed": {
		"name": "QUICK BOOTS",
		"desc": "You move 12% faster.",
		"color": Color("fcd34d"),
	},
	"rapid": {
		"name": "QUICK THROWS",
		"desc": "Throw cooldowns are 25% shorter.",
		"color": Color("fda4af"),
	},
	"homing_charge": {
		"name": "FAST HOMING CHARGE",
		"desc": "The homing shot recharges 35% faster.",
		"color": Color("93c5fd"),
	},
	"second_wind": {
		"name": "SECOND WIND",
		"desc": "Heal one heart each time a wave upgrade picker opens.",
		"color": Color("86efac"),
	},
	"quick_dash": {
		"name": "QUICK DASH",
		"desc": "Your dash recharges 35% faster and lasts 25% longer (needs Dash).",
		"color": Color("5eead4"),
	},
	"do_u_lift": {
		"name": "DO U LIFT",
		"desc": "Tap A near a trash can or box to wear it as a shield. It blocks hits until it breaks; boxes are weaker and get wet from the snow.",
		"color": Color("fca5a5"),
	},
}


static func card_name(id: String) -> String:
	return str((CARDS.get(id, {}) as Dictionary).get("name", id.to_upper()))


static func card_desc(id: String) -> String:
	return str((CARDS.get(id, {}) as Dictionary).get("desc", ""))


static func card_color(id: String) -> Color:
	return (CARDS.get(id, {}) as Dictionary).get("color", Color("9fd8ff")) as Color


static func has_card(id: String) -> bool:
	return CARDS.has(id)


## Base stats with no upgrades.
static func base_stats() -> Dictionary:
	return {
		"max_hearts": Player.MAX_HEARTS,
		"snowball_damage": 1,
		"hit_resistance": 0,
		"dash_enabled": false,
		"all_homing": false,
		"homing_big": false,
		"homing_life_bonus": 0.0,
		"homing_turn_scale": 1.0,
		"homing_cooldown_scale": 1.0,
		"throw_cooldown_scale": 1.0,
		"move_speed_scale": 1.0,
		"snowball_radius_scale": 1.0,
		"dash_cooldown_scale": 1.0,
		"dash_duration_scale": 1.0,
		"lift_enabled": false,
	}


## Final stats for a list of picked card ids (in pick order).
static func compute(card_ids: Array) -> Dictionary:
	var stats := base_stats()
	for raw: Variant in card_ids:
		var id := str(raw)
		match id:
			"big_homing":
				stats["homing_big"] = true
			"long_homing":
				stats["homing_life_bonus"] = float(stats["homing_life_bonus"]) + 2.0
				stats["homing_turn_scale"] = minf(2.2, float(stats["homing_turn_scale"]) * 1.25)
			"all_homing":
				stats["all_homing"] = true
			"heart":
				stats["max_hearts"] = int(stats["max_hearts"]) + 1
			"damage":
				stats["snowball_damage"] = int(stats["snowball_damage"]) + 1
			"resistance":
				stats["hit_resistance"] = int(stats["hit_resistance"]) + 1
			"dash":
				stats["dash_enabled"] = true
			"big_snowball":
				stats["snowball_radius_scale"] = minf(2.6, float(stats["snowball_radius_scale"]) * 1.25)
			"speed":
				stats["move_speed_scale"] = minf(1.8, float(stats["move_speed_scale"]) * 1.12)
			"rapid":
				stats["throw_cooldown_scale"] = maxf(0.4, float(stats["throw_cooldown_scale"]) * 0.75)
			"homing_charge":
				stats["homing_cooldown_scale"] = maxf(0.35, float(stats["homing_cooldown_scale"]) * 0.65)
			"do_u_lift":
				stats["lift_enabled"] = true
	# Quick Dash only helps a kid who owns Dash: apply it after the full list
	# so pick order never matters.
	if bool(stats["dash_enabled"]):
		for raw2: Variant in card_ids:
			if str(raw2) == "quick_dash":
				stats["dash_cooldown_scale"] = maxf(0.45, float(stats["dash_cooldown_scale"]) * 0.65)
				stats["dash_duration_scale"] = minf(1.75, float(stats["dash_duration_scale"]) * 1.25)
	return stats


## Snowball modifiers for a list of card ids (used for local throws and for
## every remote peer's throws, since card ids travel in the state packet).
static func snowball_mods(card_ids: Array) -> Dictionary:
	var s := compute(card_ids)
	return {
		"damage": int(s["snowball_damage"]),
		"radius_scale": float(s["snowball_radius_scale"]),
		"homing_big": bool(s["homing_big"]),
		"homing_life_bonus": float(s["homing_life_bonus"]),
		"homing_turn_scale": float(s["homing_turn_scale"]),
		"all_homing": bool(s["all_homing"]),
	}


## Roll `count` different card ids from `pool`, skipping ids in `exclude`.
static func roll(rng: RandomNumberGenerator, count: int, pool: Array[String] = UPGRADE_IDS, exclude: Array = []) -> Array[String]:
	var available: Array[String] = []
	for id: String in pool:
		if not exclude.has(id):
			available.append(id)
	var out: Array[String] = []
	while out.size() < count and not available.is_empty():
		var idx := rng.randi() % available.size()
		out.append(available[idx])
		available.remove_at(idx)
	return out


## Offer for a solo / co-op wave clear. One-time cards already owned (dash,
## all-homing, big homing, second wind) are not offered again because they
## cannot stack. Quick Dash only shows up once Dash is owned. `exclude` holds
## extra card ids to skip (the shop reroll passes its current offers so a
## reroll shows fresh cards whenever the pool has enough left).
static func roll_wave_upgrades(rng: RandomNumberGenerator, owned: Array, count: int = 3, exclude: Array = []) -> Array[String]:
	var skip: Array = exclude.duplicate()
	for one_time: String in ["dash", "all_homing", "big_homing", "second_wind", "do_u_lift"]:
		if owned.has(one_time):
			skip.append(one_time)
	if not owned.has("dash"):
		skip.append("quick_dash")
	var out := roll(rng, count, UPGRADE_IDS, skip)
	# If the skip list left too few cards, fill the rest from the full pool
	# (minus owned one-time cards).
	if out.size() < count:
		var fallback_skip: Array = []
		for one_time2: String in ["dash", "all_homing", "big_homing", "second_wind", "do_u_lift"]:
			if owned.has(one_time2):
				fallback_skip.append(one_time2)
		if not owned.has("dash"):
			fallback_skip.append("quick_dash")
		for id: String in out:
			fallback_skip.append(id)
		var extra := roll(rng, count - out.size(), UPGRADE_IDS, fallback_skip)
		out.append_array(extra)
	return out


## Money cost of the next shop reroll. Grows with every reroll bought on the
## same visit so endless rerolling has a real price.
const SHOP_REROLL_BASE := 10
const SHOP_REROLL_STEP := 5


static func shop_reroll_cost(rerolls_done: int) -> int:
	return SHOP_REROLL_BASE + maxi(0, rerolls_done) * SHOP_REROLL_STEP


## Shop stock prices for a list of offers: 18 / 27 / 36 by slot.
static func shop_prices(count: int) -> Array[int]:
	var out: Array[int] = []
	for i in count:
		out.append(18 + i * 9)
	return out


## Offer for a versus round loser (modifier cards only).
static func roll_vs_cards(rng: RandomNumberGenerator, count: int = 3) -> Array[String]:
	return roll(rng, count, VS_CARD_IDS)
