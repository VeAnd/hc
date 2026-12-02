//use os;

type pt = struct { x: int };

fn pick(a: pt, b: pt) int = a.x * 10 + b.x;

fn change(p: *pt) pt = {
	let old: pt = *p;
	p.x = 2;
	return old;
};

export fn answer() int = {
	return answer3();
};

fn answer1() int = {
	let v: pt = pt { x = 1 };
	return pick(v, change(&v));
};

fn answer2() int = {
	let v: pt = pt { x = 1 };
	let y: pt = change(&v);
	return pick(v,y);
};

fn answer3() int = {
	let v: pt = pt { x = 1 };
	let first: pt = v;
	return pick(first, change(&v));
};

//export fn main() void = {
//	os::exit(answer());
//};
