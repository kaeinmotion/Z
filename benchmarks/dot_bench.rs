#[inline(never)]
fn dot_f64(a: &[f64], b: &[f64]) -> f64 {
    let mut acc = 0.0;
    for i in 0..a.len() {
        acc += a[i] * b[i];
    }
    acc
}

fn main() {
    let n = 1_000_000usize;
    let mut a = vec![1.000001f64; n];
    let b = vec![0.999999f64; n];
    let mut total = 0.0;
    for it in 0..500 {
        a[it] += 0.000001;
        total += dot_f64(&a, &b);
    }
    println!("{:.15}", total);
}
