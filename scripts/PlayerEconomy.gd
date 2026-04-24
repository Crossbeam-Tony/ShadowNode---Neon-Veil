extends Node

signal money_changed(new_amount: int)

@export var path_grid_path: NodePath = ^"../PathGrid"

## Starts at 0 so map starting cash is applied once when entering a run (menu load / play), not stacked on top of a default.
var money: int = 0
var _worm_kill_reward: int = 20
## Global tower fire-rate multiplier from corrosive trails (1.0 = normal; 0.8 = −20% ROF).
var corrosive_rof_mul: float = 1.0
var corrosive_rof_until_msec: int = 0
var tower_stun_until_msec: int = 0

func reset_for_map_starting_grant() -> void:
	## Broke state — map starting cash may be applied on next sync_from_grid (menu load / generate / new run).
	money = 0

func sync_from_grid() -> void:
	var pg: Node = get_node_or_null(path_grid_path)
	if pg == null:
		return
	var target_money: int = int(pg.map_starting_cash)
	var raw_worm: int = int(pg.map_worm_kill_reward)
	_worm_kill_reward = maxi(0, raw_worm - 10)
	## Starting cash is a one-shot grant when broke only — never stacks on top of existing cash (gameplay).
	if money > 0:
		return
	if money == target_money:
		return
	money = target_money
	money_changed.emit(money)

func can_afford(amount: int) -> bool:
	return money >= amount

func spend(amount: int) -> bool:
	if not can_afford(amount):
		return false
	money -= amount
	money_changed.emit(money)
	return true

func add_kill_reward(amount: int) -> void:
	if amount <= 0:
		return
	money += amount
	money_changed.emit(money)

func add_worm_kill_reward() -> void:
	add_kill_reward(_worm_kill_reward)


func apply_corrosive_rof_slow(duration_sec: float) -> void:
	var until: int = Time.get_ticks_msec() + int(maxf(0.05, duration_sec) * 1000.0)
	corrosive_rof_until_msec = maxi(corrosive_rof_until_msec, until)
	corrosive_rof_mul = 0.8


func get_tower_rof_multiplier() -> float:
	if Time.get_ticks_msec() >= corrosive_rof_until_msec:
		corrosive_rof_mul = 1.0
		return 1.0
	return corrosive_rof_mul


func apply_tower_stun(duration_sec: float) -> void:
	var until: int = Time.get_ticks_msec() + int(maxf(0.05, duration_sec) * 1000.0)
	tower_stun_until_msec = maxi(tower_stun_until_msec, until)


func is_tower_stunned() -> bool:
	return Time.get_ticks_msec() < tower_stun_until_msec


func apply_power_leech_tick(amount: int) -> void:
	var a: int = maxi(0, amount)
	if a <= 0 or money <= 0:
		return
	var take: int = mini(a, money)
	money -= take
	money_changed.emit(money)
