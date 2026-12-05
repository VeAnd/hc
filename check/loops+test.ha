// Cyklus for-each přes pole a slice.

@test fn for_each() void = {
	assert(error_count("export fn f() int = { let n = 0; let a = [1, 2]; for (let v .. a) { n += v; }; return n; };") == 0);
	assert(error_count("export fn f() int = { let a = [1, 2]; for (let p &.. a) { *p += 1; }; return a[0]; };") == 0);
	assert(error_count("export fn f() int = { let n = 0; for (let (x, y) .. [(1, 2)]) { n += x + y; }; return n; };") == 0);
	assert(error_count("export fn f() int = { let n = 0; for (let v .. 5) { n += 1; }; return n; };") == 1);
	assert(error_count("export fn f() int = { let a = [1, 2]; for (const v .. a) { v = 1; }; return 0; };") == 1);
	assert(error_count("export fn f() int = { let n = 0; for (let (x, y) &.. [(1, 2)]) { n += 1; }; return n; };") == 1);
};

@test fn for_each_iterator() void = {
	assert(error_count("fn next(p: *int) (int | done) = { if (*p > 2) return done; *p += 1; return *p; }; export fn f() int = { let n = 0; let c = 0; for (let v => next(&c)) { n += v; }; return n; };") == 0);
	assert(error_count("export fn f() int = { let n = 0; for (let v => 5) { n += v; }; return n; };") == 1);
	assert(error_count("export fn f() int = { let r: (int | str) = 1; for (let v => r) { return 1; }; return 0; };") == 1);
};
