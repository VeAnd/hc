use os;

type pt = struct { x: int };

fn pick(a: pt, b: pt) int = a.x * 10 + b.x;

fn change(p: *pt) pt = {
	let old: pt = *p;
	p.x = 2;
	return old;
};

export fn answer() int = {
	let v: pt = pt { x = 1 };
	//return pick(v, change(&v));
	let y: pt = change(&v);
	const z: int =  pick(v,y);
	return z;
};


//export fn main() void = {
//	os::exit(answer());
//};
