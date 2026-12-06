type num = (int | str | void);

fn make(k: int) num = {
	switch (k) {
	case 0 => return 5;
	case 1 => return "ab";
	case => return void;
	};
};

fn pick(k: int) int = {
	if (let n: int = make(k)) {
		return n * 2;
	} else if (let s: str = make(k)) {
		return len(s): int;
	} else {
		return -1;
	};
};

export fn answer() int = {
	// 10 + 2 + -1 = 11
	let r = pick(0) + pick(1) + pick(2);
	let hit = false;
	if (let s: str = make(1)) {
		hit = len(s) == 2;
	};
	if (hit) r += 31;
	return r;                                 // 42
};
