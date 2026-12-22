fn main() {
    let mut count = 0;
    for n in 2..=200_000u32 {
        let mut prime = true;
        let mut d = 2;
        while d * d <= n {
            if n % d == 0 {
                prime = false;
                break;
            }
            d += 1;
        }
        if prime { count += 1; }
    }
    println!("{count}");
}
