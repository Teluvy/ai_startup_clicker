extends RefCounted
class_name NumberFormatter

## Simple idle-game number formatter (K, M, B, T, Qa, Qi ...)
## No external dependencies.

const SUFFIXES := ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]

static func format(value: float, decimals: int = 2) -> String:
	if value < 0:
		return "-" + format(-value, decimals)
	if value < 1000.0:
		if value == floor(value):
			return str(int(value))
		return "%.1f" % value

	var exp := int(floor(log(value) / log(1000.0)))
	exp = mini(exp, SUFFIXES.size() - 1)
	var scaled := value / pow(1000.0, exp)
	var suffix: String = SUFFIXES[exp]

	if scaled >= 100.0:
		return "%d%s" % [int(scaled), suffix]
	elif scaled >= 10.0:
		return "%.1f%s" % [scaled, suffix]
	else:
		return ("%." + str(decimals) + "f%s") % [scaled, suffix]
