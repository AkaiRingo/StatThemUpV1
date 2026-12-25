class_name AccountState
extends RefCounted

## Account-wide progression state storing the global Mastery Essence pool (mastery_exp_pool).

signal changed()
signal mastery_exp_changed(delta: int)

const ERROR_INVALID_AMOUNT: String = "AccountState.InvalidAmount"
const ERROR_INSUFFICIENT_MASTERY_EXP: String = "AccountState.InsufficientMasteryExp"

var id: String = "player_account"
var mastery_exp_pool: int = 0


func _init(p_mastery_exp_pool: int = 0, p_id: String = "player_account") -> void:
	id = p_id if not p_id.is_empty() else "player_account"
	mastery_exp_pool = maxi(0, p_mastery_exp_pool)


func add_mastery_exp(amount: int) -> DomainResult:
	if amount <= 0:
		return DomainResult.fail(ERROR_INVALID_AMOUNT, "Mastery Essence amount must be greater than zero.")
	mastery_exp_pool += amount
	mastery_exp_changed.emit(amount)
	changed.emit()
	return DomainResult.ok(mastery_exp_pool)


func spend_mastery_exp(amount: int) -> DomainResult:
	if amount <= 0:
		return DomainResult.fail(ERROR_INVALID_AMOUNT, "Mastery Essence amount must be greater than zero.")
	if mastery_exp_pool < amount:
		return DomainResult.fail(ERROR_INSUFFICIENT_MASTERY_EXP, "Insufficient Mastery Essence.")
	mastery_exp_pool -= amount
	mastery_exp_changed.emit(-amount)
	changed.emit()
	return DomainResult.ok(mastery_exp_pool)


func format_mastery_exp() -> String:
	return GameConfig.format_number(mastery_exp_pool)
