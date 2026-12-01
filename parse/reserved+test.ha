use lex;
use strings;

fn parses(src: str) bool = {
	let p = init(strings::toutf8(src), 0)!;
	return !(subunit(&p) is lex::error);
};

@test fn reserved_names() void = {
	const sources: [_]str = [
		"let size: int = 1;",
		"const match: int = 1;",
		"def null: int = 1;",
		"type u8 = int;",
		"fn int() void;",
		"fn a::abort() void;",
		"fn f(yield: int) void;",
		"type t = struct { a: int, align: int };",
		"fn f() void = { let str: int = 1; };",
		"fn f() void = { const rune: int = 1; };",
		"fn f() void = { x.size = 1; };",
		"fn f() void = { let a: t = t { done = 1 }; };",
		"use void = a::b;",
	];
	for (let src .. sources) {
		assert(!parses(src));
	};
};

@test fn type_names_stay_usable() void = {
	// jména typů a "void" dál platí tam, kam patří
	assert(parses(
		"type t = struct { a: u8, b: []str }; fn f(x: size, y: *int) void = void;"));
	// "_" a slova, která jen začínají vyhrazeným, jsou obyčejná jména
	assert(parses("fn f(_: int, sizes: int, matched: int) void;"));
};
