class_name DomainResult
extends RefCounted

## Result wrapper representing success with a value or failure with error code and message.

var is_success: bool = false
var value: Variant = null
var error_code: String = ""
var error_message: String = ""


func _init(
	p_success: bool = false,
	p_value: Variant = null,
	p_error_code: String = "",
	p_error_message: String = ""
) -> void:
	is_success = p_success
	value = p_value
	error_code = p_error_code
	error_message = p_error_message


func is_failure() -> bool:
	return not is_success


static func ok(p_value: Variant = true) -> DomainResult:
	return DomainResult.new(true, p_value, "", "")


static func fail(p_code: String, p_message: String) -> DomainResult:
	return DomainResult.new(false, null, p_code, p_message)
