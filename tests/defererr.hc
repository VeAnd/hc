fn f() int = {
	defer return 1;
	return 0;
};

export fn answer() int = f();
