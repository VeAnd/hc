export fn answer() int = {
	let x: int = 6;
	{ let x: int = x + 1; x = x * 6; };
	return x;
};
