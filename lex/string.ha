// Řetězcové literály: escape sekvence a složení hodnoty.
use ascii;
use encoding::utf8;
use source;
use strings;

// Hodnota escape sekvence: "\x41" je bajt, "é" znak.
type escape = struct {
	value: (u8 | rune),
	length: size, // počet bajtů za "\"
};

type invalid = !void;

// Přečte escape sekvenci, data začínají za "\".
fn read_escape(data: []u8) (escape | invalid) = {
	if (len(data) == 0) {
		return invalid;
	};
	const value: u8 = switch (data[0]: u32: rune) {
	case '0' =>
		yield 0;
	case 'a' =>
		yield 0x07;
	case 'b' =>
		yield 0x08;
	case 'f' =>
		yield 0x0c;
	case 'n' =>
		yield 0x0a;
	case 'r' =>
		yield 0x0d;
	case 't' =>
		yield 0x09;
	case 'v' =>
		yield 0x0b;
	case '\\', '\'', '"' =>
		yield data[0];
	case 'x' =>
		const n = hex_digits(data[1..], 2)?;
		return escape { value = n: u8, length = 3 };
	case 'u' =>
		return code_point(data[1..], 4)?;
	case 'U' =>
		return code_point(data[1..], 8)?;
	case =>
		return invalid;
	};
	return escape { value = value, length = 1 };
};

// "\u" a "\U": číslo znaku, které jde zapsat v UTF-8.
fn code_point(data: []u8, count: size) (escape | invalid) = {
	const n = hex_digits(data, count)?;
	if (n > 0x10ffff || (n >= 0xd800 && n <= 0xdfff)) {
		return invalid;
	};
	return escape { value = n: rune, length = count + 1 };
};

// Právě count šestnáctkových číslic.
fn hex_digits(data: []u8, count: size) (u32 | invalid) = {
	if (len(data) < count) {
		return invalid;
	};
	let result = 0u32;
	for (let i = 0z; i < count; i += 1) {
		const r = ascii::tolower(data[i]: u32: rune);
		const code = r: u32;
		const digit: u32 = if (ascii::isdigit(r)) code - '0': u32
			else if (code >= 'a': u32 && code <= 'f': u32)
				code - 'a': u32 + 10
			else return invalid;
		result = result * 16 + digit;
	};
	return result;
};

// Zbytek řetězce za úvodním oddělovačem, který už je spotřebovaný.
// V uvozovkách platí escape sekvence, mezi "`" ne.
fn string_token(l: *lexer, pos: source::pos, start: size) (token | error) = {
	const delim = l.data[start]: u32: rune;
	for (true) {
		if (l.off >= len(l.data)) {
			return source::diag {
				at = pos,
				msg = "neukončený řetězec",
			}: error;
		};
		const at = l.pos;
		const r = advance(l);
		if (r == delim) {
			break;
		};
		if (r == '\\' && delim == '"') {
			match (read_escape(l.data[l.off..])) {
			case let e: escape =>
				for (let i = 0z; i < e.length; i += 1) {
					advance(l);
				};
			case invalid =>
				return source::diag {
					at = at,
					msg = "neplatná escape sekvence",
				}: error;
			};
		};
	};
	return token { kind = kind::STRING, pos = pos, text = text(l, start) };
};

// Připojí k out bajty, které znamená token STRING. Text musí pocházet
// z next(). Platnost UTF-8 se tu nekontroluje.
export fn unquote(literal: str, out: *[]u8) (void | nomem) = {
	const data = strings::toutf8(literal);
	const body = data[1..len(data) - 1];
	const raw = data[0] == '`';
	for (let i = 0z; i < len(body); i += 1) {
		if (raw || body[i] != '\\') {
			append(out, body[i])?;
			continue;
		};
		const e = read_escape(body[i + 1..]) as escape;
		match (e.value) {
		case let b: u8 =>
			append(out, b)?;
		case let r: rune =>
			append(out, utf8::encoderune(r)...)?;
		};
		i += e.length;
	};
};

// Literál rune, počáteční apostrof už je spotřebovaný. "\x41" je kódový
// bod U+0041, ne bajt.
fn rune_token(l: *lexer, pos: source::pos, start: size) (token | error) = {
	const at = l.pos;
	const invalid_rune = source::diag {
		at = pos,
		msg = "neplatný literál rune",
	}: error;
	if (l.off >= len(l.data)) {
		return invalid_rune;
	};
	match (rune_at(l.data[l.off..])) {
	case let r: (rune, size) =>
		for (let i = 0z; i < r.1; i += 1) {
			advance(l);
		};
	case invalid =>
		return source::diag {
			at = at,
			msg = "neplatná escape sekvence",
		}: error;
	case void =>
		return invalid_rune;
	};
	if (peek(l) != '\'' || l.off >= len(l.data)) {
		return invalid_rune;
	};
	advance(l);
	return token { kind = kind::RUNE, pos = pos, text = text(l, start) };
};

// Znak na začátku dat a počet jeho bajtů. Apostrof a nový řádek na místě
// znaku void; "\" začíná escape sekvenci.
fn rune_at(data: []u8) ((rune, size) | invalid | void) = {
	if (data[0] == '\'') {
		return;
	};
	if (data[0] == '\\') {
		const e = read_escape(data[1..])?;
		const r = match (e.value) {
		case let b: u8 =>
			yield b: u32: rune;
		case let r: rune =>
			yield r;
		};
		return (r, e.length + 1);
	};
	const d = utf8::decode(data);
	match (utf8::next(&d)) {
	case let r: rune =>
		return (r, utf8::position(&d));
	case =>
		return void;
	};
};

// Hodnota literálu rune. Text musí pocházet z next().
export fn rune_value(literal: str) rune = {
	const data = strings::toutf8(literal);
	return (rune_at(data[1..]) as (rune, size)).0;
};
