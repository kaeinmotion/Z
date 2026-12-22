fn main() {
    let mut counts = [0usize; 251];
    for i in 0..4096usize {
        let value = (3 * i * i + 17 * i + 11) % 251;
        counts[value] += 1;
    }
    let mut best = 0;
    for value in 1..counts.len() {
        if counts[value] > counts[best] {
            best = value;
        }
    }
    println!("{}\n{}", best, counts[best]);
}
