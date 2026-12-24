extends Node
## Q 0.1 unit test: key pair, signature binding, uid derivation, address matching. No network.
## ./gd run -- --no-ui --no-save --test=res://tests/q_identity_unit.gd
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	var t0 := Time.get_ticks_msec()
	Identity.start()
	var frames := 0
	while not Identity.is_ready(): await get_tree().process_frame; frames += 1
	print("[test] key ready after %d ms, %d frames rendered meanwhile" % [Time.get_ticks_msec() - t0, frames])
	_check(frames > 0 or Time.get_ticks_msec() - t0 < 100, "generation does not block the main thread")
	var pem := Identity.public_pem()
	_check(pem.length() < Identity.MAX_PUBLIC_PEM and pem.begins_with("-----BEGIN PUBLIC KEY"), "public key fits the message (%d chars)" % pem.length())
	_check(Identity.uid().length() == 32 and Identity.uid() == Identity.uid_of(pem), "uid derives from the public key")
	var ch := Crypto.new().generate_random_bytes(32)
	var sig := Identity.sign(ch, "192.168.1.5:24565", 3)
	_check(Identity.verify(pem, sig, ch, "192.168.1.5:24565", 3), "good signature verifies")
	_check(Identity.verify(pem, sig, ch, "192.168.1.5:24565".to_upper(), 3), "address compare ignores case")
	_check(not Identity.verify(pem, sig, ch, "10.0.0.9:24565", 3), "signature for another address is rejected (relay attack)")
	_check(not Identity.verify(pem, sig, Crypto.new().generate_random_bytes(32), "192.168.1.5:24565", 3), "signature for another challenge is rejected")
	_check(not Identity.verify(pem, sig, ch, "192.168.1.5:24565", 2), "signature for another protocol version is rejected")
	var bad := sig.duplicate(); bad[5] ^= 1
	_check(not Identity.verify(pem, bad, ch, "192.168.1.5:24565", 3), "flipped bit is rejected")
	var other := Crypto.new().generate_rsa(2048).save_to_string(true)
	_check(not Identity.verify(other, sig, ch, "192.168.1.5:24565", 3) and Identity.uid_of(other) != Identity.uid(), "another key cannot reuse the signature and has another uid")
	_check(not Identity.verify("garbage", sig, ch, "x:1", 3) and not Identity.verify(pem, PackedByteArray(), ch, "x:1", 3), "garbage input is rejected without errors")
	var hosts := Identity.own_hosts("203.0.113.7")
	_check(Identity.is_own_address("127.0.0.1:24565", hosts, [24565]) and Identity.is_own_address("localhost:24565", hosts, [24565]), "loopback names are ours")
	_check(Identity.is_own_address("203.0.113.7:24565", hosts, [24565]), "the known external address is ours")
	_check(not Identity.is_own_address("203.0.113.8:24565", hosts, [24565]) and not Identity.is_own_address("127.0.0.1:9", hosts, [24565]), "other hosts and ports are not")
	_check(not Identity.is_own_address("evil.example:24565", hosts, [24565]), "unknown names are not")
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " q_identity_unit")
	get_tree().quit(1 if _fails else 0)
