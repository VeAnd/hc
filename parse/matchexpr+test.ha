// match se rozepíše na blok.

@test fn match_desugar() void = {
	assert(parses("fn f() void = { match (x) { case int => void; case => void; }; };"));
	assert(!parses("fn f() void = { match (x) { }; };"));
	assert(!parses("fn f() void = { match (x) { case => void; case int => void; }; };"));
};
