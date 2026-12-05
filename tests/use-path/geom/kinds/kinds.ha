// Výčet exportovaný z modulu.
export type kind = enum u8 {
	POINT,
	LINE = 4,
	AREA,
};

export fn name(k: kind) int = {
	switch (k) {
	case kind::POINT =>
		return 1;
	case kind::LINE =>
		return 2;
	case =>
		return 3;
	};
};
