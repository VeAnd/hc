use ast;
use lex;
use strings;

@test fn nested_array_type() void = {
	let p = init(strings::toutf8("type m = [2][3]*u8;"), 0)!;
	const u = subunit(&p)!;
	const d = u.decls[0].decl as ast::decl_type;
	const outer = d._type.repr as ast::array_type;
	assert((outer.length as *ast::expr).repr as u64 == 2);
	const inner = outer.elem.repr as ast::array_type;
	assert((inner.length as *ast::expr).repr as u64 == 3);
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

@test fn slice_types() void = {
	let p = init(strings::toutf8("type s = [][]*u8; type e = [2][]int;"),
		0)!;
	const u = subunit(&p)!;
	const s = u.decls[0].decl as ast::decl_type;
	const outer = s._type.repr as ast::slice_type;
	const inner = outer.elem.repr as ast::slice_type;
	assert(inner.elem.repr is ast::pointer);
	const e = u.decls[1].decl as ast::decl_type;
	const array = e._type.repr as ast::array_type;
	assert(array.elem.repr is ast::slice_type);
};

@test fn slicing_forms() void = {
	let p = init(strings::toutf8(
		"def x = [a[..], a[1..], a[..2], a[i..j + 1], []];"), 0)!;
	const u = subunit(&p)!;
	const c = u.decls[0].decl as ast::decl_const;
	const items = (c.init.repr as ast::array_literal).items;
	assert(len(items) == 5);
	const all = items[0].repr as ast::slicing;
	assert(all.start == null && all.end == null);
	const tail = items[1].repr as ast::slicing;
	assert(tail.start != null && tail.end == null);
	const head = items[2].repr as ast::slicing;
	assert(head.start == null && head.end != null);
	const middle = items[3].repr as ast::slicing;
	assert(middle.start != null);
	assert((middle.end as *ast::expr).repr is ast::binary);
	assert(len((items[4].repr as ast::array_literal).items) == 0);
};

@test fn slicing_errors() void = {
	const sources: [_]str = [
		"def x = a[];", "def x = a[1..2..3];", "def x = a[1, 2];",
		"def x = a[..;",
	];
	for (let src .. sources) {
		let p = init(strings::toutf8(src), 0)!;
		assert(subunit(&p) is lex::error);
	};
};
