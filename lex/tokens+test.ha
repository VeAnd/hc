use strings;

@test fn declarations() void = {
	let l = init(strings::toutf8("def x: int = 42;\ntype p = *a::b;"), 0);
	const expected: [_](kind, str) = [
		(kind::DEF, "def"),
		(kind::IDENT, "x"),
		(kind::COLON, ":"),
		(kind::IDENT, "int"),
		(kind::EQUAL, "="),
		(kind::NUMBER, "42"),
		(kind::SEMICOLON, ";"),
		(kind::TYPE, "type"),
		(kind::IDENT, "p"),
		(kind::EQUAL, "="),
		(kind::STAR, "*"),
		(kind::IDENT, "a"),
		(kind::DOUBLE_COLON, "::"),
		(kind::IDENT, "b"),
		(kind::SEMICOLON, ";"),
		(kind::EOF, ""),
	];
	for (let want .. expected) {
		const tok = next(&l)!;
		assert(tok.kind == want.0);
		assert(tok.text == want.1);
	};
};

@test fn comments_and_positions() void = {
	let l = init(strings::toutf8("// komentář\n  use fmt; // konec"), 0);
	const tok = next(&l)!;
	assert(tok.kind == kind::USE);
	assert(tok.pos.line == 2 && tok.pos.col == 3);
	assert(next(&l)!.kind == kind::IDENT);
	assert(next(&l)!.kind == kind::SEMICOLON);
	assert(next(&l)!.kind == kind::EOF);
};

@test fn invalid_input() void = {
	let a = init(strings::toutf8("$"), 0);
	assert(next(&a) is error);
	let b = init(strings::toutf8("12ab"), 0);
	assert(next(&b) is error);
};

@test fn comparisons_and_conditions() void = {
	let l = init(strings::toutf8("= == != < <= > >= if else true false"), 0);
	const expected = [
		kind::EQUAL, kind::EQUAL_EQUAL, kind::NOT_EQUAL, kind::LESS,
		kind::LESS_EQUAL, kind::GREATER, kind::GREATER_EQUAL, kind::IF,
		kind::ELSE, kind::TRUE, kind::FALSE, kind::EOF,
	];
	for (let want .. expected) {
		assert(next(&l)!.kind == want);
	};
};

@test fn loop_keywords() void = {
	let l = init(strings::toutf8("for break continue"), 0);
	const expected = [
		kind::FOR, kind::BREAK, kind::CONTINUE, kind::EOF,
	];
	for (let want .. expected) {
		assert(next(&l)!.kind == want);
	};
};

@test fn operators() void = {
	let l = init(strings::toutf8("! && || += -= *= /= %= // &"), 0);
	const expected = [
		kind::EXCLAMATION, kind::AND_AND, kind::OR_OR,
		kind::PLUS_EQUAL, kind::MINUS_EQUAL, kind::STAR_EQUAL,
		kind::SLASH_EQUAL, kind::PERCENT_EQUAL, kind::EOF,
	];
	for (let want .. expected) {
		assert(next(&l)!.kind == want);
	};
};

@test fn bit_operators() void = {
	let l = init(strings::toutf8(
		"| ^ ~ << >> ^^ &= |= ^= <<= >>= &&= ||= ^^= < <= > >="), 0);
	const expected = [
		kind::PIPE, kind::CARET, kind::TILDE, kind::LESS_LESS,
		kind::GREATER_GREATER, kind::CARET_CARET, kind::AMPERSAND_EQUAL,
		kind::PIPE_EQUAL, kind::CARET_EQUAL, kind::LESS_LESS_EQUAL,
		kind::GREATER_GREATER_EQUAL, kind::AND_AND_EQUAL,
		kind::OR_OR_EQUAL, kind::CARET_CARET_EQUAL, kind::LESS,
		kind::LESS_EQUAL, kind::GREATER, kind::GREATER_EQUAL, kind::EOF,
	];
	for (let want .. expected) {
		assert(next(&l)!.kind == want);
	};
};

@test fn numbers() void = {
	const good: [_](str, u64, str) = [
		("0", 0, ""), ("42", 42, ""), ("0x1F", 31, ""),
		("0xdead_beef", 0xdeadbeef, ""), ("0o17", 15, ""),
		("0b101", 5, ""), ("1_000", 1000, ""), ("2e3", 2000, ""),
		("2e+3", 2000, ""), ("5u8", 5, "u8"), ("0xffi64", 255, "i64"),
		("7z", 7, "z"), ("1i", 1, "i"), ("0u", 0, "u"),
		("18446744073709551615", ~0u64, ""),
	];
	for (let g .. good) {
		const n = parse_number(g.0)!;
		assert(n.value == g.1);
		assert(n.suffix == g.2);
	};
	const bad = [
		"0123", "0x", "0b12", "0o8", "1__0", "1_", "0x_1", "5k", "1e",
		"5u7", "00", "0_1",
	];
	for (let b .. bad) {
		assert(parse_number(b) is bad_number);
	};
	assert(parse_number("18446744073709551616") is out_of_range);
	assert(parse_number("1e30") is out_of_range);
};

