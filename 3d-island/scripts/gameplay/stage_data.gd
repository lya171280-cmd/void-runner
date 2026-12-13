class_name StageData
extends RefCounted
## Static level definitions. Positions are in metres on the XZ plane; `r` is the
## island radius, `y` an optional height offset. Every stage lists its islands,
## how many shells to place, the goal island index and a time limit.
##
## Tuning rule: horizontal gap between island rims stays between 3.5 m and 6.0 m
## (a single jump clears ~4.5 m, a dash-jump ~7 m).

const LEVELS: Array = [
	{
		"id": "beach",
		"name_key": "STAGE_BEACH",
		"name_ar": "الشاطئ الهادئ",
		"name_en": "Quiet Beach",
		"islands":
		[
			[0.0, 0.0, 4.6, 0.0],
			[9.0, 2.0, 3.2, 0.5],
			[10.0, 11.5, 3.2, 1.4],
			[2.0, 16.5, 3.2, 0.8],
			[0.0, 25.0, 4.4, 2.2],
		],
		"shells": 7,
		"goal": 4,
		"time": 150.0,
		"palette": 0,
	},
	{
		"id": "mist",
		"name_key": "STAGE_MIST",
		"name_ar": "الأرخبيل الغائم",
		"name_en": "Misty Archipelago",
		"islands":
		[
			[0.0, 0.0, 4.6, 0.0],
			[9.0, -5.5, 3.4, 0.0],
			[16.5, 2.5, 3.2, 1.0],
			[22.5, -5.5, 3.2, 0.0],
			[29.0, 2.5, 3.4, 1.2],
			[34.0, -6.0, 4.4, 2.2],
		],
		"shells": 9,
		"goal": 5,
		"time": 170.0,
		"palette": 1,
	},
	{
		"id": "volcano",
		"name_key": "STAGE_VOLCANO",
		"name_ar": "جزيرة البركان",
		"name_en": "Volcano Isle",
		"islands":
		[
			[0.0, 0.0, 4.2, 0.0],
			[8.0, 5.5, 3.2, 0.8],
			[14.0, -1.5, 3.2, 0.0],
			[20.5, 5.0, 3.2, 1.2],
			[27.0, -2.5, 3.2, 0.4],
			[33.0, 4.0, 3.2, 1.6],
			[38.5, -3.5, 4.6, 2.6],
		],
		"shells": 11,
		"goal": 6,
		"time": 200.0,
		"palette": 2,
	},
]


static func count() -> int:
	return LEVELS.size()


static func get_level(idx: int) -> Dictionary:
	return LEVELS[clampi(idx, 0, LEVELS.size() - 1)]


## Stage name in the current language (falls back to Arabic, then the key).
static func stage_name(idx: int) -> String:
	var d := get_level(idx)
	var loc := TranslationServer.get_locale()
	if loc.begins_with("en"):
		return String(d["name_en"])
	return String(d["name_ar"])


## "1/3" style counter, digits kept Latin in both languages so numbers read the
## same everywhere in the UI.
static func stage_counter(idx: int) -> String:
	return "%d/%d" % [idx + 1, LEVELS.size()]
