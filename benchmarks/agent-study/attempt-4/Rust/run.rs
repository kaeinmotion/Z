fn main() {
    let mut best_length = 1;
    let mut best_start = 0;
    let mut start = 0;
    let mut previous = 7;
    for i in 1..1000 {
        let value = (i * i + 3 * i + 7) % 97;
        if value <= previous {
            start = i;
        }
        let length = i - start + 1;
        if length > best_length {
            best_length = length;
            best_start = start;
        }
        previous = value;
    }
    println!("{best_length}\n{best_start}");
}
