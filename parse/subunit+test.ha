use ast;
use lex;
use strings;

@test fn declarations() void = {
	const src = "use a = b::c;\nexport def x: int = 1, y = x;\ntype t = *t;";
	let p = init(strings::toutf8(src), 0)!;
	const u = subunit(&p)!;
	assert(len(u.imports) == 1);
	assert(len(u.decls) == 3);
	assert(u.decls[0].exported);
	assert(u.decls[2].decl is ast::decl_type);
};

@test fn missing_semicolon() void = {
	let p = init(strings::toutf8("def x = 1"), 0)!;
	assert(subunit(&p) is lex::error);
};
