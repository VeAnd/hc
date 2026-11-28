use ast;
use strings;

@test fn address_and_dereference() void = {
	let p = init(strings::toutf8(
		"fn f() void = { *p = &x; **q += *p * *p; };"), 0)!;
	const u = subunit(&p)!;
	const f = u.decls[0].decl as ast::decl_func;
	const body = (f.body as *ast::expr).repr as ast::block;

	const first = body.exprs[0].repr as ast::assign;
	assert((first.target.repr as ast::unary).op == ast::unop::DEREF);
	assert((first.value.repr as ast::unary).op == ast::unop::ADDR);

	const second = body.exprs[1].repr as ast::assign;
	assert(second.op as ast::binop == ast::binop::ADD);
	const outer = second.target.repr as ast::unary;
	assert((outer.operand.repr as ast::unary).op == ast::unop::DEREF);
	const product = second.value.repr as ast::binary;
	assert(product.op == ast::binop::MUL);
	assert((product.right.repr as ast::unary).op == ast::unop::DEREF);
};
