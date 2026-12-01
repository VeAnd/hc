use ast;
use strings;

@test fn variadic_parameters() void = {
	let p = init(strings::toutf8(
		"fn a(x: int, ...) void; fn b(x: int...) void; fn c(...) void; fn d(x: int,) void;"),
		0)!;
	const u = subunit(&p)!;
	const expected = [
		(ast::variadism::C, 1z), (ast::variadism::HARE, 1z),
		(ast::variadism::C, 0z), (ast::variadism::NONE, 1z),
	];
	for (let i = 0z; i < len(expected); i += 1) {
		const f = u.decls[i].decl as ast::decl_func;
		const prototype = f.prototype.repr as ast::func_type;
		assert(prototype.variadism == expected[i].0);
		assert(len(prototype.params) == expected[i].1);
	};
};

@test fn misplaced_ellipsis() void = {
	assert(!parses("fn f(..., x: int) void;"));
	assert(!parses("fn f(...,) void;"));
	assert(!parses("fn f(x: int..., y: int) void;"));
	assert(!parses("fn f(x: int...,) void;"));
	assert(!parses("fn g() void = f(a..., b);"));
	assert(!parses("fn g() void = f(a...,);"));
	assert(!parses("fn g() void = f(...);"));
};

@test fn spread_argument() void = {
	let p = init(strings::toutf8(
		"fn g() void = f(1, a[..]...); fn h() void = f(1, 2);"), 0)!;
	const u = subunit(&p)!;
	const g = u.decls[0].decl as ast::decl_func;
	const c = (g.body as *ast::expr).repr as ast::call;
	assert(c.spread && len(c.args) == 2);
	const h = u.decls[1].decl as ast::decl_func;
	assert(!((h.body as *ast::expr).repr as ast::call).spread);
};

@test fn symbol_names() void = {
	let p = init(strings::toutf8(
		"export @symbol(\"a.b\") fn f() void; @symbol(\"_x$1\") let y: int; @symbol(\".z\") const w: int, ; fn g() void;"),
		0)!;
	const u = subunit(&p)!;
	assert(u.decls[0].exported && u.decls[0].symbol == "a.b");
	assert(u.decls[1].symbol == "_x$1");
	assert(u.decls[2].symbol == ".z");
	assert(u.decls[3].symbol == "");
};

@test fn invalid_symbol_names() void = {
	assert(!parses("@symbol(\"\") fn f() void;"));
	assert(!parses("@symbol(\"1a\") fn f() void;"));
	assert(!parses("@symbol(\"$a\") fn f() void;"));
	assert(!parses("@symbol(\"a b\") fn f() void;"));
	assert(!parses("@symbol(\"č\") fn f() void;"));
	assert(!parses("@symbol(f) fn f() void;"));
	assert(!parses("@symbol fn f() void;"));
};

@test fn misplaced_symbol() void = {
	assert(!parses("@symbol(\"a\") def x: int = 1;"));
	assert(!parses("@symbol(\"a\") type t = int;"));
	assert(!parses("@symbol(\"a\") let x: int, y: int;"));
	assert(!parses("@symbol(\"a\") @symbol(\"b\") fn f() void;"));
	assert(!parses("@symbol(\"a\") export fn f() void;"));
};
