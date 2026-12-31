use std::collections::HashMap;
use std::io::{self, Write};
use std::time::{Instant, SystemTime};

#[repr(align(64))]
struct Aligned(u64);

fn main() -> io::Result<()> {
    let values: Vec<_> = (0..100u64).map(std::hint::black_box).collect();
    assert_eq!(values.iter().sum::<u64>(), 4950);
    let aligned = Box::new(Aligned(std::hint::black_box(values[42])));
    assert_eq!((&raw const *aligned).addr() % 64, 0);
    assert_eq!(aligned.0, 42);

    let start = Instant::now();
    assert!(Instant::now() >= start);
    assert!(SystemTime::now().duration_since(SystemTime::UNIX_EPOCH).is_ok());

    let mut map = HashMap::new();
    map.insert("answer", aligned.0);
    assert_eq!(map.get("answer"), Some(&42));
    assert!(std::env::args_os().next().is_some());

    writeln!(io::stdout(), "AmigaOS 4 Rust std check passed")?;
    io::stdout().flush()
}
