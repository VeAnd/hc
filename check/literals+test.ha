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
