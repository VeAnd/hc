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
