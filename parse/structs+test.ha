use ast;
use strings;

@test fn member_chain() void = {
	let p = init(strings::toutf8("def x = -a.b.c + f(d).e;"), 0)!;
	const u = subunit(&p)!;
	const c = u.decls[0].decl as ast::decl_const;
	const root = c.init.repr as ast::binary;
	const negated = root.left.repr as ast::unary;
	const outer = negated.operand.repr as ast::member;
	assert(outer.name == "c");
	assert((outer.object.repr as ast::member).name == "b");
	const right = root.right.repr as ast::member;
	assert(right.name == "e");
	assert(right.object.repr is ast::call);
};

@test fn struct_literals() void = {
	let p = init(strings::toutf8(
		"def x = pt { x = 1, y = n::pt { x = 2, }, };"), 0)!;
	const u = subunit(&p)!;
	const c = u.decls[0].decl as ast::decl_const;
	const literal = c.init.repr as ast::struct_literal;
	assert((literal._type.repr as ast::name).ident[0] == "pt");
	assert(len(literal.fields) == 2);
	assert(literal.fields[0].name == "x");
	const inner = literal.fields[1].value.repr as ast::struct_literal;
	assert(len(inner.fields) == 1);
};
