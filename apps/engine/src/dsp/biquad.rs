use std::array::from_fn;
use std::f32::consts::PI;

pub const MAX_BANDS: usize = 3;

#[derive(Clone, Copy, Debug)]
pub enum Shape {
    LowShelf,
    Peaking,
    HighShelf,
}

#[derive(Clone, Copy, Debug)]
pub struct Band {
    pub shape: Shape,
    pub frequency: f32,
    pub gain_db: f32,
    pub q: f32,
}

const SETTLED: f64 = 1e-15;

#[derive(Clone, Copy, Debug)]
struct Biquad {
    b0: f64,
    b1: f64,
    b2: f64,
    a1: f64,
    a2: f64,
}

impl Biquad {
    const THROUGH: Self = Self {
        b0: 1.0,
        b1: 0.0,
        b2: 0.0,
        a1: 0.0,
        a2: 0.0,
    };

    fn new(band: Band, rate: u32) -> Self {
        let [b0, b1, b2, a0, a1, a2] = coefficients(band, rate as f32).map(f64::from);
        Self {
            b0: b0 / a0,
            b1: b1 / a0,
            b2: b2 / a0,
            a1: a1 / a0,
            a2: a2 / a0,
        }
    }

    fn scaled(self, gain: f64) -> Self {
        Self {
            b0: self.b0 * gain,
            b1: self.b1 * gain,
            b2: self.b2 * gain,
            ..self
        }
    }

    #[inline(always)]
    fn step<const LANES: usize>(
        &self,
        [z1, z2]: &mut [[f64; LANES]; 2],
        input: [f64; LANES],
    ) -> [f64; LANES] {
        let output: [f64; LANES] = from_fn(|lane| self.b0 * input[lane] + z1[lane]);
        *z1 = from_fn(|lane| (self.b1 * input[lane] + z2[lane]) - self.a1 * output[lane]);
        *z2 = from_fn(|lane| self.b2 * input[lane] - self.a2 * output[lane]);
        output
    }

    #[cfg(test)]
    fn gain_at(&self, frequency: f32, rate: u32) -> f32 {
        let w = f64::from(2.0 * PI * frequency / rate as f32);
        let (cos1, sin1, cos2, sin2) = (w.cos(), w.sin(), (2.0 * w).cos(), (2.0 * w).sin());
        let numerator = (
            self.b0 + self.b1 * cos1 + self.b2 * cos2,
            -(self.b1 * sin1 + self.b2 * sin2),
        );
        let denominator = (
            1.0 + self.a1 * cos1 + self.a2 * cos2,
            -(self.a1 * sin1 + self.a2 * sin2),
        );
        let magnitude = (numerator.0.hypot(numerator.1)) / (denominator.0.hypot(denominator.1));
        (20.0 * magnitude.log10()) as f32
    }
}

type State<const LANES: usize> = [[[f64; LANES]; 2]; MAX_BANDS];

pub struct Equalizer {
    bands: [Biquad; MAX_BANDS],
    pair: State<2>,
    others: Vec<State<1>>,
}

impl Equalizer {
    pub fn new(bands: &[Band], preamp: f32, rate: u32, channels: usize) -> Self {
        let mut filters = [Biquad::THROUGH; MAX_BANDS];
        for (filter, band) in filters.iter_mut().zip(bands) {
            *filter = Biquad::new(*band, rate);
        }
        filters[0] = filters[0].scaled(f64::from(preamp));
        Self {
            bands: filters,
            pair: State::default(),
            others: vec![State::default(); if channels == 2 { 0 } else { channels }],
        }
    }

    pub fn process(&mut self, planes: &mut [&mut [f32]]) {
        if let [left, right] = planes {
            return run(&self.bands, &mut self.pair, [left, right]);
        }
        for (plane, state) in planes.iter_mut().zip(self.others.iter_mut()) {
            run(&self.bands, state, [plane]);
        }
    }

    pub fn reset(&mut self) {
        self.pair = State::default();
        self.others.fill(State::default());
    }
}

fn run<const LANES: usize>(
    bands: &[Biquad; MAX_BANDS],
    state: &mut State<LANES>,
    mut planes: [&mut [f32]; LANES],
) {
    let frames = planes.iter().map(|plane| plane.len()).min().unwrap_or(0);
    let mut local = *state;
    for frame in 0..frames {
        let mut samples: [f64; LANES] = from_fn(|lane| f64::from(planes[lane][frame]));
        for (band, state) in bands.iter().zip(local.iter_mut()) {
            samples = band.step(state, samples);
        }
        for (plane, sample) in planes.iter_mut().zip(samples) {
            plane[frame] = sample as f32;
        }
    }
    local
        .as_flattened_mut()
        .as_flattened_mut()
        .iter_mut()
        .for_each(settle);
    *state = local;
}

fn settle(value: &mut f64) {
    if value.abs() < SETTLED {
        *value = 0.0;
    }
}