@test fn number_tokens() void = {
	let l = init(strings::toutf8("0x1e+5 1e+5 12u8+1"), 0);
	let t = next(&l)!;
	assert(t.kind == kind::NUMBER && t.text == "0x1e");
	assert(next(&l)!.kind == kind::PLUS);
	assert(next(&l)!.kind == kind::NUMBER);
	t = next(&l)!;
	assert(t.kind == kind::NUMBER && t.text == "1e+5");
	t = next(&l)!;
	assert(t.text == "12u8");
	assert(next(&l)!.kind == kind::PLUS);
	assert(next(&l)!.kind == kind::NUMBER);
	let bad = init(strings::toutf8("0b102"), 0);
	assert(next(&bad) is error);
};

@test fn runes() void = {
	const good: [_](str, rune) = [
		("'a'", 'a'), ("'\\n'", '\n'), ("'\\''", '\''),
		("'\\\\'", '\\'), ("'\\x41'", 'A'), ("'\\u00e9'", 'é'),
		("'é'", 'é'), ("'\\0'", '\0'), ("'\"'", '"'),
	];
	for (let g .. good) {
		let l = init(strings::toutf8(g.0), 0);
		const t = next(&l)!;
		assert(t.kind == kind::RUNE);
		assert(t.text == g.0);
		assert(rune_value(t.text) == g.1);
		assert(next(&l)!.kind == kind::EOF);
	};
	const bad = ["''", "'ab'", "'a", "'\\q'", "'''", "'"];
	for (let b .. bad) {
		let l = init(strings::toutf8(b), 0);
		assert(next(&l) is error);
	};
};

@test fn ampersand() void = {
	let l = init(strings::toutf8("&x && &y"), 0);
	const expected = [
		kind::AMPERSAND, kind::IDENT, kind::AND_AND, kind::AMPERSAND,
		kind::IDENT, kind::EOF,
	];
	for (let want .. expected) {
		assert(next(&l)!.kind == want);
	};
};

@test fn dot() void = {
	let l = init(strings::toutf8("a.b . 1"), 0);
	const expected = [
		kind::IDENT, kind::DOT, kind::IDENT, kind::DOT, kind::NUMBER,
		kind::EOF,
	];
	for (let want .. expected) {
		assert(next(&l)!.kind == want);
	};
};

@test fn brackets_and_len() void = {
	let l = init(strings::toutf8("[4]int len(a[i])"), 0);
	const expected = [
		kind::LBRACKET, kind::NUMBER, kind::RBRACKET, kind::IDENT,
		kind::LEN, kind::LPAREN, kind::IDENT, kind::LBRACKET,
		kind::IDENT, kind::RBRACKET, kind::RPAREN, kind::EOF,
	];
	for (let want .. expected) {
		assert(next(&l)!.kind == want);
	};
};

@test fn switch_tokens() void = {
	let l = init(strings::toutf8("switch case => yield = >"), 0);
	const expected: [_]kind = [kind::SWITCH, kind::CASE, kind::FAT_ARROW,
		kind::YIELD, kind::EQUAL, kind::GREATER, kind::EOF];
	for (let want .. expected) {
		assert(next(&l)!.kind == want);
	};
};

@test fn defer_token() void = {
	let l = init(strings::toutf8("defer deferred"), 0);
	assert(next(&l)!.kind == kind::DEFER);
	assert(next(&l)!.kind == kind::IDENT);
};

@test fn floats() void = {
	const good: [_](str, f64, str) = [
		("1.5", 1.5, ""), ("0.000", 0.0, ""), ("2e-3", 0.002, ""),
		("1.0e+2", 100.0, ""), ("1_0.2_5", 10.25, ""),
		("3f64", 3.0, "f64"), ("0.5f32", 0.5, "f32"),
		("1.7976931348623157e+308", 1.7976931348623157e+308, ""),
	];
	for (let g .. good) {
		assert(is_float_literal(g.0));
		const n = parse_float(g.0)!;
		assert(n.value == g.1);
		assert(n.suffix == g.2);
	};
	assert(!is_float_literal("0x1f32"));
	assert(!is_float_literal("1e5"));
	assert(is_float_literal("1e-5"));
	for (let b .. ["1.", "1.e3", "1.5e", "01.5", "1._5", "1e-", "1.5k"]) {
		assert(!is_float_literal(b) || parse_float(b) is bad_number);
	};
	// "t.0.1" jsou dvě čísla za tečkami, ne desetinné číslo
	let l = init(strings::toutf8("t.0.1"), 0);
	assert(next(&l)!.kind == kind::IDENT);
	assert(next(&l)!.kind == kind::DOT);
	assert(next(&l)!.text == "0");
	assert(next(&l)!.kind == kind::DOT);
	assert(next(&l)!.text == "1");
};
