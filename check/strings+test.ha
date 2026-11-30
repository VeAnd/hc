@test fn string_values() void = {
	const sources: [_]str = [
		`fn f() str = "abc";`,
		`fn f(a: str) str = { let b: str = a; b = ""; return b; };`,
		`type pt = struct { name: str, tags: [2]str }; fn f(p: *pt) str = { p.name = p.tags[1]; return p.name; };`,
		`fn f(a: []str, p: *str) void = { a[0] = *p; *p = a[1]; };`,
		`fn f() bool = { let s: str = "a"; let p: *str = &s; return *p == "a" && "b" != s; };`,
		`type name = str; fn f(n: name) bool = n == "x" && "x": name == n;`,
		`type name = str; fn f(n: name) str = n: str;`,
		`fn g() str; fn f(p: **str) size = len("abc") + len(g()) + len(p) + len(*p);`,
		`type pt = struct { name: str }; fn f(a: [2]pt) size = len(a[1].name);`,
	];
	for (let src .. sources) {
		assert(error_count(src) == 0);
	};
};

@test fn string_errors() void = {
	const sources: [_]str = [
		`fn f() int = "abc";`,
		`fn f() str = 1;`,
		`fn f(a: str, b: str) bool = a < b;`,
		`fn f(a: str) bool = a == 1;`,
		`fn f(a: str) str = a + "x";`,
		`fn f(a: str) void = { a += "x"; };`,
		`fn f(p: *str) void = { *p += "x"; };`,
		`fn f(a: str) u8 = a[0];`,
		`fn f(a: str) str = a[1..];`,
		`fn f(a: str) *u8 = a: *u8;`,
		`fn f(a: int) str = a: str;`,
		`fn f(a: str) int = len(a);`,
		`type name = str; fn f(n: name) str = n;`,
		`fn f() void = { let p: *str = &"abc"; };`,
		`fn f(a: str) size = a.length;`,
		`fn f(a: int) size = len(a);`,
	];
	for (let src .. sources) {
		assert(error_count(src) == 1);
	};
};

@test fn string_constants() void = {
	const sources: [_]str = [
		`def A: str = "a"; def B: str = A; fn f() str = B; fn g() size = len(A);`,
		`def A: str = "a"; def SAME: bool = A == "a" && A != "b"; fn f() bool = SAME;`,
		`type name = str; def A: name = "a": name; fn f() name = A;`,
		`let s: str = "a"; const t: str = "" "b"; fn f() bool = { s = t; return s == t; };`,
		`def A: str = "a"; export let s: str = A;`,
		`let x: str; fn f() str = x;`,
	];
	for (let src .. sources) {
		assert(error_count(src) == 0);
	};
};

@test fn string_constant_errors() void = {
	const sources: [_]str = [
		`def A: str = 1;`,
		`def A: int = "a";`,
		`def A: str = "a"; fn f() int = A;`,
		`def A: str = "a"; fn f() void = { A = "b"; };`,
		`def A: str = "a"; fn f() void = { let p: *str = &A; };`,
		`const s: str = "a"; fn f() void = { s = "b"; };`,
		`const s: str = "a"; fn f() void = { let p: *str = &s; };`,
		`let a: str = "a"; let b: str = a;`,
		`def A: str = B; def B: str = A;`,
	];
	for (let src .. sources) {
		assert(error_count(src) == 1);
	};
};

@test fn string_global_data() void = {
	let ctx = context { ... };
	run(&ctx, `export let s: str = "ahoj"; let n: int = 3;`);
	assert(len(ctx.diags) == 0);
	assert(len(ctx.globals) == 2);
	assert((ctx.globals[0].text as string_constant).data == "ahoj");
	assert(ctx.globals[1].text is void);
};
