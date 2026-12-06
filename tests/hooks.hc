let counter = 0;

@init fn first() void = {
	counter += 40;
};

@fini fn last() void = {
	counter += 1;
};

export fn answer() int = {
	let x = 6u32;
	let low = x & -x;                         // 2
	let big = -4096: u64;
	let ok = big > 4096u64 && big + 4096 == 0;
	if (!ok) return 1;
	return counter + low: int;                // 42
};
