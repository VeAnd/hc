use ast;
use strings;

@test fn precedence() void = {
	let p = init(strings::toutf8("def x = 1 + 2 * 3;"), 0)!;
	const u = subunit(&p)!;
	const c = u.decls[0].decl as ast::decl_const;
	const root = c.init.repr as ast::binary;
	assert(root.op == ast::binop::ADD);
	const right = root.right.repr as ast::binary;
	assert(right.op == ast::binop::MUL);
};
