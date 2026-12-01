use shapes::square;

fn check() int = {
	let s: square::square = square::make(6);
	if (square::area(&s) != 36) return 1;
	if (square::created != 1) return 2;
	return square::area(&s) + 6;
};
