// Literál struktury s "..." a vícenásobné vazby.

@test fn autofill() void = {
	assert(error_count("type p = struct { x: int, y: int }; fn f() p = p { x = 1, ... };") == 0);
	assert(error_count("type p = struct { x: int, y: int }; fn f() p = p { ... };") == 0);
	assert(error_count("type p = struct { x: int, y: int }; fn f() p = p { x = 1 };") == 1);
	assert(error_count("type p = struct { x: int, q: *int }; fn f() p = p { x = 1, ... };") == 1);
	assert(error_count("type p = struct { x: int, q: *int }; fn f() p = p { x = 1, @undefined ... };") == 0);
	assert(error_count("type p = struct { x: int, q: nullable *int }; fn f() p = p { ... };") == 0);
	assert(error_count("type p = struct { x: int }; fn f() p = p { x = 1, x = 2, ... };") == 1);
};

@test fn binding_lists() void = {
	assert(error_count("fn f() int = { let a = 1, b = a + 1; return a + b; };") == 0);
	assert(error_count("fn f() int = { const a = 1, b = 2; a = 3; return b; };") == 1);
};

@test fn statics() void = {
	assert(error_count("fn f() int = { static let c = 0; c += 1; return c; };") == 0);
	assert(error_count("fn g() int = 1; fn f() int = { static let c = g(); return c; };") == 1);
	assert(error_count("fn f() int = { static let c: [2]int = [1, 2]; return c[1]; };") == 0);
	assert(error_count("static assert(size(int) == 4);") == 0);
	assert(error_count("static assert(size(int) == 8);") == 1);
	assert(error_count("static assert(size(int) == 8, \"msg\");") == 1);
	assert(error_count("fn f() void = { static assert(1 == 1); };") == 0);
	assert(error_count("fn f() void = { static assert(1 == 2); };") == 1);
	assert(error_count("fn f() void = { static foo(1); };") == 1);
	assert(error_count("let t: [3]u8 = [1, 2, 3];") == 0);
};
