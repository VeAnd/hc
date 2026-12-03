// Návěští bloků a switch, switch nad řetězci a [_]T. Vrací 42.

fn find(s: str) int = switch (s) {
case "one" => yield 1;
case "two", "deux" => yield 2;
case => yield 0;
};

export fn answer() int = {
	let n = 0;
	let x: int = :outer {
		defer n += 1;
		let y: int = :inner {
			defer n += 10;
			if (n == 0) yield :outer, 30;
			yield 5;
		};
		yield y;
	};
	if (x != 30 || n != 11) return 1;
	let a = 2;
	let r: int = switch :s (a) {
	case 1 => yield 5;
	case 2 => {
		for (true) {
			yield :s, 7;
		};
	};
	case => yield 0;
	};
	if (r != 7) return 2;
	if (find("one") != 1 || find("deux") != 2 || find("tri") != 0) return 3;
	if (find("") != 0 || find("on") != 0) return 4;
	let arr: [_]int = [4, 5, 6];
	if (len(arr) != 3 || arr[2] != 6) return 5;
	let grid: [_][2]u8 = [[1, 2], [3, 4]];
	if (len(grid) != 2 || grid[1][1] != 4) return 6;
	return 42;
};
