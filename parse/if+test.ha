use ast;
use lex;
use strings;

@test fn comparison_precedence() void = {
	let p = init(strings::toutf8("def x = 1 + 2 < 3 == true;"), 0)!;
	const u = subunit(&p)!;
	const c = u.decls[0].decl as ast::decl_const;
	const root = c.init.repr as ast::binary;
	assert(root.op == ast::binop::EQ);
	assert((root.left.repr as ast::binary).op == ast::binop::LT);
	assert(root.right.repr as bool);
};

@test fn else_belongs_to_nearest_if() void = {
	let p = init(strings::toutf8(
		"fn f(a: bool) void = { if (a) if (a) return else return; };"), 0)!;
	const u = subunit(&p)!;
	const f = u.decls[0].decl as ast::decl_func;
	const body = (f.body as *ast::expr).repr as ast::block;
	const outer = body.exprs[0].repr as ast::if_expr;
	assert(outer.otherwise == null);
	const inner = outer.then.repr as ast::if_expr;
	assert(inner.otherwise != null);
};

@test fn declaration_as_branch() void = {
	let p = init(strings::toutf8(
		"fn f() void = { if (true) let x: int = 1; };"), 0)!;
	assert(subunit(&p) is lex::error);
};
