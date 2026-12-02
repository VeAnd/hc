// Celočíselné literály: soustava, oddělovače, exponent a přípona.
use ascii;
use strings;

export type number = struct {
	value: u64,
	suffix: str, // "", "i", "u", "z", "i8" až "u64"
};

export type bad_number = !void;

// Číslo se nevejde do u64.
export type out_of_range = !void;

def SUFFIXES: [_]str = [
	"i", "u", "z", "i8", "i16", "i32", "i64", "u8", "u16", "u32", "u64",
];

// Hodnota a přípona literálu, jak je vrátil lexer. Za číslicemi smí
// následovat jen přípona.
export fn parse_number(literal: str) (number | bad_number | out_of_range) = {
	const data = strings::toutf8(literal);
	let radix = 10u64;
	let i = 0z;
	if (len(data) > 2 && data[0] == '0') {
		switch (data[1]: u32: rune) {
		case 'x' =>
			radix = 16;
			i = 2;
		case 'o' =>
			radix = 8;
			i = 2;
		case 'b' =>
			radix = 2;
			i = 2;
		case => void;
		};
	};
	const start = i;
	let value = 0u64;
	let overflow = false;
	let digits = 0z;
	let last_separator = false;
	for (i < len(data); i += 1) {
		const c = data[i]: u32: rune;
		if (c == '_') {
			// oddělovač smí být jen mezi dvěma číslicemi
			if (digits == 0 || last_separator) {
				return bad_number;
			};
			last_separator = true;
			continue;
		};
		const d = match (digit(c, radix)) {
		case let d: u64 =>
			yield d;
		case void =>
			break;
		};
		last_separator = false;
		digits += 1;
		if (value > (~0u64 - d) / radix) {
			overflow = true;
		};
		value = value * radix + d;
	};
	if (digits == 0 || last_separator) {
		return bad_number;
	};
	// v desítkové soustavě nesmí číslo začínat nulou
	if (radix == 10 && data[start] == '0' && (digits > 1
			|| (i < len(data) && data[i] == '_'))) {
		return bad_number;
	};
	if (radix == 10 && i < len(data) && (data[i] == 'e' || data[i] == 'E')) {
		// kladný exponent: "e5" nebo "e+5"
		i += 1;
		if (i < len(data) && data[i] == '+') {
			i += 1;
		};
		let exponent = 0u64;
		let seen = false;
		for (i < len(data) && ascii::isdigit(data[i]: u32: rune);
				i += 1) {
			seen = true;
			exponent = exponent * 10 + (data[i] - '0'): u64;
			if (exponent > 64) {
				exponent = 64;
			};
		};
		if (!seen) {
			return bad_number;
		};
		for (let k = 0u64; k < exponent; k += 1) {
			if (value != 0 && value > ~0u64 / 10) {
				overflow = true;
			};
			value *= 10;
		};
	};
	const suffix = strings::fromutf8_unsafe(data[i..]);
	if (suffix != "") {
		let known = false;
		for (let s .. SUFFIXES) {
			if (s == suffix) {
				known = true;
			};
		};
		if (!known) {
			return bad_number;
		};
	};
	if (overflow) {
		return out_of_range;
	};
	return number { value = value, suffix = suffix };
};

fn digit(c: rune, radix: u64) (u64 | void) = {
	const code = c: u32;
	const n: u64 = if (ascii::isdigit(c)) (code - '0': u32): u64
		else if (code >= 'a': u32 && code <= 'f': u32)
			(code - 'a': u32 + 10): u64
		else if (code >= 'A': u32 && code <= 'F': u32)
			(code - 'A': u32 + 10): u64
		else return;
	if (n >= radix) {
		return;
	};
	return n;
};
