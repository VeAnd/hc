fn fact(n: int) int = {
	let result: int = 1;
	for (let i: int = 2; i <= n; i = i + 1) {
		result = result * i;
	};
	return result;
};

export fn answer() int = fact(5);
