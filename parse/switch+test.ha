use ast;
use strings;

fn body_of(src: str) []*ast::expr = {
	let p = init(strings::toutf8(src), 0)!;
	const unit = subunit(&p)!;
	const f = unit.decls[0].decl as ast::decl_func;
	return ((f.body as *ast::expr).repr as ast::block).exprs;
};

@test fn switch_forms() void = {
	const items = body_of("fn f(a: int) int = { return switch (a) { case 1, 2 => yield 3; case => { yield 4; }; }; };");
	const r = items[0].repr as ast::return_expr;
	const s = (r.value as *ast::expr).repr as ast::switch_expr;
	assert(len(s.cases) == 2);
	assert(len(s.cases[0].options) == 2);
	assert(len(s.cases[1].options) == 0);
};

@test fn yield_forms() void = {
	const items = body_of("fn f() void = { yield; yield 1; };");
	assert((items[0].repr as ast::yield_expr).value is null);
	assert((items[1].repr as ast::yield_expr).value is *ast::expr);
};

@test fn expandable_array() void = {
	const items = body_of("fn f() void = { [1, 2...]; [3]; };");
	assert((items[0].repr as ast::array_literal).expand);
	assert(!(items[1].repr as ast::array_literal).expand);
};
