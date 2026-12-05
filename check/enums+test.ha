// Výčty a jejich hodnoty.

@test fn enums() void = {
	assert(error_count("type e = enum { A, B = 5, C }; fn f() int = C: int + e::B: int;") == 1); // C bez "e::"
	assert(error_count("type e = enum { A, B = 5, C }; fn f() int = e::C: int + e::B: int;") == 0);
	assert(error_count("type e = enum u8 { A = 1, B = A << 2, C }; fn f() e = e::C;") == 0);
	assert(error_count("type e = enum { A, A }; fn f() int = 1;") == 1);
	assert(error_count("type e = enum u8 { A = 300 }; fn f() int = 1;") == 1);
	assert(error_count("type e = enum str { A }; fn f() int = 1;") == 1);
	assert(error_count("type e = enum { A }; type g = enum { A }; fn f() e = g::A;") == 1);
	assert(error_count("type e = enum { A, B }; fn f(x: int) e = x;") == 1);
	assert(error_count("type e = enum { A, B }; fn f() e = 1;") == 0);
	assert(error_count("type e = enum u8 { A }; fn f() u16 = e::A;") == 0);
	assert(error_count("type e = enum u8 { A }; fn f() i16 = e::A;") == 1);
};
