// Tagované unie.

@test fn unions() void = {
	assert(error_count("fn f() (int | str) = 1;") == 0);
	assert(error_count("fn f() (int | str) = \"a\";") == 0);
	assert(error_count("fn f(u: (int | str)) bool = u is int;") == 0);
	assert(error_count("fn f(u: (int | str)) int = u as int;") == 0);
	assert(error_count("fn f(u: (int | str)) (int | str | void) = u;") == 0);
	assert(error_count("fn f() ((int | str) | bool) = true;") == 0);
	assert(error_count("fn f() int = { let x = 5: (int | str); return x as int; };") == 0);
	assert(error_count("fn f() (u8 | u16) = 1;") == 1);
	assert(error_count("fn f() (int | str) = true;") == 1);
	assert(error_count("fn f() (int | int) = 1;") > 0);
	assert(error_count("fn f(u: (int | str | void)) (int | str) = u;") == 1);
	assert(error_count("fn f(u: (int | str)) bool = u is bool;") == 1);
	assert(error_count("fn f(u: (int | str)) bool = u is null;") == 1);
	assert(error_count("fn f(u: (int | str)) str = u as int;") == 1);
	assert(error_count("fn f(u: (int | str)) int = u;") == 1);
	assert(error_count("fn f(u: (int | opaque)) int = 1;") == 1);
};
