use ast;
use strings;

@test fn defer_and_labels() void = {
	let p = init(strings::toutf8(
		"fn f() void = { for :a (true) { defer g(); break :a; continue; }; };"), 0)!;
	const u = subunit(&p)!;
	const f = u.decls[0].decl as ast::decl_func;
	const body = (f.body as *ast::expr).repr as ast::block;
	const loop = body.exprs[0].repr as ast::for_loop;
	assert(loop.label == "a");
	const items = (loop.body.repr as ast::block).exprs;
	assert(items[0].repr is ast::defer_expr);
	assert((items[1].repr as ast::break_stmt).label == "a");
	assert((items[2].repr as ast::continue_stmt).label == "");
};
