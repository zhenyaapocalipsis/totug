extends RefCounted

## Windows DPAPI binds the remembered session to the current Windows user.
## Secrets travel through stdin, never command-line arguments or a plaintext file.
## Other platforms fail closed until a native credential store is integrated.
static func available() -> bool:
	return OS.get_name() == "Windows"

static func transform(value: String, protect: bool) -> String:
	if not available() or value.length() > 16384: return ""
	var operation := "Protect" if protect else "Unprotect"
	var script := "try { Add-Type -AssemblyName System.Security; $data=[Convert]::FromBase64String([Console]::ReadLine()); $result=[Security.Cryptography.ProtectedData]::%s($data,$null,[Security.Cryptography.DataProtectionScope]::CurrentUser); [Console]::WriteLine([Convert]::ToBase64String($result)) } catch { [Console]::WriteLine(''); exit 1 }" % operation
	var encoded := Marshalls.raw_to_base64(script.to_utf16_buffer())
	var command := '"C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe" -NoLogo -NoProfile -NonInteractive -EncodedCommand ' + encoded
	var process := OS.execute_with_pipe("C:\\Windows\\System32\\cmd.exe", PackedStringArray(["/d", "/s", "/c", command]), true)
	if process.is_empty(): return ""
	var pipe: FileAccess = process.stdio
	pipe.store_line(Marshalls.raw_to_base64(value.to_utf8_buffer()) if protect else value)
	pipe.flush()
	var result := pipe.get_line().strip_edges()
	pipe.close()
	(process.stderr as FileAccess).close()
	if protect: return result if result.length() > 64 else ""
	return Marshalls.base64_to_raw(result).get_string_from_utf8() if result != "" else ""
