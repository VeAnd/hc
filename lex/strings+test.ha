use strings;

// Složí hodnotu všech tokenů STRING ze vstupu.
fn decode(src: str) []u8 = {
	let l = init(strings::toutf8(src), 0);
	let out: []u8 = [];
	for (true) {
		const t = next(&l)!;
		if (t.kind == kind::EOF) {
			break;
		};
		assert(t.kind == kind::STRING);
		unquote(t.text, &out)!;
	};
	return out;
};

fn check_bytes(src: str, expected: []u8) void = {
	const out = decode(src);
	defer free(out);
	assert(len(out) == len(expected));
	for (let i = 0z; i < len(out); i += 1) {
		assert(out[i] == expected[i]);
	};
};

@test fn string_token_text() void = {
	let l = init(strings::toutf8("\"a\\\"b\" `c\\` // d"), 0);
	const first = next(&l)!;
	assert(first.kind == kind::STRING && first.text == "\"a\\\"b\"");
	const second = next(&l)!;
	assert(second.kind == kind::STRING && second.text == "`c\\`");
	assert(second.pos.col == 8);
	assert(next(&l)!.kind == kind::EOF);
};

@test fn string_escapes() void = {
	check_bytes(`""`, []);
	check_bytes(`"\0\a\b\f\n\r\t\v\\\'\""`,
		[0, 7, 8, 12, 10, 13, 9, 11, '\\', '\'', '"']);
	check_bytes(`"\x41\xfF"`, [0x41, 0xff]);
	check_bytes(`"\u00e0" "\U0001F600"`,
		[0xc3, 0xa0, 0xf0, 0x9f, 0x98, 0x80]);
	// jen dvě číslice za "\x", za "\0" žádná
	check_bytes(`"\x345\033"`, ['4', '5', 0, '3', '3']);
	check_bytes("`a\\n\"b`", ['a', '\\', 'n', '"', 'b']);
};

@test fn string_errors() void = {
	const sources: [_]str = [
		`"abc`, "`abc", `"abc\"`, `"\q"`, `"\x4"`, `"\xg0"`, `"\x-1"`,
		`"\u123"`, `"\ud800"`, `"\U00110000"`, `"\`,
	];
	for (let src .. sources) {
		let l = init(strings::toutf8(src), 0);
		assert(next(&l) is error);
	};
};
