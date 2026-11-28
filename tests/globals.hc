// Konstanty spočítané při překladu a globální proměnné.
def STEP: int = 7;
def LIMIT: int = STEP * 6;
def NEGATIVE: int = -STEP;
def BIG: size = 1000000 * 1000000;
def CHECKS: bool = LIMIT > 40 && NEGATIVE < 0;

export let calls: size = 0;
let counter: int = 0;
let delta: int = NEGATIVE;
let finished: bool = false;
const origin: int = LIMIT - 42;

fn tick() void = {
	counter += STEP;
	calls += 1;
};

fn bump(p: *int) void = {
	*p += 1;
};

export fn answer() int = {
	counter = origin;
	for (counter < LIMIT) {
		tick();
	};
	bump(&counter);
	counter -= 1;
	finished = true;
	if (CHECKS && finished && calls == 6 && BIG == 1000000000000
			&& delta + STEP == 0) {
		return counter;
	};
	return 1;
};
