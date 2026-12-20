#[inline(never)]
fn axpy_kernel(a: &[f64], b: &[f64], c: &mut [f64]) {
    for i in 0..a.len() {
        c[i] += a[i] * b[i] + 0.000001;
    }
}

fn main() {
    let n = 1024usize;
    let a = vec![1.0001f64; n];
    let b = vec![0.9999f64; n];
    let mut c = vec![0.0f64; n];
    for _ in 0..1_000_000 {
        axpy_kernel(&a, &b, &mut c);
    }
    println!("{:.15}", c[0]);
}
