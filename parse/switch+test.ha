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

@test fn labeled_forms() void = {
	const items = body_of("fn f() void = { :a { yield :a, 1; }; switch :s (1) { case => yield :s; }; let x: [_]int = [1]; };");
	const b = items[0].repr as ast::block;
	assert(b.label == "a");
	const y = b.exprs[0].repr as ast::yield_expr;
	assert(y.label == "a" && y.value is *ast::expr);
	const s = items[1].repr as ast::switch_expr;
	assert(s.label == "s");
	assert((s.cases[0].body[0].repr as ast::yield_expr).value is null);
	const bind = items[2].repr as ast::binding;
	const t = (bind._type as *ast::_type).repr as ast::array_type;
	assert(t.length is null);
};

@test fn nullable_forms() void = {
	const items = body_of("fn f() void = { let p: nullable *int = null; p is null; p is *int; p as *int; };");
	const t = ((items[0].repr as ast::binding)._type as *ast::_type).repr as ast::pointer;
	assert(t.maybe_null);
	assert((items[0].repr as ast::binding).init.repr is ast::null_literal);
	assert((items[1].repr as ast::type_test)._type is null);
	assert((items[2].repr as ast::type_test)._type is *ast::_type);
	assert(items[3].repr is ast::type_assert);
};

@test fn tuple_forms() void = {
	const items = body_of("fn f() void = { let t: (int, str) = (1, \"a\"); t.0; let (a, _) = t; };");
	const b = items[0].repr as ast::binding;
	assert((b._type as *ast::_type).repr is ast::tuple_type);
	assert(len((b.init.repr as ast::tuple_literal).items) == 2);
	assert((items[1].repr as ast::member).name == "0");
	const u = items[2].repr as ast::unpack_binding;
	assert(len(u.names) == 2 && u.names[1] == "_");
};
