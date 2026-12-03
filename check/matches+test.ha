// match nad unií a nullable ukazatelem.

@test fn matches() void = {
	assert(error_count("fn f(u: (int | str)) int = { return match (u) { case let i: int => yield i; case str => yield 1; }; };") == 0);
	assert(error_count("fn f(u: (int | str)) int = { return match (u) { case let i: int => yield i; case => yield 1; }; };") == 0);
	assert(error_count("fn f(p: nullable *int) int = { return match (p) { case null => yield 0; case let q: *int => yield *q; }; };") == 0);
	assert(error_count("fn f(u: (int | str)) int = { match (u) { case int => return 1; case str => return 2; }; };") == 0);
	assert(error_count("fn f(u: (int | str)) int = { return match (u) { case let i: int => yield i; }; };") == 1);
	assert(error_count("fn f(u: (int | str)) int = { return match (u) { case int => yield 1; case int => yield 2; case str => yield 3; }; };") == 1);
	assert(error_count("fn f(u: (int | str)) int = { return match (u) { case bool => yield 1; case => yield 2; }; };") == 1);
	assert(error_count("fn f(x: int) int = { return match (x) { case => yield 1; }; };") == 1);
	assert(error_count("fn f(p: nullable *int) int = { return match (p) { case null => yield 0; }; };") == 1);
};
