// Chybný match, hc musí program odmítnout (chybí případ str).

fn f(u: (int | str)) int = {
	return match (u) {
	case let i: int => yield i;
	};
};

export fn answer() int = 0;
