class_name GameSettings
extends RefCounted

# Choices made on the start menu / pause menu, and world state the mechanics share.

enum Difficulty { NORMAL, REALISTIC, SANDBOX }

const NAMES: Array = ["NORMAL", "REALISTIC", "SANDBOX"]
const PURPOSES: Array = [
	"Standard training: recommended for learning the emergency drill.",
	"High-stakes simulation for experienced players. Bring a flashlight, check the breaker.",
	"No-pressure practice: try the tools, the maps and the 108 call freely.",
]
const DESCRIPTIONS: Array = [
	"Balanced spread  •  Guided hints  •  Standard timers",
	"Fast spread  •  Blackouts  •  Backdrafts enabled  •  High risk",
	"Slow fire  •  Infinite extinguisher  •  No penalties  •  Free test",
]

static var difficulty: int = Difficulty.NORMAL
static var mouse_sensitivity: float = 0.002
static var volume: float = 1.0                 # linear 0..1
static var power_on: bool = true               # building power: the breaker box flips it

## Multiplier on the delay before the fire spreads to the next object.
static func spread_delay_scale() -> float:
	match difficulty:
		Difficulty.REALISTIC:
			return 0.7                             # about 40% faster spread
		Difficulty.SANDBOX:
			return 2.5
	return 1.0

## Multiplier on smoke / fire damage to people: victims collapse faster in Realistic.
static func damage_scale() -> float:
	return 1.5 if difficulty == Difficulty.REALISTIC else 1.0

static func oxygen_drain_scale() -> float:
	return 1.6 if difficulty == Difficulty.REALISTIC else 1.0

static func realistic() -> bool:
	return difficulty == Difficulty.REALISTIC

static func sandbox() -> bool:
	return difficulty == Difficulty.SANDBOX

static func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
