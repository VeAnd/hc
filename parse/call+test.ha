use ast;
use strings;

@test fn parameters_and_call() void = {
	let p = init(strings::toutf8(
		"fn f(a: int, b: int,) int = 1 + f(a, b * 2,);"), 0)!;
	const u = subunit(&p)!;
	const f = u.decls[0].decl as ast::decl_func;
	const prototype = f.prototype.repr as ast::func_type;
	assert(len(prototype.params) == 2);
	assert(prototype.params[1].name == "b");
	const body = f.body as *ast::expr;
	const sum = body.repr as ast::binary;
	const c = sum.right.repr as ast::call;
	assert(len(c.args) == 2);
};
