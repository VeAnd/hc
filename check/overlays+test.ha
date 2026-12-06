// union a vložené členy struktur.

@test fn overlay_types() void = {
	assert(error_count("type u = union { a: u8, b: u32 }; fn f() size = size(u);") == 0);
	assert(error_count("type u = union { a: u8, b: u32 }; fn f() u = u { a = 1 };") == 0);
	assert(error_count("type u = union { a: u8, b: u32 }; fn f() u8 = { let x = u { b = 1 }; return x.a; };") == 0);
	assert(error_count("type u = union { a: u8, a: u32 };") == 1);
	assert(error_count("type s = struct { k: u8, union { a: int, b: i64 }, z: u8 }; fn f() s = s { k = 1, z = 2 };") == 0);
	assert(error_count("type s = struct { k: u8, union { a: int, b: i64 }, z: u8 }; fn f(x: s) i64 = x.b;") == 0);
	assert(error_count("type s = struct { k: u8, struct { a: int, b: int } }; fn f() s = s { k = 1, a = 2 };") == 1);
	assert(error_count("type s = struct { k: u8, struct { a: int, b: int } }; fn f() s = s { k = 1, a = 2, ... };") == 0);
};

@test fn embedded_structs() void = {
	assert(error_count("type b = struct { x: int }; type d = struct { b, y: int }; fn f(v: d) int = v.x + v.y;") == 0);
	assert(error_count("type d = struct { x: int, y: int }; type e = struct { d, z: int }; fn f() e = e { x = 1, y = 2, z = 3 };") == 0);
	assert(error_count("type b = struct { x: int }; type d = struct { b, y: int }; fn f(v: d) int = v.q;") == 1);
	assert(error_count("type n = int; type e = struct { n };") == 1);
};

@test fn for_init_lists() void = {
	assert(error_count("fn f() int = { let t = 0; for (let i = 0, j = 10; i < j; i += 1) { t += j; }; return t; };") == 0);
	assert(error_count("fn f() int = { for (let i = 0, j = 1; i < 2; i += 1) { return 1; }; return j; };") == 1);
	assert(error_count("let g: int = @undefined; fn f() int = g;") == 0);
};
