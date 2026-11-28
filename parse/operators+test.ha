use ast;
use strings;

@test fn logical_precedence() void = {
	let p = init(strings::toutf8("def x = a || b && c == d;"), 0)!;
	const u = subunit(&p)!;
	const c = u.decls[0].decl as ast::decl_const;
	const root = c.init.repr as ast::binary;
	assert(root.op == ast::binop::LOR);
	const right = root.right.repr as ast::binary;
	assert(right.op == ast::binop::LAND);
	assert((right.right.repr as ast::binary).op == ast::binop::EQ);
};

@test fn unary_precedence() void = {
	let p = init(strings::toutf8("def x = -a * !f(b);"), 0)!;
	const u = subunit(&p)!;
	const c = u.decls[0].decl as ast::decl_const;
	const root = c.init.repr as ast::binary;
	assert(root.op == ast::binop::MUL);
	assert((root.left.repr as ast::unary).op == ast::unop::NEG);
	const right = root.right.repr as ast::unary;
	assert(right.op == ast::unop::NOT);
	assert(right.operand.repr is ast::call);
};

@test fn compound_assignment() void = {
	let p = init(strings::toutf8(
		"fn f() void = { x += 1; x = 2; };"), 0)!;
	const u = subunit(&p)!;
	const f = u.decls[0].decl as ast::decl_func;
	const body = (f.body as *ast::expr).repr as ast::block;
	const first = body.exprs[0].repr as ast::assign;
	assert(first.op as ast::binop == ast::binop::ADD);
	assert((body.exprs[1].repr as ast::assign).op is void);
};

@test fn cast_precedence() void = {
	let p = init(strings::toutf8("def x = -a: i64 * b: u8: int;"), 0)!;
	const u = subunit(&p)!;
	const c = u.decls[0].decl as ast::decl_const;
	const root = c.init.repr as ast::binary;
	assert(root.op == ast::binop::MUL);
	const left = root.left.repr as ast::cast;
	assert(left._type.repr as ast::builtin == ast::builtin::I64);
	assert((left.operand.repr as ast::unary).op == ast::unop::NEG);
	const outer = root.right.repr as ast::cast;
	assert(outer._type.repr as ast::builtin == ast::builtin::INT);
	const inner = outer.operand.repr as ast::cast;
	assert(inner._type.repr as ast::builtin == ast::builtin::U8);
};
