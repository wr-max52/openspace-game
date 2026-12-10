class_name FireTurns
extends RefCounted
## How many of one squad may be shooting at once. Pure and headless-testable.
## A garrison (or the town's locals) owns one and hands it to each GuardBrain; a
## brain asks for a turn before a burst and gives it back when the burst ends.
## With the turns taken it keeps aiming and asks again a moment later, so a big
## squad fires in turns rather than all together.
##
## The owner sets `now` each physics frame. A brain that stops asking (killed,
## gone hunting, thinking on a slow stride) loses its turn after `hold_s`, so a
## turn is never stuck with someone who is not shooting.

var now := 0.0
var hold_s := 0.6
var _holders: Dictionary = {}     ## brain id -> when it last asked


## A turn for `id`, keeping the one it has. `cap` <= 0: no cap.
func ask(id: int, cap: int) -> bool:
	if cap <= 0:
		return true
	if _holders.has(id):
		_holders[id] = now
		return true
	for k in _holders.keys():
		if now - float(_holders[k]) > hold_s:
			_holders.erase(k)
	if _holders.size() >= cap:
		return false
	_holders[id] = now
	return true


func release(id: int) -> void:
	_holders.erase(id)


## How many hold a turn now (for tests and probes).
func firing() -> int:
	var n := 0
	for k in _holders:
		if now - float(_holders[k]) <= hold_s:
			n += 1
	return n
