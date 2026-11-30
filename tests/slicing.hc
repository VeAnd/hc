// Chyby při práci se slicy.
fn pair() [2]int = [1, 2];

export fn answer() int = {
	const fixed: [2]int = [1, 2];
	let a: [2]int = [1, 2];
	let s: []int = fixed[..];
	let t: []int = pair()[..];
	let u: []int = a;
	let v: []int = [1, 2];
	let w: []int = a[3..];
	a[..] = [];
	const view: []int = a[..];
	view[0] = 3;
	return 42;
};
