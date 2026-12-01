@test fn integer_arithmetic() void = {
	assert(error_count(
		"fn f(a: u8, b: i64, c: u16) i64 = a: i64 + b * c: i64;") == 0);
	assert(error_count("fn f() i64 = 5000000000: i64;") == 0);
	assert(error_count(
		"def A: u8 = 200; def B: u8 = A + 100; def C: i64 = A: i64 * 1000; fn f() u8 = B;") == 0);
};

@test fn integer_limits() void = {
	assert(error_count(
		"fn f() u8 = 255; fn g() i8 = -128; fn h() u64 = 18446744073709551615; fn i() i64 = -9223372036854775808;") == 0);
	assert(error_count("fn f() u8 = 256;") == 1);
	assert(error_count("fn f() i8 = 128;") == 1);
	assert(error_count("fn f() i8 = -129;") == 1);
	assert(error_count("fn f() u8 = 300: u8;") == 1);
};

@test fn cast_aliases() void = {
	assert(error_count(
		"type byte = u8; fn f(a: byte) u8 = a: u8; fn g(a: u8) byte = a: byte;") == 0);
};

@test fn mixed_types() void = {
	assert(error_count("fn f(a: u8) u8 = -a;") == 1);
	assert(error_count("fn f(a: u8, b: u16) u8 = a + b;") == 1);
	assert(error_count("fn f(a: i64) int = a;") == 1);
};

@test fn cast_errors() void = {
	assert(error_count("fn f(a: int) u8 = a: u16;") == 1);
	assert(error_count("fn f(a: bool) int = a: int;") == 1);
	assert(error_count("fn f(p: *int) int = p: int;") == 1);
	assert(error_count("fn f(a: int) int = a: neznamy;") == 1);
	// chyba v typu se ohlásí jen jednou, i když ho hledá porovnání
	assert(error_count("fn f(a: int) bool = a: neznamy == 1;") == 1);
};

@test fn integer_globals() void = {
	let ctx = context { ... };
	run(&ctx, "def A: u8 = 200; let x: u8 = A + 100; let y: i8 = 127: i8 + 1; let z: int = 4294967295: u32: int;");
	assert(len(ctx.diags) == 0);
	assert(len(ctx.globals) == 3);
	assert(ctx.globals[0].value == 44);
	assert(ctx.globals[1].value: i64 == -128);
	assert(ctx.globals[2].value: i64 == -1);
};
