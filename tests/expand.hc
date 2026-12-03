// Pole s "..." vyplní zbytek posledním prvkem. Vrací 42.

fn next(n: *int) int = {
	*n += 1;
	return *n;
};

export fn answer() int = {
	let a: [4]int = [1, 2...];
	if (a[0] != 1 || a[1] != 2 || a[2] != 2 || a[3] != 2) return 1;
	let b: [3]u8 = [7...];
	if (b[0] + b[2] != 14) return 2;
	let n = 0;
	let c: [3]int = [next(&n)...];
	if (n != 1 || c[2] != 1) return 3;
	let d: [2][2]int = [[1, 2]...];
	if (d[1][1] != 2) return 4;
	let e: [2]int = [5, 6...];
	if (e[1] != 6) return 5;
	return 42;
};
