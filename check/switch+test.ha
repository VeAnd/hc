// Hodnoty z if, bloků a switch; yield.

@test fn value_if() void = {
	assert(error_count("fn f(c: bool) int = if (c) 1 else 2;") == 0);
	assert(error_count(
		"fn f(c: bool) int = if (c) 1 else if (!c) 2 else 3;") == 0);
	assert(error_count("fn f(c: bool) int = { let x = if (c) 1 else 2; return x; };") == 0);
	assert(error_count("fn f(c: bool) int = { let x: int = if (c) return 1 else 2; return x; };") == 0);
	assert(error_count("fn f(c: bool) str = if (c) \"a\" else \"b\";") == 0);
	assert(error_count("fn f(c: bool) int = if (c) 1;") == 1);
	assert(error_count("fn f(c: bool) int = if (c) 1 else true;") == 1);
};

@test fn yield_blocks() void = {
	assert(error_count("fn f() int = { let x: int = { yield 5; }; return x; };") == 0);
	assert(error_count("fn f(c: bool) int = { let x: int = { if (c) yield 1; yield 2; }; return x; };") == 0);
	assert(error_count("fn f() int = { let x: int = { 5; }; return x; };") == 1);
	assert(error_count("fn f() void = { yield 1; };") == 1);
	assert(error_count("fn f() void = { yield; };") == 0);
};

@test fn switches() void = {
	assert(error_count("fn f(a: int) int = switch (a) { case 1 => yield 10; case 2, 3 => yield 20; case => yield 0; };") == 0);
	assert(error_count("fn f(a: bool) int = switch (a) { case true => yield 1; case false => yield 2; };") == 0);
	assert(error_count("fn f(a: rune) int = switch (a) { case 'a' => yield 1; case => yield 2; };") == 0);
	assert(error_count("fn f(a: int) void = { switch (a) { case 1 => return; case => void; }; };") == 0);
	assert(error_count("fn f(a: int) int = switch (a) { case 1 => yield 1; };") == 1);
	assert(error_count("fn f(a: int) int = switch (a) { case 1 => yield 1; case 1 => yield 2; case => yield 0; };") == 1);
	assert(error_count("fn f(a: int, b: int) int = switch (a) { case b => yield 1; case => yield 0; };") == 1);
	assert(error_count("fn f(a: int) int = switch (a) { case => yield 1; case => yield 2; };") == 1);
	assert(error_count("fn f(a: str) int = switch (a) { case \"x\" => yield 1; case => yield 2; };") == 0);
	assert(error_count("fn f(a: str) int = switch (a) { case \"x\" => yield 1; case \"x\" => yield 2; case => yield 0; };") == 1);
	assert(error_count("fn f(a: str, b: str) int = switch (a) { case b => yield 1; case => yield 2; };") == 1);
	assert(error_count("fn f(a: str) int = switch (a) { case \"x\" => yield 1; };") == 1);
};

@test fn labeled_yield() void = {
	assert(error_count("fn f() int = { let x: int = :out { for (true) { yield :out, 5; }; }; return x; };") == 0);
	assert(error_count("fn f(c: bool) int = { return :out { if (c) yield :out, 1; yield :out, 2; }; };") == 0);
	assert(error_count("fn f(a: int) int = switch :s (a) { case 1 => { yield :s, 3; }; case => yield 4; };") == 0);
	assert(error_count("fn f() int = { let x: int = :a { let y: int = :b { yield :a, 1; }; yield y; }; return x; };") == 0);
	assert(error_count("fn f() int = { let x: int = :a { yield :b, 1; }; return x; };") == 1);
	assert(error_count("fn f() int = { let x: int = :a { yield :a; }; return x; };") == 1);
};
