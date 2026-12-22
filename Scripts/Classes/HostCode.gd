class_name HostCode
## Writes an address and port as a code like K7QM-2XRP-9DFH, so that an IP isn't in plain sight in a chat or on a
## stream. It is no secret: the game has to turn it back to connect, so anyone determined can do the same.
## 60 bits, 5 per character: 32 for the address, 16 for the port, and 12 to notice mistakes and mix up the rest.

## Without I, L, O and U, which are easy to mistake for others.
const LETTERS := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const LENGTH := 12
const PLACE_BITS := 48
const CHECK_BITS := 12

static func make(address: String, port: int) -> String:
	if not is_ip(address) or port < 1 or port > 65535:
		return ""
	var place := 0
	for part in address.split("."):
		place = place << 8 | int(part)
	place = place << 16 | port
	var check := digest("check%d" % place, CHECK_BITS)
	var bits := check << PLACE_BITS | (place ^ digest("mix%d" % check, PLACE_BITS))
	var code := ""
	for i in LENGTH:
		if i > 0 and i % 4 == 0:
			code += "-"
		code += LETTERS[bits >> (LENGTH - 1 - i) * 5 & 31]
	return code

## {address, port}, or nothing if this isn't a code, or has a mistake in it.
static func read(text: String) -> Dictionary:
	var code := tidy(text)
	if not looks_like_one(text):
		return {}
	var bits := 0
	for letter in code:
		bits = bits << 5 | LETTERS.find(letter)
	var check := bits >> PLACE_BITS
	var place := (bits & (1 << PLACE_BITS) - 1) ^ digest("mix%d" % check, PLACE_BITS)
	if digest("check%d" % place, CHECK_BITS) != check or place & 0xffff == 0:
		return {}
	return {"address": "%d.%d.%d.%d" % [place >> 40 & 255, place >> 32 & 255, place >> 24 & 255, place >> 16 & 255], "port": place & 0xffff}

static func looks_like_one(text: String) -> bool:
	var code := tidy(text)
	return code.length() == LENGTH and Array(code.split("")).all(func(letter): return letter in LETTERS)

static func tidy(text: String) -> String:
	return text.to_upper().replace("-", "").replace(" ", "").replace("O", "0").replace("I", "1").replace("L", "1")

static func is_ip(text: String) -> bool:
	return text.count(".") == 3 and text.is_valid_ip_address()

## Whether others can reach this address over the internet.
static func is_public(address: String) -> bool:
	if not is_ip(address):
		return false
	var parts := Array(address.split(".")).map(func(part): return int(part))
	var first: int = parts[0]
	var second: int = parts[1]
	return not (first in [0, 10, 127] or first >= 224 or first == 100 and second >= 64 and second < 128
		or first == 169 and second == 254 or first == 172 and second >= 16 and second < 32 or first == 192 and second == 168)

static func digest(text: String, bits: int) -> int:
	return text.sha256_text().left(15).hex_to_int() & (1 << bits) - 1
