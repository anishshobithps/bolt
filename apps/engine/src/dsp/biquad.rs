use std::f32::consts::PI;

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

#[derive(Clone, Debug)]
pub struct Biquad {
    b0: f32,
    b1: f32,
    b2: f32,
    a1: f32,
    a2: f32,
    state: Vec<[f32; 2]>,
}

impl Biquad {
    pub fn new(band: Band, rate: u32, channels: usize) -> Self {
        let [b0, b1, b2, a0, a1, a2] = coefficients(band, rate as f32);
        Self {
            b0: b0 / a0,
            b1: b1 / a0,
            b2: b2 / a0,
            a1: a1 / a0,
            a2: a2 / a0,
            state: vec![[0.0; 2]; channels],
        }
    }

    pub fn process(&mut self, channel: usize, samples: &mut [f32]) {
        let [mut z1, mut z2] = self.state[channel];
        for sample in samples.iter_mut() {
            let input = *sample;
            let output = self.b0 * input + z1;
            z1 = self.b1 * input - self.a1 * output + z2;
            z2 = self.b2 * input - self.a2 * output;
            *sample = output;
        }
        self.state[channel] = [z1, z2];
    }

    pub fn reset(&mut self) {
        self.state.iter_mut().for_each(|state| *state = [0.0; 2]);
    }

    #[cfg(test)]
    pub fn gain_at(&self, frequency: f32, rate: u32) -> f32 {
        let w = 2.0 * PI * frequency / rate as f32;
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
        20.0 * magnitude.log10()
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
        let filter = Biquad::new(band(Shape::LowShelf, 110.0, 6.0), RATE, 2);
        assert!((filter.gain_at(20.0, RATE) - 6.0).abs() < 0.5);
        assert!(filter.gain_at(8_000.0, RATE).abs() < 0.2);
    }

    #[test]
    fn peaking_hits_its_gain_at_the_centre() {
        let filter = Biquad::new(band(Shape::Peaking, 2_800.0, 4.0), RATE, 2);
        assert!((filter.gain_at(2_800.0, RATE) - 4.0).abs() < 0.1);
        assert!(filter.gain_at(60.0, RATE).abs() < 0.3);
    }

    #[test]
    fn high_shelf_cuts_the_top_and_leaves_the_bass() {
        let filter = Biquad::new(band(Shape::HighShelf, 6_000.0, -6.0), RATE, 2);
        assert!((filter.gain_at(20_000.0, RATE) + 6.0).abs() < 0.6);
        assert!(filter.gain_at(100.0, RATE).abs() < 0.2);
    }

    #[test]
    fn channels_keep_separate_state_and_reset_clears_it() {
        let mut filter = Biquad::new(band(Shape::LowShelf, 110.0, 6.0), RATE, 2);
        let mut left = vec![1.0; 64];
        let mut right = vec![0.0; 64];
        filter.process(0, &mut left);
        filter.process(1, &mut right);
        assert!(right.iter().all(|sample| *sample == 0.0));
        filter.reset();
        let mut silence = vec![0.0; 8];
        filter.process(0, &mut silence);
        assert!(silence.iter().all(|sample| *sample == 0.0));
    }
}
