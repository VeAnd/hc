def HALF = 0.5;
def SCALE: f64 = 2.0 * 4.0;
def SMALL: f32 = 1.5;
def TOL = 1e-3;

fn close(a: f32, b: f32, tol: f32 = TOL) bool = {
	const d = a - b;
	return d < tol && -d < tol;
};


type point = struct { x: f64, y: f32 };

let total: f64 = 1.25;
let table: [3]f64 = [1.5, 2.5, 3.5];

fn average(a: f64, b: f64) f64 = (a + b) / 2.0;

fn scale(p: point, k: f32) f32 = p.y * k;

fn bigger(a: f32, b: f32) bool = a > b;

export fn answer() int = {
	let x = 3.0;                              // f64
	let y: f32 = 2.5;
	let z = -x * 2.0 + HALF;                  // -5.5
	let n = 7;
	let m = n: f64 / 2.0;                     // 3.5
	let p = point { x = 1.5, y = 4.0 };
	let k = scale(p, SMALL): int;             // 6
	let t = (table[0] + table[1] + table[2]): int; // 7
	let s = SCALE: int;                       // 8
	let r = 0;
	let tol = TOL;
	if (close(1.0, 1.0004) && tol < 0.01) r += 0;
	if (average(x, 5.0) == 4.0) r += 1;
	if (bigger(y, 2.0f32)) r += 1;
	if (z < 0.0 && m >= 3.5 && x != 4.0) r += 1;
	total += 1.0;
	let f = (y: f64 + total * 4.0): int;      // 2.5 + 9 = 11
	let w = 9.9: int;                         // 9
	return r + k + t + s + f + w - 2;
};
