// Exportované unie.

@test fn exported_unions() void = {
	assert(error_count("export fn f() (int | nomem) = 1;") == 0);
	assert(error_count("type e = !void; export type g = (int | e); export fn f() g = 1;") == 1);
};
