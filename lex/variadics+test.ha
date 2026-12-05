use strings;

@test fn dot_tokens() void = {
	let l = init(strings::toutf8(". .. ... a...)"), 0);
	const expected = [
		kind::DOT, kind::DOUBLE_DOT, kind::ELLIPSIS, kind::IDENT,
		kind::ELLIPSIS, kind::RPAREN, kind::EOF,
	];
	for (let want .. expected) {
		assert(next(&l)!.kind == want);
	};
};

@test fn symbol_attribute() void = {
	let l = init(strings::toutf8("@symbol(\"a.b\") fn"), 0);
	const tok = next(&l)!;
	assert(tok.kind == kind::ATTR_SYMBOL);
	assert(tok.text == "@symbol");
	assert(next(&l)!.kind == kind::LPAREN);
	assert(next(&l)!.kind == kind::STRING);
};

@test fn unknown_attributes() void = {
	let a = init(strings::toutf8("@packed"), 0);
	assert(next(&a) is error);
	let t = init(strings::toutf8("@test"), 0);
	assert(next(&t)!.kind == kind::ATTR_TEST);
	let b = init(strings::toutf8("@ symbol"), 0);
	assert(next(&b) is error);
};
