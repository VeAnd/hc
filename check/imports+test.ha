use ast;
use parse;
use strings;

fn parsed(src: str) ast::subunit = {
	let p = parse::init(strings::toutf8(src), 0)!;
	return parse::subunit(&p)!;
};

// Zkontroluje modul geom::vec, modul other a potom program, který smí mít
// dva soubory. Vrátí kontext po kontrole.
fn with_modules(first: str, second: str) context = {
	let ctx = context { ... };
	let vec: []ast::subunit = [];
	append(vec, parsed(
		"export def SIZE: size = 2; export let calls: int = 0; "
		"export type point = struct { x: int, y: int }; "
		"export fn one() int = hidden(); fn hidden() int = 1;"))!;
	dependency(&ctx, ["geom", "vec"], vec)!;
	let other: []ast::subunit = [];
	append(other, parsed("export fn one() int = 2; export fn two() int = 2;"))!;
	dependency(&ctx, ["other"], other)!;
	assert(len(ctx.diags) == 0);
	let subs: []ast::subunit = [];
	append(subs, parsed(first))!;
	append(subs, parsed(second))!;
	unit(&ctx, subs)!;
	return ctx;
};

fn import_errors(src: str) size = {
	const ctx = with_modules(src, "");
	return len(ctx.diags);
};

// Symbol funkce, kterou volá první funkce programu.
fn called(src: str) str = {
	const ctx = with_modules(src, "");
	assert(len(ctx.diags) == 0);
	const body = ctx.funcs[0].body as *expr;
	return (body.value as call).symbol;
};

@test fn import_forms() void = {
	assert(called("use geom::vec; fn f() int = vec::one();")
		== "geom.vec.one");
	assert(called("use geom::vec; fn f() int = geom::vec::one();")
		== "geom.vec.one");
	assert(called("use v = geom::vec; fn f() int = v::one();")
		== "geom.vec.one");
	assert(called("use geom::vec::{one}; fn f() int = one();")
		== "geom.vec.one");
	assert(called("use geom::vec::*; fn f() int = one();")
		== "geom.vec.one");
};

@test fn imported_values() void = {
	assert(import_errors(
		"use geom::vec; fn f() int = { let a: [vec::SIZE]vec::point = [vec::point { x = 1, y = 2 }, vec::point { x = 3, y = 4 }]; let p: *int = &vec::calls; vec::calls += a[1].y; return *p; };") == 0);
};

@test fn imported_names_are_limited() void = {
	const sources: [_]str = [
		"fn f() int = geom::vec::one();",
		"use geom::vec; fn f() int = one();",
		"use geom::vec; fn f() int = vec::hidden();",
		"use v = geom::vec; fn f() int = vec::one();",
		"use geom::vec::{one}; fn f() int = vec::one();",
		"use geom::vec::*; fn f() int = vec::one();",
		"use geom::vec::{one}; fn f() int = two();",
		"use geom::vec::{hidden}; fn f() int = 1;",
		"use geom::vec::{nothing}; fn f() int = 1;",
		"use nothing; fn f() int = 1;",
	];
	for (let src .. sources) {
		assert(import_errors(src) == 1);
	};
};

@test fn import_precedence() void = {
	// vlastní deklarace má přednost před importovanou
	assert(called("use geom::vec::*; fn f() int = one(); fn one() int = 3;")
		== "one");
	// pozdější "use" má přednost před dřívějším
	assert(called("use geom::vec::*; use other::*; fn f() int = one();")
		== "other.one");
	assert(called("use other::*; use geom::vec::*; fn f() int = one();")
		== "geom.vec.one");
	// lokální proměnná zastíní importovanou funkci
	assert(import_errors(
		"use other::*; fn f() int = { let one: int = 1; return one(); };")
		== 1);
};

@test fn imports_belong_to_file() void = {
	const ok = with_modules("use other; fn f() int = g();",
		"use other = geom::vec; fn g() int = other::one();");
	assert(len(ok.diags) == 0);
	const body = ok.funcs[1].body as *expr;
	assert((body.value as call).symbol == "geom.vec.one");
	const missing = with_modules("use other; fn f() int = other::two();",
		"fn g() int = other::two();");
	assert(len(missing.diags) == 1);
};

@test fn dependency_output() void = {
	// z cizích modulů se negeneruje kód ani data
	const ctx = with_modules("fn f() void = void;", "");
	assert(len(ctx.funcs) == 1);
	assert(len(ctx.globals) == 0);
};

@test fn module_symbols() void = {
	let ctx = context { ns = ["a", "b"], ... };
	run(&ctx, "let v: int = 1; fn f() int; fn c::g() int; export fn main(x: int) int = x + v + f() + c::g(); fn memcmp() void = void;");
	assert(len(ctx.diags) == 0);
	assert(ctx.globals[0].symbol == "a.b.v");
	assert(ctx.funcs[0].symbol == "a.b.f");
	assert(ctx.funcs[1].symbol == "c.g");
	assert(ctx.funcs[2].symbol == "a.b.main");
	assert(ctx.funcs[3].symbol == "a.b.memcmp");
};

@test fn unexported_types() void = {
	const rejected: [_]str = [
		"type t = int; export fn f(x: t) void = void;",
		"type t = int; export fn f() t = 1;",
		"type t = int; export fn f(x: *t) void;",
		"type t = int; export let v: t = 1;",
		"type t = int; export def D: t = 1;",
		"type t = int; export type u = []t;",
		"type t = int; export type u = [2]t;",
		"type t = int; export type u = struct { x: *t };",
	];
	for (let src .. rejected) {
		assert(error_count(src) == 1);
	};
	assert(error_count(
		"def N: size = 2; type t = int; export type u = [N]int; export fn f() void = { let x: t = 1; }; fn g(x: t) void = void;")
		== 0);
};

@test fn published_modules() void = {
	// tak postupuje "hc build": každý modul se zkontroluje celý
	let ctx = context { ns = ["lib"], ... };
	run(&ctx, "export let n: int = 1; export fn f() int = n;");
	assert(len(ctx.diags) == 0);
	assert(len(ctx.funcs) == 1 && len(ctx.globals) == 1);
	publish(&ctx)!;
	assert(len(ctx.ns) == 0);
	assert(len(ctx.funcs) == 0 && len(ctx.globals) == 0);
	run(&ctx, "use lib; export fn f() int = lib::f() + lib::n;");
	assert(len(ctx.diags) == 0);
	assert(len(ctx.funcs) == 1 && len(ctx.globals) == 0);
	assert(ctx.funcs[0].symbol == "f");
};
