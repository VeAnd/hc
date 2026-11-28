// Počet prvočísel menších než 100.
fn is_prime(n: int) bool = {
	if (n < 2) {
		return false;
	};
	for (let d: int = 2; d * d <= n; d += 1) {
		if (n % d == 0) {
			return false;
		};
	};
	return true;
};

export fn answer() int = {
	let count: int = 0;
	for (let n: int = -10; n < 100; n += 1) {
		if (!is_prime(n)) {
			continue;
		};
		count += 1;
	};
	return count;
};
