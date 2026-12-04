// alloc(), free() a nomem.
use strings;

fn memcount(body: str) size = {
	const src = strings::concat("type pt = struct { x: int, y: int }; ", body)!;
	defer free(src);
	return error_count(src);
};

@test fn dynamic_memory() void = {
	assert(memcount("fn f() int = { const p = alloc(5)!; const v = *p; free(p); return v; };") == 0);
	assert(memcount("fn f() (int | nomem) = { const p = alloc(5)?; return *p; };") == 0);
	assert(memcount("fn f() void = { const p = alloc(pt { x = 1, y = 2 })!; free(p); };") == 0);
	assert(memcount("fn f() int = { const r = alloc(1); if (r is nomem) return 0; return 1; };") == 0);
	assert(memcount("fn f() (int | nomem) = nomem;") == 0);
	assert(memcount("fn f() void = { const p: *int = alloc(5); };") == 1);
	assert(memcount("fn f() void = { alloc(); };") == 1);
	assert(memcount("fn f() void = { free(5); };") == 1);
	assert(memcount("fn f() void = { free(); };") == 1);
	assert(memcount("fn f() void = { const p = alloc(void)!; };") > 0);
};
