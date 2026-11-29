// Index mimo meze ukončí program voláním abort().
fn get(a: *[4]int, i: size) int = a[i];

export fn answer() int = {
	let a: [4]int = [1, 2, 3, 4];
	return get(&a, len(a));
};
