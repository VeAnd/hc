use strings;

@test fn numbers() void = {
	let l = init(strings::toutf8("0 10 100"), 0);
	const expected: [_]str = ["0", "10", "100"];
	for (let text .. expected) {
		const t = next(&l)!;
		assert(t.kind == kind::NUMBER && t.text == text);
	};
};

@test fn leading_zero() void = {
	const sources: [_]str = ["010", "00", "007"];
	for (let src .. sources) {
		let l = init(strings::toutf8(src), 0);
		assert(next(&l) is error);
	};
};
