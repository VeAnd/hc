// Tagované unie v typech.
use ast;
use strings;

@test fn union_types() void = {
	let p = init(strings::toutf8(
		"type t = (int | str | void); type u = (int, str);"), 0)!;
	const unit = subunit(&p)!;
	const a = (unit.decls[0].decl as ast::decl_type)._type;
	assert(len((a.repr as ast::union_type).members) == 3);
	const b = (unit.decls[1].decl as ast::decl_type)._type;
	assert(b.repr is ast::tuple_type);
};

@test fn misplaced_bar() void = {
	assert(!parses("type t = (int |);"));
	assert(!parses("type t = (int | str, int);"));
	assert(!parses("type t = (int, str | int);"));
};
