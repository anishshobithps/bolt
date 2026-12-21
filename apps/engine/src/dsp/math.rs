use std::f32::consts::{LN_2, LOG2_10};

const DB_PER_OCTAVE: f32 = 20.0 / LOG2_10;
const MANTISSA: u32 = 0x007f_ffff;
const HALF_SQRT: u32 = 0x3f35_04f3;
const ROUNDER: f32 = 12_582_912.0;

#[inline(always)]
pub fn gain_to_db(gain: f32) -> f32 {
    DB_PER_OCTAVE * log2(gain)
}

#[inline(always)]
pub fn db_to_gain(db: f32) -> f32 {
    exp2(db / DB_PER_OCTAVE)
}

#[inline(always)]
fn log2(value: f32) -> f32 {
    let offset = value.to_bits().wrapping_sub(HALF_SQRT);
    let exponent = (offset as i32 >> 23) as f32;
    let mantissa = f32::from_bits((offset & MANTISSA) + HALF_SQRT);
    let s = (mantissa - 1.0) / (mantissa + 1.0);
    let s2 = s * s;
    let series = 1.0 + s2 * (1.0 / 3.0 + s2 * (1.0 / 5.0 + s2 * (1.0 / 7.0)));
    exponent + 2.0 / LN_2 * s * series
}

#[inline(always)]
fn exp2(value: f32) -> f32 {
    let rounded = value + ROUNDER;
    let exponent = rounded.to_bits().wrapping_sub(ROUNDER.to_bits());
    let x = (value - (rounded - ROUNDER)) * LN_2;
    let high = 1.0 / 24.0 + x * (1.0 / 120.0 + x * (1.0 / 720.0));
    let series = 1.0 + x * (1.0 + x * (0.5 + x * (1.0 / 6.0 + x * high)));
    f32::from_bits(series.to_bits().wrapping_add(exponent << 23))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decibels_match_the_exact_logarithm() {
        for step in 0..200_000 {
            let gain = 10f32.powf(step as f32 / 20_000.0 - 9.0);
            let exact = 20.0 * f64::from(gain).log10();
            assert!((f64::from(gain_to_db(gain)) - exact).abs() < 1e-4, "{gain}");
        }
    }

    #[test]
    fn gains_match_the_exact_power() {
        for step in 0..200_000 {
            let db = step as f32 / 1_000.0 - 160.0;
            let exact = 10f64.powf(f64::from(db) / 20.0);
            assert!(
                (f64::from(db_to_gain(db)) / exact - 1.0).abs() < 5e-6,
                "{db}"
            );
        }
    }
}
