use ast;
use lex;
use strings;

@test fn string_literals() void = {
	let p = init(strings::toutf8(
		"let s: str = \"Hel\" \"lo\\n\" `\\x`;"), 0)!;
	const u = subunit(&p)!;
	const g = u.decls[0].decl as ast::decl_global;
	const e = g.init as *ast::expr;
	assert((e.repr as ast::string_literal).value == "Hello\n\\x");
};

@test fn split_utf8() void = {
	// znak smí být rozdělený mezi sousední literály
	let p = init(strings::toutf8(
		"let s: str = \"\\xc3\" \"\\xa0\";"), 0)!;
	const u = subunit(&p)!;
	const g = u.decls[0].decl as ast::decl_global;
	const e = g.init as *ast::expr;
	assert((e.repr as ast::string_literal).value == "à");
};

@test fn invalid_utf8() void = {
	const sources: [_]str = [
		"let s: str = \"\\xc3\";",
		"let s: str = \"\\xc3\\x00\";",
		"let s: str = \"\\xc3\" \"\\xc3\";",
	];
	for (let src .. sources) {
		let p = init(strings::toutf8(src), 0)!;
		assert(subunit(&p) is lex::error);
	};
};
