fn main() {
    let mut dist = [0i64; 512];
    let mut answer = 0i64;
    for repeat in 0i64..32 {
        for row in 0i64..512 {
            let mut left = 0i64;
            for col in 0i64..512 {
                let cost = (row * 17 + col * 31 + repeat) % 97 + 1;
                let above = dist[col as usize];
                let mut best = above;
                if row == 0 {
                    best = left;
                } else if col > 0 && left < best {
                    best = left;
                }
                if best >= 0 && best <= 1000000 {
                    left = best + cost;
                    dist[col as usize] = left;
                }
            }
        }
        answer = dist[511];
    }
    println!("{answer}");
}
