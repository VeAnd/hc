// "const" v typech a size(T).

@test fn const_types() void = {
	assert(error_count("fn f(a: const []int, b: *const int, c: const str) int = *b + a[0];") == 0);
	assert(error_count("fn f(a: const []int) int = { a[0] = 1; return 1; };") == 1);
	assert(error_count("fn f(a: []int) int = { a[0] = 1; return 1; };") == 0);
	assert(error_count("fn f(a: const int) int = { a = 1; return a; };") == 1);
	assert(error_count("type t = struct { a: const int, b: *const u8 };") == 0);
};

@test fn sizes() void = {
	assert(error_count("def N: size = size(int) + 1; fn f() size = N;") == 0);
	assert(error_count("fn f() size = size(*u8);") == 0);
	assert(error_count("fn f() int = size(int);") == 1);
	assert(error_count("fn f() size = size(nothing);") == 1);
};
