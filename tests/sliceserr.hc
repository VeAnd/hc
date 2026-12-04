// Chybné použití append(): výsledek může být nomem, nelze ho zahodit
// ani vložit do int; hodnota musí mít typ prvku.

export fn answer() int = {
	let s: []int = [];
	append(s, "text")!;
	return 0;
};
