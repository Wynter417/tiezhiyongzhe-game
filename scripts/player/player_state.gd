class_name PlayerState
extends RefCounted
## 玩家状态机：状态枚举、当前/上一状态记录、状态计时与切换。

enum State {
	IDLE,
	MOVE,
	ATTACK,
	THROW,
	DASH,
	HURT,
	DEAD,
}

signal state_changed(old_state: int, new_state: int)

var current_state: State = State.IDLE
var previous_state: State = State.IDLE
var state_time: float = 0.0

func change_state(new_state: State) -> bool:
	if current_state == State.DEAD and new_state != State.DEAD:
		return false
	if current_state == new_state:
		return false
	previous_state = current_state
	current_state = new_state
	state_time = 0.0
	state_changed.emit(int(previous_state), int(current_state))
	return true

func tick(delta: float) -> void:
	state_time += maxf(0.0, delta)

func is_state(state: State) -> bool:
	return current_state == state
