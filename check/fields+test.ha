@test fn field_access() void = {
	assert(error_count(
		"type pt = struct { x: int, y: int }; fn f(p: *pt) int = p.x + p.y;") == 0);
	assert(error_count(
		"type pt = struct { x: int, y: int }; type rc = struct { min: pt, max: pt }; fn f() int = { let r: rc = rc { min = pt { x = 1, y = 2 }, max = pt { y = 4, x = 3 } }; r.max.x += r.min.y; const p: *rc = &r; p.min.x = 5; let q: *int = &p.min.y; *q = (*p).max.x; return r.min.x; };") == 0);
	assert(error_count(
		"type pt = struct { x: int }; fn f(p: **pt) int = p.x;") == 0);
	assert(error_count(
		"type s = struct { ok: bool }; fn f(a: *s) int = { if (a.ok) return 1; return 0; };") == 0);
	assert(error_count(
		"type node = struct { value: int, next: *node }; fn f(n: *node) int = n.next.value;") == 0);
	// pole, které zatím neumíme, ostatním nepřekáží
	assert(error_count(
		"type s = struct { name: str, n: int }; fn f(p: *s) int = p.n;") == 0);
};

@test fn field_errors() void = {
	assert(error_count(
		"type pt = struct { x: int }; fn f(p: *pt) int = p.z;") == 1);
	assert(error_count("fn f(a: int) int = a.x;") == 1);
	assert(error_count("fn f() int = nic.x;") == 1);
	assert(error_count(
		"type pt = struct { x: int }; fn f(p: *pt) u8 = p.x;") == 1);
	assert(error_count(
		"type pt = struct { x: int }; fn f() void = { const a: pt = pt { x = 1 }; a.x = 2; };") == 1);
	assert(error_count(
		"type pt = struct { x: int }; fn f() void = { const a: pt = pt { x = 1 }; let p: *int = &a.x; };") == 1);
	assert(error_count("type n = *n; fn f(a: n) int = a.x;") == 1);
	assert(error_count(
		"type s = struct { name: str }; fn f(p: *s) void = { let q: *str = &p.name; };") == 1);
};

@test fn literals() void = {
	assert(error_count(
		"type pt = struct { x: int, y: u8 }; fn f(p: *pt) void = { *p = pt { y = 255, x = -1 }; };") == 0);
};

@test fn literal_errors() void = {
	assert(error_count(
		"type pt = struct { x: int, y: int }; fn f() void = { let a: pt = pt { x = 1 }; };") == 1);
	assert(error_count(
		"type pt = struct { x: int, y: int }; fn f() void = { let a: pt = pt { x = 1, y = 2, z = 3 }; };") == 1);
	assert(error_count(
		"type pt = struct { x: int, y: int }; fn f() void = { let a: pt = pt { x = 1, x = 2, y = 3 }; };") == 1);
	assert(error_count(
		"type pt = struct { x: int, y: int }; fn f() void = { let a: pt = pt { x = true, y = 2 }; };") == 1);
	assert(error_count(
		"type a = struct { x: int }; type b = struct { x: int }; fn f() void = { let v: a = b { x = 1 }; };") == 1);
	assert(error_count(
		"type n = int; fn f() void = { let v: n = n { x = 1 }; };") == 1);
};

@test fn struct_copies() void = {
	assert(error_count(
		"type pt = struct { x: int }; fn f(p: *pt, q: *pt) void = { let a: pt = *p; let b: pt = a; b = a; *q = b; };") == 0);
	assert(error_count(
		"type pt = struct { x: int }; fn f() int = { let a: pt = pt { x = 1 }; let b: pt = a: pt; return b.x; };") == 0);
};

@test fn struct_limits() void = {
	assert(error_count(
		"type pt = struct { x: int }; fn f() pt = pt { x = 1 };") == 1);
	assert(error_count(
		"type pt = struct { x: int }; fn f(p: *pt, q: *pt) bool = *p == *q;") == 1);
	assert(error_count(
		"type pt = struct { x: int }; fn f(p: *pt) void = { *p += *p; };") == 1);
};
