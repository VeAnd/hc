export fn answer() int = {
	for :a (let i = 0; i < 3; i += 1) {
		break :b;
	};
	return 0;
};
