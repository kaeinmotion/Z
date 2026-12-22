fn main() {
    let values: Vec<usize> = (0..1000).map(|i| (i * i + 3 * i + 7) % 97).collect();
    let (mut best_len, mut best_start) = (1, 0);
    let mut start = 0;
    for i in 1..values.len() {
        if values[i] <= values[i - 1] {
            start = i;
        }
        let len = i - start + 1;
        if len > best_len {
            best_len = len;
            best_start = start;
        }
    }
    println!("{best_len}\n{best_start}");
}
