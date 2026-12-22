fn main() {
    let values: Vec<usize> = (0..1000).map(|i| (i * i + 3 * i + 7) % 97).collect();
    let mut best_length = 1;
    let mut best_start = 0;
    let mut start = 0;
    for i in 1..values.len() {
        if values[i] <= values[i - 1] {
            start = i;
        }
        let length = i - start + 1;
        if length > best_length {
            best_length = length;
            best_start = start;
        }
    }
    println!("{best_length}\n{best_start}");
}
