// Bitové operace, posuny, rune, přípony a odvození typu.

@test fn bit_operations() void = {
	assert(error_count(
		"fn f(a: int, b: int) int = a & b | a ^ ~b;") == 0);
	assert(error_count("fn f(a: u8) u8 = ~a >> 1 << 2;") == 0);
	assert(error_count("fn f(a: bool, b: bool) bool = a ^^ b;") == 0);
	assert(error_count(
		"fn f(a: int) bool = a & 1 == 1 && a | 2 != 0;") == 0);
	assert(error_count(
		"fn f(a: int) int = { let x = a; x <<= 1; x |= 1; x &= 7; x ^= 2; x >>= 1; return x; };") == 0);
	assert(error_count(
		"fn f(p: *size) void = { *p <<= 1; *p |= 1; };") == 0);
	assert(error_count(
		"fn f(a: bool) bool = { let x = a; x &&= true; x ||= false; x ^^= true; return x; };") == 0);
	assert(error_count(
		"fn f(p: *bool) void = { *p ^^= true; };") == 0);
};

@test fn bit_operation_errors() void = {
	assert(error_count("fn f(a: bool) bool = ~a;") == 1);
	assert(error_count("fn f(a: bool, b: bool) bool = a & b;") == 1);
	assert(error_count("fn f(a: int, b: int) int = a ^^ b;") == 1);
	assert(error_count("fn f(a: int, b: uint) int = a << b;") == 1);
	assert(error_count("fn f(a: int) int = a << 32;") == 1);
	assert(error_count("fn f(a: u8) u8 = a >> 8;") == 1);
	assert(error_count("fn f(a: int) int = a << -1;") == 1);
	assert(error_count("fn f(a: int) int = a << 31;") == 0);
	assert(error_count("fn f(a: size) size = a << 63;") == 0);
	assert(error_count(
		"fn f(p: *bool) void = { *p &&= true; };") == 1);
	assert(error_count("fn f(a: int) void = { a &&= true; };") == 1);
};

@test fn runes() void = {
	assert(error_count("fn f() rune = 'a';") == 0);
	assert(error_count("fn f(a: rune, b: rune) bool = a == b || a != 'x';") == 0);
	assert(error_count("fn f(a: rune) u32 = a: u32;") == 0);
	assert(error_count("fn f(a: u8) rune = a: rune;") == 0);
	assert(error_count("fn f() rune = 97: rune;") == 0);
	assert(error_count("fn f(a: *rune) rune = *a;") == 0);
	assert(error_count("let g: rune = 'x'; fn f() rune = g;") == 0);
	assert(error_count("fn f() int = 'a';") == 1);
	assert(error_count("fn f() rune = 97;") == 1);
	assert(error_count("fn f(a: rune) rune = a + 1;") == 1);
	assert(error_count("fn f(a: rune, b: rune) bool = a < b;") == 1);
	assert(error_count("fn f(a: rune) rune = -a;") == 1);
	assert(error_count("fn f(a: rune) rune = ~a;") == 1);
};

@test fn suffixes() void = {
	assert(error_count("fn f() u8 = 255u8;") == 0);
	assert(error_count("fn f() i8 = -128i8;") == 0);
	assert(error_count("fn f() size = 1z + 2z;") == 0);
	assert(error_count("fn f() u8 = 300u8;") == 0); // zkrácení
	assert(error_count("fn f() int = 5u8;") == 1);
	assert(error_count("fn f() u8 = 5i8;") == 1);
	assert(error_count("fn f() u64 = -1u64;") == 1);
	assert(error_count("fn f(a: u8) u8 = a + 1u8;") == 0);
	assert(error_count("fn f(a: u8) u8 = a + 1u16;") == 1);
};

