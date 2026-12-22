fn main() {
    let mut counts = [0_u32; 251];
    for i in 0_u64..4096 {
        let value = (3 * i * i + 17 * i + 11) % 251;
        counts[value as usize] += 1;
    }
    let mut best = 0;
    for value in 1..counts.len() {
        if counts[value] > counts[best] {
            best = value;
        }
    }
    println!("{best}\n{}", counts[best]);
}
