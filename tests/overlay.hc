type number = union { i: u32, bytes: [4]u8, small: u8 };

type base = struct { x: int, y: int };

type shape = struct {
	kind: u8,
	union {
		radius: int,
		side: i64,
	},
	base,
	struct { w: u8, h: u8 },
	tail: u8,
};

fn width(s: *shape) int = s.w: int * s.h: int;

export fn answer() int = {
	let n = number { i = 0x01020304 };
	let low = n.small: int;                  // 4 (little endian)
	let b3 = n.bytes[3]: int;                // 1
	let s = shape {
		kind = 1, radius = 7, x = 2, y = 3, w = 4, h = 5, tail = 6,
	};
	s.side += 1;                             // radius a side se překrývají
	let t = shape { kind = 2, x = 1, ... };  // union a struktura se doplní nulou
	// size: kind 1 + pad 7 + union 8 + base 8 + w, h, tail 3 + pad 5 = 32
	// 4 + 1 + 8 + 2 + 3 + 20 + 6 + 0 + 0 = 44
	let loops = 0;
	for (let i = 0, j = 4; i < j; i += 1) {
		loops += j;
	};
	return low + b3 + loops - 16 + s.radius + s.x + s.y + width(&s) + s.tail: int
		+ t.x + t.y + t.kind: int - 3 + size(shape): int - 32 - 2 + 1 - 1 + 0;
};