@test fn local_inference() void = {
	assert(error_count("fn f() int = { let a = 5; return a; };") == 0);
	assert(error_count("fn f() int = { const a = 5; return a; };") == 0);
	assert(error_count("fn f() i64 = { let a = 3000000000; return a; };") == 0);
	assert(error_count("fn f() int = { let a = 3000000000; return a; };") == 1);
	assert(error_count("fn f() u64 = { let a = 18446744073709551615; return a; };") == 0);
	assert(error_count("fn f() int = { let a = 1 + 2 * 3; return a; };") == 0);
	assert(error_count("fn f() int = { let a = -5 << 1; return a; };") == 0);
	assert(error_count("fn f() size = { let a = 5z; return a; };") == 0);
	assert(error_count("fn f(x: u8) u8 = { let a = x; return a; };") == 0);
	assert(error_count("fn f() bool = { let a = 1 < 2; return a; };") == 0);
	assert(error_count("fn f() bool = { let a = true; return a; };") == 0);
	assert(error_count("fn f() rune = { let a = 'a'; return a; };") == 0);
	assert(error_count("fn f() int = { let a = [1, 2, 3]; return a[1]; };") == 0);
	assert(error_count("fn f() size = { let a = [1, 2z]; return a[1]; };") == 0);
	assert(error_count("fn f() i64 = { let a = [1, 3000000000]; return a[1]; };") == 0);
	assert(error_count("fn f() size = { let a = \"abc\"; return len(a); };") == 0);
	assert(error_count("fn f() int = { let a = 1; let p = &a; return *p; };") == 0);
	assert(error_count("type s = struct { x: int }; fn f() int = { let a = s { x = 1 }; return a.x; };") == 0);
	assert(error_count("fn g() size = 1; fn f() size = { let a = g(); return a; };") == 0);
	assert(error_count("fn f() void = { for (let i = 0; i < 3; i += 1) void; };") == 0);
	// proměnná dostane int, ne typ použití
	assert(error_count("fn f() size = { let a = 1; return a; };") == 1);
	assert(error_count("fn f() void = { let a = 1; a = 2z; };") == 1);
	assert(error_count("fn f() void = { let a = []; };") == 1);
	assert(error_count("fn f() void = { let a = nic; };") == 1);
	assert(error_count("fn f() void = { const a = 1; a = 2; };") == 1);
};

@test fn global_inference() void = {
	assert(error_count("def x = 5; fn f() int = x;") == 0);
	assert(error_count("def x = 5z; fn f() size = x;") == 0);
	assert(error_count("def x = 3000000000; fn f() i64 = x;") == 0);
	assert(error_count("def x = 1 << 4; fn f() int = x;") == 0);
	assert(error_count("def x = 'a'; fn f() rune = x;") == 0);
	assert(error_count("def x = \"s\"; fn f() str = x;") == 0);
	assert(error_count("def y = x + 1; def x = 5; fn f() int = y;") == 0);
	assert(error_count("let g = 5; fn f() int = g;") == 0);
	assert(error_count("const g = true; fn f() bool = g;") == 0);
	// pole v globální proměnné zatím nejsou ani s napsaným typem
	assert(error_count("let g = [1, 2]; fn f() int = g[1];") == 1);
	// "def" z čísla bez přípony se přizpůsobí místu použití
	assert(error_count("def x = 5; fn f() size = x;") == 0);
	assert(error_count("def x = 5; fn f() u8 = x; fn g() i64 = x;") == 0);
	assert(error_count("def x = 300; fn f() u8 = x;") == 1);
	assert(error_count("def x = -1; fn f() i8 = x;") == 0);
	assert(error_count("def x = -1; fn f() u8 = x;") == 1);
	assert(error_count("def x = -129; fn f() i8 = x;") == 1);
	assert(error_count("def x = 5; def y = x * 2; fn f() size = y;") == 0);
	assert(error_count("def x = 5; fn f() int = { let a = x; return a; };") == 0);
	assert(error_count("def x = 5; fn f() size = { let a = x; return a; };") == 1);
	assert(error_count("def x = 5; fn f() bool = x;") == 1);
	// s typem je konstanta pevná
	assert(error_count("def x: int = 5; fn f() size = x;") == 1);
	assert(error_count("def x = 5i; fn f() size = x;") == 1);
};
