// Celočíselné literály: soustava, oddělovače, exponent a přípona.
use ascii;
use strconv;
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

// Literál s plovoucí řádovou čárkou: desítkový, s tečkou, se záporným
// exponentem nebo s příponou f32/f64.
export type float_number = struct {
	value: f64,
	suffix: str, // "", "f32" nebo "f64"
};

export fn is_float_literal(literal: str) bool = {
	const data = strings::toutf8(literal);
	if (len(data) > 1 && data[0] == '0' && (data[1] == 'x'
			|| data[1] == 'o' || data[1] == 'b')) {
		return false;
	};
	if (strings::hassuffix(literal, "f32")
			|| strings::hassuffix(literal, "f64")) {
		return true;
	};
	for (let i = 0z; i < len(data); i += 1) {
		if (data[i] == '.') {
			return true;
		};
		if ((data[i] == 'e' || data[i] == 'E') && i + 1 < len(data)
				&& data[i + 1] == '-') {
			return true;
		};
	};
	return false;
};

export fn parse_float(literal: str) (float_number | bad_number) = {
	let body = literal;
	let suffix = "";
	if (strings::hassuffix(literal, "f32")
			|| strings::hassuffix(literal, "f64")) {
		suffix = strings::sub(literal, len(literal) - 3, strings::end);
		body = strings::sub(literal, 0, len(literal) - 3);
	};
	const data = strings::toutf8(body);
	let clean: []u8 = [];
	defer free(clean);
	let i = 0z;
	// celá část: číslice a oddělovače, nesmí začínat nulou
	let digits = 0z;
	let last_separator = false;
	for (i < len(data); i += 1) {
		const c = data[i];
		if (c == '_') {
			if (digits == 0 || last_separator) {
				return bad_number;
			};
			last_separator = true;
			continue;
		} else if (c >= '0' && c <= '9') {
			last_separator = false;
			digits += 1;
			append(clean, c)!;
		} else {
			break;
		};
	};
	if (digits == 0 || last_separator) {
		return bad_number;
	};
	if (len(clean) > 1 && clean[0] == '0') {
		return bad_number;
	};
	if (i < len(data) && data[i] == '.') {
		append(clean, '.')!;
		i += 1;
		digits = 0;
		last_separator = false;
		for (i < len(data); i += 1) {
			const c = data[i];
			if (c == '_') {
				if (digits == 0 || last_separator) {
					return bad_number;
				};
				last_separator = true;
			} else if (c >= '0' && c <= '9') {
				last_separator = false;
				digits += 1;
				append(clean, c)!;
			} else {
				break;
			};
		};
		if (digits == 0 || last_separator) {
			return bad_number;
		};
	};
	if (i < len(data) && (data[i] == 'e' || data[i] == 'E')) {
		append(clean, 'e')!;
		i += 1;
		if (i < len(data) && (data[i] == '+' || data[i] == '-')) {
			append(clean, data[i])!;
			i += 1;
		};
		digits = 0;
		for (i < len(data) && data[i] >= '0' && data[i] <= '9'; i += 1) {
			append(clean, data[i])!;
			digits += 1;
		};
		if (digits == 0) {
			return bad_number;
		};
	};
	if (i != len(data)) {
		return bad_number;
	};
	const value = match (strconv::stof64(strings::fromutf8_unsafe(clean))) {
	case let f: f64 =>
		yield f;
	case =>
		return bad_number;
	};
	if (suffix == "f32") {
		const narrowed = value: f32;
		if (narrowed == narrowed && (narrowed: f64) - (narrowed: f64) != 0.0) {
			return bad_number; // nevejde se do f32
		};
	};
	return float_number { value = value, suffix = suffix };
};
