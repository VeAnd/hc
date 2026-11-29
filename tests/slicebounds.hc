// Mez řezu za koncem slicu ukončí program voláním abort(), i když
// se prvky v poli pod ním ještě nacházejí.
fn cut(s: []int, end: size) []int = s[..end];

export fn answer() int = {
	let a: [4]int = [1, 2, 3, 4];
	let s: []int = a[..2];
	return len(cut(s, 3)): int;
};
