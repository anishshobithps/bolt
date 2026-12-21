use std::hint::black_box;
use std::time::{Duration, Instant};

use super::{Chain, Eq, Filters};

const RATE: u32 = 48_000;
const PACKET: usize = 960;
const PACKETS: usize = 250;
const ROUNDS: usize = 40;

fn music() -> (Vec<f32>, Vec<f32>) {
    let mut seed = 1u32;
    (0..PACKET * PACKETS)
        .map(|index| {
            seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
            let noise = seed as f32 / u32::MAX as f32 - 0.5;
            let time = index as f32 / RATE as f32;
            let swell = 0.55 + 0.45 * (time * 3.0).sin();
            let bass = (time * 60.0 * std::f32::consts::TAU).sin();
            (swell * (0.6 * bass + 0.4 * noise), swell * 0.5 * bass)
        })
        .unzip()
}

fn round(filters: Filters, left: &mut [f32], right: &mut [f32]) -> Duration {
    let mut chain = Chain::new(filters, RATE, 2);
    let started = Instant::now();
    for (left, right) in left.chunks_mut(PACKET).zip(right.chunks_mut(PACKET)) {
        chain.process(&mut [left, right]);
    }
    started.elapsed()
}

fn packet_nanos(filters: Filters) -> u128 {
    let (left, right) = music();
    let best = (0..ROUNDS)
        .map(|_| {
            let (mut left, mut right) = (left.clone(), right.clone());
            let elapsed = round(filters, &mut left, &mut right);
            black_box((&left, &right));
            elapsed
        })
        .min()
        .unwrap_or_default();
    best.as_nanos() / PACKETS as u128
}

#[test]
#[ignore = "a benchmark, run it with mise run bench:engine"]
fn filter_chain_cost_per_packet() {
    let off = Filters::default();
    let cases = [
        (
            "eq bass, 1 band",
            Filters {
                eq: Eq::Bass,
                ..off
            },
        ),
        (
            "eq vocal, 3 bands",
            Filters {
                eq: Eq::Vocal,
                ..off
            },
        ),
        (
            "compressor",
            Filters {
                compressor: true,
                ..off
            },
        ),
        (
            "normalizer",
            Filters {
                normalize: true,
                ..off
            },
        ),
        (
            "everything",
            Filters {
                eq: Eq::Vocal,
                normalize: true,
                compressor: true,
            },
        ),
    ];
    for (name, filters) in cases {
        let nanos = packet_nanos(filters);
        println!(
            "{name:<18} {:>8.2} us per 20 ms packet",
            nanos as f64 / 1_000.0
        );
    }
}
