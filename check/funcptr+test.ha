// Ukazatele na funkce.
use strings;

const fpdecls = "fn inc(x: int) int = x + 1; fn two(a: int, b: int) int = a + b; ";

fn fpcount(body: str) size = {
	const src = strings::concat(fpdecls, body)!;
	defer free(src);
	return error_count(src);
};

@test fn function_pointers() void = {
	assert(fpcount("fn f() int = { let p: *fn(x: int) int = &inc; return p(1); };") == 0);
	assert(fpcount("fn f() int = { let p = &inc; return p(1); };") == 0);
	assert(fpcount("fn f(p: *fn(a: int, b: int) int) int = p(1, 2); fn g() int = f(&two);") == 0);
	assert(fpcount("fn f() bool = &inc == &inc;") == 0);
	assert(fpcount("fn f() int = { let p: *fn(x: int) int = &two; return 0; };") == 1);
	assert(fpcount("fn f() int = { let p = &inc; return p(1, 2); };") == 1);
	assert(fpcount("fn f() int = { let p = &inc; return p(true); };") == 1);
	assert(fpcount("fn f() int = { let x = 5; return x(1); };") == 1);
	assert(fpcount("fn f() int = { let p = &inc; let q = *p; return 0; };") > 0);
	assert(fpcount("fn f() int = { let n: nullable *fn(x: int) int = null; return n(1); };") > 0);
};