fn coefficients(band: Band, rate: f32) -> [f32; 6] {
    let a = 10f32.powf(band.gain_db / 40.0);
    let w0 = 2.0 * PI * band.frequency.min(rate * 0.45) / rate;
    let (cos, sin) = (w0.cos(), w0.sin());
    let alpha = sin / (2.0 * band.q);
    let shelf = 2.0 * a.sqrt() * alpha;
    match band.shape {
        Shape::Peaking => [
            1.0 + alpha * a,
            -2.0 * cos,
            1.0 - alpha * a,
            1.0 + alpha / a,
            -2.0 * cos,
            1.0 - alpha / a,
        ],
        Shape::LowShelf => [
            a * ((a + 1.0) - (a - 1.0) * cos + shelf),
            2.0 * a * ((a - 1.0) - (a + 1.0) * cos),
            a * ((a + 1.0) - (a - 1.0) * cos - shelf),
            (a + 1.0) + (a - 1.0) * cos + shelf,
            -2.0 * ((a - 1.0) + (a + 1.0) * cos),
            (a + 1.0) + (a - 1.0) * cos - shelf,
        ],
        Shape::HighShelf => [
            a * ((a + 1.0) + (a - 1.0) * cos + shelf),
            -2.0 * a * ((a - 1.0) + (a + 1.0) * cos),
            a * ((a + 1.0) + (a - 1.0) * cos - shelf),
            (a + 1.0) - (a - 1.0) * cos + shelf,
            2.0 * ((a - 1.0) - (a + 1.0) * cos),
            (a + 1.0) - (a - 1.0) * cos - shelf,
        ],
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const RATE: u32 = 48_000;

    fn band(shape: Shape, frequency: f32, gain_db: f32) -> Band {
        Band {
            shape,
            frequency,
            gain_db,
            q: std::f32::consts::FRAC_1_SQRT_2,
        }
    }

    #[test]
    fn low_shelf_lifts_the_bass_and_leaves_the_top() {
        let filter = Biquad::new(band(Shape::LowShelf, 110.0, 6.0), RATE);
        assert!((filter.gain_at(20.0, RATE) - 6.0).abs() < 0.5);
        assert!(filter.gain_at(8_000.0, RATE).abs() < 0.2);
    }

    #[test]
    fn peaking_hits_its_gain_at_the_centre() {
        let filter = Biquad::new(band(Shape::Peaking, 2_800.0, 4.0), RATE);
        assert!((filter.gain_at(2_800.0, RATE) - 4.0).abs() < 0.1);
        assert!(filter.gain_at(60.0, RATE).abs() < 0.3);
    }

    #[test]
    fn high_shelf_cuts_the_top_and_leaves_the_bass() {
        let filter = Biquad::new(band(Shape::HighShelf, 6_000.0, -6.0), RATE);
        assert!((filter.gain_at(20_000.0, RATE) + 6.0).abs() < 0.6);
        assert!(filter.gain_at(100.0, RATE).abs() < 0.2);
    }

    fn noise(seed: u32, frames: usize) -> Vec<f32> {
        let mut seed = seed;
        (0..frames)
            .map(|_| {
                seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
                seed as f32 / u32::MAX as f32 - 0.5
            })
            .collect()
    }

    fn exact(bands: &[Band], preamp: f32, samples: &[f32]) -> Vec<f64> {
        let mut samples: Vec<f64> = samples
            .iter()
            .map(|sample| f64::from(*sample) * f64::from(preamp))
            .collect();
        for band in bands {
            let filter = Biquad::new(*band, RATE);
            let [b0, b1, b2, a1, a2] = [filter.b0, filter.b1, filter.b2, filter.a1, filter.a2];
            let [mut z1, mut z2] = [0.0; 2];
            for sample in samples.iter_mut() {
                let output = b0 * *sample + z1;
                z1 = b1 * *sample - a1 * output + z2;
                z2 = b2 * *sample - a2 * output;
                *sample = output;
            }
        }
        samples
    }

    fn vocal() -> [Band; 3] {
        [
            band(Shape::LowShelf, 150.0, -3.0),
            band(Shape::Peaking, 2_800.0, 4.0),
            band(Shape::HighShelf, 9_000.0, 1.0),
        ]
    }

    #[test]
    fn the_equalizer_sounds_the_same_as_plain_filters_for_any_channel_count() {
        for count in [1, 2, 6] {
            for used in 1..=MAX_BANDS {
                let bands = &vocal()[..used];
                let mut planes: Vec<Vec<f32>> = (0..count)
                    .map(|seed| noise(seed as u32 + 1, 48_000))
                    .collect();
                let inputs = planes.clone();
                let mut equalizer = Equalizer::new(bands, 0.8, RATE, count);
                for start in (0..48_000).step_by(960) {
                    let mut views: Vec<&mut [f32]> = planes
                        .iter_mut()
                        .map(|plane| &mut plane[start..start + 960])
                        .collect();
                    equalizer.process(&mut views);
                }
                for (plane, input) in planes.iter().zip(&inputs) {
                    let worst = plane
                        .iter()
                        .zip(exact(bands, 0.8, input))
                        .fold(0.0f64, |worst, (a, b)| worst.max((f64::from(*a) - b).abs()));
                    assert!(worst < 1e-6, "{count} channels, {used} bands: {worst}");
                }
            }
        }
    }

    #[test]
    fn channels_keep_separate_state_and_reset_clears_it() {
        let mut equalizer = Equalizer::new(&vocal(), 1.0, RATE, 2);
        let mut left = vec![1.0; 64];
        let mut right = vec![0.0; 64];
        equalizer.process(&mut [&mut left, &mut right]);
        assert!(right.iter().all(|sample| *sample == 0.0));
        equalizer.reset();
        let (mut left, mut right) = (vec![0.0; 8], vec![0.0; 8]);
        equalizer.process(&mut [&mut left, &mut right]);
        assert!(left.iter().all(|sample| *sample == 0.0));
    }

    #[test]
    fn silence_settles_to_exact_zero() {
        let mut equalizer = Equalizer::new(&vocal(), 1.0, RATE, 2);
        let (mut left, mut right) = (noise(1, 960), noise(2, 960));
        equalizer.process(&mut [&mut left, &mut right]);
        for _ in 0..50 {
            left.fill(0.0);
            right.fill(0.0);
            equalizer.process(&mut [&mut left, &mut right]);
        }
        assert!(left.iter().chain(&right).all(|sample| *sample == 0.0));
    }
}
