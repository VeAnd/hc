// nullable ukazatele.

@test fn nullable_pointers() void = {
	assert(error_count("fn f() nullable *int = null;") == 0);
	assert(error_count("fn f(p: *int) nullable *int = p;") == 0);
	assert(error_count("fn f(p: nullable *int) bool = p is null;") == 0);
	assert(error_count("fn f(p: nullable *int) bool = p == null;") == 0);
	assert(error_count("fn f(p: nullable *int) int = *(p as *int);") == 0);
	assert(error_count("fn f() *int = null;") == 1);
	assert(error_count("fn f(p: nullable *int) int = *p;") == 1);
	assert(error_count("fn f(p: nullable *int) *int = p;") == 1);
	assert(error_count("fn f() void = { let p = null; };") == 1);
	assert(error_count("fn f(p: *int) bool = p is null;") == 1);
	assert(error_count("fn f(p: nullable *int) *u8 = p as *u8;") == 1);
};
