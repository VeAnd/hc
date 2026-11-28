use ast;
use lex;
use strings;

@test fn for_forms() void = {
	let p = init(strings::toutf8(
		"fn f() void = { for (true) break; for (true; continue) void; for (let i: int = 0; i < 3; i = i + 1) void; };"), 0)!;
	const u = subunit(&p)!;
	const f = u.decls[0].decl as ast::decl_func;
	const body = (f.body as *ast::expr).repr as ast::block;
	assert(len(body.exprs) == 3);

	const first = body.exprs[0].repr as ast::for_loop;
	assert(first.init == null && first.after == null);
	assert(first.body.repr is ast::break_stmt);

	const second = body.exprs[1].repr as ast::for_loop;
	assert(second.init == null);
	assert((second.after as *ast::expr).repr is ast::continue_stmt);

	const third = body.exprs[2].repr as ast::for_loop;
	assert((third.init as *ast::expr).repr is ast::binding);
	assert((third.after as *ast::expr).repr is ast::assign);
};

@test fn binding_without_condition() void = {
	let p = init(strings::toutf8(
		"fn f() void = { for (let i: int = 0) void; };"), 0)!;
	assert(subunit(&p) is lex::error);
};
