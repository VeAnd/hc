// Chybové typy a operátory ? a !.
use strings;

def errdecls: str = "type e = !void; type n = !int; fn g() (int | e) = 1; fn h() (int | str | e) = 1; ";

fn errcount(body: str) size = {
	const src = strings::concat(errdecls, body)!;
	defer free(src);
	return error_count(src);
};

@test fn error_checks() void = {
	assert(errcount("fn f() (int | e) = { const x = g()?; return x; };") == 0);
	assert(errcount("fn f() int = { const x = g()!; return x; };") == 0);
	assert(errcount("fn f() (int | str | e) = { const x = h()?; return x; };") == 0);
	assert(errcount("fn f() (int | e) = e;") == 0);
	assert(errcount("fn f() (int | n) = 3: n;") == 0);
	assert(errcount("fn f() int = { const x = g()?; return x; };") == 1);
	assert(errcount("fn f() (int | e) = { const x = 5?; return 1; };") == 1);
	assert(error_count("fn k() (int | str) = 1; fn f() int = { const x = k()!; return 1; };") == 1);
	assert(errcount("fn f() int = { const x: str = g()!; return 1; };") == 1);
};
