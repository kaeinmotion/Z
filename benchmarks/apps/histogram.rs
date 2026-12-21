fn main() {
    let mut bins = [0i64; 256];
    for i in 0i64..2000000 {
        let pixel = (i * 73 + 19) % 256;
        if pixel >= 0 && pixel < 256 {
            let value = bins[pixel as usize];
            if value >= 0 && value < 2000000 {
                bins[pixel as usize] = value + 1;
            }
        }
    }
    let mut total: i64 = 0;
    for value in bins {
        println!("{value}");
        if value >= 0 && value <= 2000000 && total >= 0 && total < 100000000 {
            total += value;
        }
    }
    println!("{total}");
}
