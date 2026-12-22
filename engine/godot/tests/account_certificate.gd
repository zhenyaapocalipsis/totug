extends SceneTree

## Ephemeral integration-test identity only. Production keys are generated on VPS.
func _initialize() -> void:
	var target := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test-certificate-dir="): target = arg.trim_prefix("--test-certificate-dir=")
	if target == "":
		quit(1)
		return
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var certificate := crypto.generate_self_signed_certificate(key, "CN=accounts.tyrants.invalid,O=Tyrants Test", "20200101000000", "20400101000000")
	if key.save(target + "/test.key") != OK or certificate.save(target + "/test.crt") != OK:
		quit(1)
		return
	print("TEST CERTIFICATE READY")
	quit()
