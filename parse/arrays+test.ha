use ast;
use lex;
use strings;

@test fn nested_array_type() void = {
	let p = init(strings::toutf8("type m = [2][3]*u8;"), 0)!;
	const u = subunit(&p)!;
	const d = u.decls[0].decl as ast::decl_type;
	const outer = d._type.repr as ast::array_type;
	assert(outer.length.repr as u64 == 2);
	const inner = outer.elem.repr as ast::array_type;
	assert(inner.length.repr as u64 == 3);
	assert(inner.elem.repr is ast::pointer);
};

@test fn literals_and_indexing() void = {
	let p = init(strings::toutf8(
		"def x = [1, [2, 3,],][0] + -a.b[i][j] + len(c);"), 0)!;
	const u = subunit(&p)!;
	const c = u.decls[0].decl as ast::decl_const;
	const root = c.init.repr as ast::binary;
	assert(root.right.repr is ast::len_expr);
	const left = root.left.repr as ast::binary;
	const first = left.left.repr as ast::indexing;
	assert(len((first.object.repr as ast::array_literal).items) == 2);
	const negated = left.right.repr as ast::unary;
	const outer = negated.operand.repr as ast::indexing;
	const inner = outer.object.repr as ast::indexing;
	assert(inner.object.repr is ast::member);
};

@test fn slice_type_rejected() void = {
	let p = init(strings::toutf8("type s = []int;"), 0)!;
	assert(subunit(&p) is lex::error);
};
