class_name Wallet
extends RefCounted

## Currency balance container for Aurum with validated additions, removals, and signal updates.

signal aurum_changed(delta: int)

var aurum: int = 0


func _init(p_aurum: int = 0) -> void:
	aurum = maxi(0, p_aurum)


func try_add_aurum(amount: int) -> DomainResult:
	if amount < 0:
		return DomainResult.fail("Wallet.InvalidAurumAmount", "Aurum amount must be non-negative.")
	aurum += amount
	aurum_changed.emit(amount)
	return DomainResult.ok(true)


func try_remove_aurum(amount: int) -> DomainResult:
	if amount < 0:
		return DomainResult.fail("Wallet.InvalidAurumAmount", "Aurum amount must be non-negative.")
	if aurum < amount:
		return DomainResult.fail("Wallet.InsufficientAurum", "Not enough Aurum.")
	aurum -= amount
	aurum_changed.emit(-amount)
	return DomainResult.ok(true)


func format_aurum() -> String:
	return GameConfig.format_number(aurum)
