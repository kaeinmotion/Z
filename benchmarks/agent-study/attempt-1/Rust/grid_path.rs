fn main() {
    const N: usize = 512;
    let mut dp = [0u32; N];
    for repeat in 0..32 {
        for row in 0..N {
            for col in 0..N {
                let cost = ((row * 17 + col * 31 + repeat) % 97 + 1) as u32;
                let prior = match (row, col) {
                    (0, 0) => 0,
                    (0, _) => dp[col - 1],
                    (_, 0) => dp[col],
                    _ => dp[col].min(dp[col - 1]),
                };
                dp[col] = prior + cost;
            }
        }
    }
    println!("{}", dp[N - 1]);
}
