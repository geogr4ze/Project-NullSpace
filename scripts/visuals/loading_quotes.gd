extends RefCounted

const QUOTES: Array[String] = [
	"The void does not forgive. It simply waits.",
	"Even silence has a breaking point.",
	"Every signal eventually becomes an echo.",
	"Survival is earned, never guaranteed.",
	"The darkness was here before us. It will remain after us.",
	"No stars. No refuge. No retreat.",
	"Between order and entropy, there is only you.",
	"Nothing escapes the void unchanged.",
	"The last thing to disappear is hope.",
	"Beyond the reach of light, persistence is power.",
	"Even in the void, light finds a way.",
	"The stars are distant, not unreachable.",
	"Every setback is another chance to adapt.",
	"Where there is a signal, there is hope.",
	"Even the smallest spark can defy the darkness.",
	"The unknown is not something to fear, but something to discover.",
	"As long as your engines burn, your journey continues.",
	"Be the light that the void cannot extinguish.",
	"Every battle leaves you stronger than before.",
	"Against all odds, we endure.",
	"One shall stand. One shall fall. Honour to the end."
]

var remaining: Array[String] = []
var last_quote: String = ""

## Draw a quote without repeats until the deck is exhausted. Reshuffle across loads,
## avoiding a repeated quote at the boundary of two rotations.
func next_quote() -> String:
	if remaining.is_empty():
		remaining.assign(QUOTES)
		remaining.shuffle()
		if remaining[0] == last_quote:
			var first: String = remaining[0]
			remaining[0] = remaining[1]
			remaining[1] = first
	last_quote = remaining.pop_front()
	return last_quote
