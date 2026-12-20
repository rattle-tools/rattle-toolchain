use std::collections::HashMap;

fn main() {
    let mut m = HashMap::new();
    m.insert(1u8, 2u8);
    m.insert(3u8, 4u8);
    println!("{}", m.len());
}
