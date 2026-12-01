export type square = struct { side: int };

export let created: int = 0;

export fn make(side: int) square = {
	created += 1;
	return square { side = side };
};

export fn area(s: *square) int = s.side * s.side;
