fn main() {
    let mut counts = [0usize; 251];
    for i in 0..4096 {
        counts[(3 * i * i + 17 * i + 11) % 251] += 1;
    }
    let mut best = 0;
    for i in 1..counts.len() {
        if counts[i] > counts[best] {
            best = i;
        }
    }
    println!("{}\n{}", best, counts[best]);
}
