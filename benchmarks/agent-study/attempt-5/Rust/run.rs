fn main() {
    let mut best_len = 1;
    let mut best_start = 0;
    let mut start = 0;
    let mut previous = 7;
    for i in 1..1000 {
        let value = (i * i + 3 * i + 7) % 97;
        if value <= previous {
            start = i;
        }
        let len = i - start + 1;
        if len > best_len {
            best_len = len;
            best_start = start;
        }
        previous = value;
    }
    println!("{best_len}\n{best_start}");
}
