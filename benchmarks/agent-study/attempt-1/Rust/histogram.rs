fn main() {
    let mut counts = [0u32; 256];
    for i in 0..2_000_000u32 {
        counts[((i * 73 + 19) % 256) as usize] += 1;
    }
    for count in counts { println!("{count}"); }
    println!("{}", counts.iter().sum::<u32>());
}
