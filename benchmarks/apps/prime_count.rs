fn main() {
    let mut count: i64 = 0;
    for n in 2i64..200001 {
        let mut prime = true;
        for d in 2i64..448 {
            if d < n && n % d == 0 {
                prime = false;
            }
        }
        if prime && count >= 0 && count < 200000 {
            count += 1;
        }
    }
    println!("{count}");
}
