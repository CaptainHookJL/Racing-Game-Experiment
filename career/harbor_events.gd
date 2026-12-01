extends RefCounted
## Harbor's event rules and career milestones.

const SPRINT := "harbor_sprint_v1"
const DUEL := "harbor_duel_v1"
const BREAKWATER := "breakwater_run_v1"
const YARD_QUALIFIER := "yard_qualifier_v1"
const DOCKSIDE_CUP := "dockside_cup_v1"
const DRIFT := "harbor_drift_v1"
const DRIFT_GOAL := 115
const MAX_DRIFT_SCORE := 100000

enum Site { FREIGHT, BREAKWATER, YARD, DRIFT }
enum Outcome { FINISHED, WON, LOST, TIED, TARGET_MISSED }

const ORDER := [SPRINT, DUEL, BREAKWATER, YARD_QUALIFIER, DOCKSIDE_CUP, DRIFT]
const CHAPTERS := [
	{"name": "Harbor opening", "events": [SPRINT, DUEL, BREAKWATER]},
	{"name": "Dockside Cup", "events": [YARD_QUALIFIER, DOCKSIDE_CUP]},
	{"name": "Night Slide", "events": [DRIFT]},
]
const REWARDS := {SPRINT: 500, DUEL: 750, BREAKWATER: 900, YARD_QUALIFIER: 650, DOCKSIDE_CUP: 1200, DRIFT: 1250}
const NAMES := {
	SPRINT: "Harbor Sprint", DUEL: "Harbor Duel", BREAKWATER: "Breakwater Run",
	YARD_QUALIFIER: "Yard Qualifier", DOCKSIDE_CUP: "Dockside Cup", DRIFT: "Neon Drift",
}
const CONDITIONS := {
	SPRINT: "Finish the solo sprint",
	DUEL: "Win the head-to-head race",
	BREAKWATER: "Finish at the violet northern quay event",
	YARD_QUALIFIER: "Finish two laps at the gold yard beacon",
	DOCKSIDE_CUP: "Beat the rival over two laps",
	DRIFT: "Bank %d drift points and cross the finish" % DRIFT_GOAL,
}
const PREREQUISITES := {
	BREAKWATER: [SPRINT, DUEL],
	YARD_QUALIFIER: [BREAKWATER],
	DOCKSIDE_CUP: [YARD_QUALIFIER],
	DRIFT: [DOCKSIDE_CUP],
}
const UNLOCK_HINTS := {
	BREAKWATER: "Locked until a Sprint finish and a Duel win",
	YARD_QUALIFIER: "Locked until you finish Breakwater Run",
	DOCKSIDE_CUP: "Locked until you finish Yard Qualifier",
	DRIFT: "Locked until you win Dockside Cup",
}
const RULES := {
	SPRINT: {"site": Site.FREIGHT, "laps": 1, "seconds": 85.0, "rival": false},
	DUEL: {"site": Site.FREIGHT, "laps": 1, "seconds": 85.0, "rival": true},
	BREAKWATER: {"site": Site.BREAKWATER, "laps": 1, "seconds": 70.0, "rival": false},
	YARD_QUALIFIER: {"site": Site.YARD, "laps": 2, "seconds": 115.0, "rival": false},
	DOCKSIDE_CUP: {"site": Site.YARD, "laps": 2, "seconds": 130.0, "rival": true},
	DRIFT: {"site": Site.DRIFT, "laps": 1, "seconds": 85.0, "rival": false},
}


static func is_unlocked(event_id: String, rewards: Array) -> bool:
	if not RULES.has(event_id):
		return false
	for prerequisite: String in PREREQUISITES.get(event_id, []):
		if not rewards.has(prerequisite):
			return false
	return true


static func valid_outcome(event_id: String, outcome: int, points: int = 0) -> bool:
	if not RULES.has(event_id):
		return false
	if event_id == DRIFT:
		if points < 0 or points > MAX_DRIFT_SCORE:
			return false
		return outcome == (Outcome.FINISHED if points >= DRIFT_GOAL else Outcome.TARGET_MISSED)
	if points != 0:
		return false
	if RULES[event_id]["rival"]:
		return outcome in [Outcome.WON, Outcome.LOST, Outcome.TIED]
	return outcome == Outcome.FINISHED


static func earns_reward(outcome: int) -> bool:
	return outcome in [Outcome.FINISHED, Outcome.WON]


static func outcome_name(outcome: int) -> String:
	return ["Finished", "Won", "Lost", "Tied", "Target missed"][outcome]
