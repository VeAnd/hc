// Konstantní index mimo meze je chyba už při překladu.
def N: size = 4;

export fn answer() int = {
	let a: [N]int = [1, 2, 3, 4];
	return a[N];
};
