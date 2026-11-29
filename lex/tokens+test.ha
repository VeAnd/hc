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
	let b = init(strings::toutf8("|"), 0);
	assert(next(&b) is error);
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
