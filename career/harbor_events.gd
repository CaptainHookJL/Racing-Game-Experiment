extends RefCounted
## The Harbor chapter. A paid result also records a completed milestone.

const SPRINT := "harbor_sprint_v1"
const DUEL := "harbor_duel_v1"
const BREAKWATER := "breakwater_run_v1"
const ORDER := [SPRINT, DUEL, BREAKWATER]
const REWARDS := {SPRINT: 500, DUEL: 750, BREAKWATER: 900}
const NAMES := {SPRINT: "Harbor Sprint", DUEL: "Harbor Duel", BREAKWATER: "Breakwater Run"}
const CONDITIONS := {
	SPRINT: "Finish the solo sprint",
	DUEL: "Win the head-to-head race",
	BREAKWATER: "Finish at the purple northern quay event",
}

enum Outcome { FINISHED, WON, LOST, TIED }


static func is_unlocked(event_id: String, rewards: Array) -> bool:
	if event_id == BREAKWATER:
		return rewards.has(SPRINT) and rewards.has(DUEL)
	return REWARDS.has(event_id)


static func valid_outcome(event_id: String, outcome: int) -> bool:
	if event_id == DUEL:
		return outcome in [Outcome.WON, Outcome.LOST, Outcome.TIED]
	return REWARDS.has(event_id) and outcome == Outcome.FINISHED


static func earns_reward(outcome: int) -> bool:
	return outcome in [Outcome.FINISHED, Outcome.WON]


static func outcome_name(outcome: int) -> String:
	return ["Finished", "Won", "Lost", "Tied"][outcome]
