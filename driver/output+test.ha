use fs;
use io;
use os;
use strings;
use temp;

@test fn output_names() void = {
	assert(output_name(["tests/answer.hc"]) as str == "answer");
	assert(output_name(["a.b.ha", "c.ha"]) as str == "a.b");
	const dir = strings::dup(temp::dir())!;
	defer os::rmdirall(dir)!;
	const sub = strings::concat(dir, "/project")!;
	os::mkdir(sub, 0o755)!;
	assert(output_name([sub]) as str == "project");
	assert(output_name([strings::concat(sub, "/")!]) as str == "project");
};

@test fn root_files() void = {
	const dir = strings::dup(temp::dir())!;
	defer os::rmdirall(dir)!;
	const names: [_]str = ["b.ha", "a.ha", "a+test.ha", "notes.txt"];
	for (let name .. names) {
		const path = strings::concat(dir, "/", name)!;
		io::close(os::create(path, 0o644, fs::flag::WRONLY)!)!;
	};
	const found = root_sources([dir]) as []str;
	assert(len(found) == 2);
	assert(strings::hassuffix(found[0], "/a.ha"));
	assert(strings::hassuffix(found[1], "/b.ha"));
	// soubory zadané přímo se berou tak, jak jsou
	const given = root_sources(["x.hc", "y.ha"]) as []str;
	assert(len(given) == 2 && given[0] == "x.hc");
};
