export fn answer() int = {
	let x = 5;
	let p: nullable *int = &x;
	return *p;
};
