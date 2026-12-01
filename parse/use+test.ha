use ast;
use lex;
use strings;

fn imports(src: str) []ast::import = {
	let p = init(strings::toutf8(src), 0)!;
	return subunit(&p)!.imports;
};

@test fn use_forms() void = {
	const u = imports(
		"use a; use b = c::d; use e::f::{g, h,}; use i::j::*; use k::{l};");
	assert(len(u) == 5);
	assert(u[0].bindings is void);
	assert(u[1].bindings as ast::import_alias == "b");
	assert(len(u[1].ident) == 2 && u[1].ident[1] == "d");
	const members = u[2].bindings as ast::import_members;
	assert(len(members) == 2 && members[1] == "h");
	assert(len(u[2].ident) == 2 && u[2].ident[1] == "f");
	assert(u[3].bindings is ast::import_wildcard);
	assert(len(u[3].ident) == 2 && u[3].ident[1] == "j");
	assert(len(u[4].bindings as ast::import_members) == 1);
};

@test fn use_errors() void = {
	const sources: [_]str = [
		"use a::;",
		"use a::{};",
		"use a::{x y};",
		"use a::{x::y};",
		"use a::*::b;",
		"use b = c::*;",
		"use b = c::{x};",
		"use a::b = c;",
		"use a::{int};",
		"fn f() void = void; use a;",
	];
	for (let src .. sources) {
		let p = init(strings::toutf8(src), 0)!;
		assert(subunit(&p) is lex::error);
	};
};

@test fn module_names() void = {
	const id = module_name("geom::vec")!;
	assert(len(id) == 2 && id[1] == "vec");
	assert(module_name("geom::") is lex::error);
	assert(module_name("geom vec") is lex::error);
	assert(module_name("") is lex::error);
};
