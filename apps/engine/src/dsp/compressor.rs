const THRESHOLD_DB: f32 = -18.0;
const RATIO: f32 = 3.0;
const KNEE_DB: f32 = 6.0;
const ATTACK_S: f32 = 0.010;
const RELEASE_S: f32 = 0.150;
const MAKEUP_DB: f32 = 3.0;
const FLOOR: f32 = 1e-9;

#[derive(Clone, Debug)]
pub struct Compressor {
    attack: f32,
    release: f32,
    reduction_db: f32,
}

impl Compressor {
    pub fn new(rate: u32) -> Self {
        Self {
            attack: smoothing(ATTACK_S, rate),
            release: smoothing(RELEASE_S, rate),
            reduction_db: 0.0,
        }
    }

    pub fn process(&mut self, planes: &mut [&mut [f32]]) {
        let frames = planes.first().map_or(0, |plane| plane.len());
        for frame in 0..frames {
            let peak = planes
                .iter()
                .map(|plane| plane[frame].abs())
                .fold(FLOOR, f32::max);
            let target = reduction(20.0 * peak.log10());
            let coefficient = if target < self.reduction_db {
                self.attack
            } else {
                self.release
            };
            self.reduction_db = coefficient * self.reduction_db + (1.0 - coefficient) * target;
            let gain = db_to_gain(self.reduction_db + MAKEUP_DB);
            planes.iter_mut().for_each(|plane| plane[frame] *= gain);
        }
    }

    pub fn reset(&mut self) {
        self.reduction_db = 0.0;
    }
}

fn reduction(level_db: f32) -> f32 {
    let over = level_db - THRESHOLD_DB;
    let slope = 1.0 / RATIO - 1.0;
    if 2.0 * over < -KNEE_DB {
        0.0
    } else if 2.0 * over.abs() <= KNEE_DB {
        slope * (over + KNEE_DB / 2.0).powi(2) / (2.0 * KNEE_DB)
    } else {
        slope * over
    }
}

fn smoothing(seconds: f32, rate: u32) -> f32 {
    (-1.0 / (seconds * rate as f32)).exp()
}

pub fn db_to_gain(db: f32) -> f32 {
    10f32.powf(db / 20.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn run(level: f32, frames: usize) -> f32 {
        let mut compressor = Compressor::new(48_000);
        let mut left = vec![level; frames];
        let mut right = vec![-level; frames];
        compressor.process(&mut [&mut left, &mut right]);
        left[frames - 1] / level
    }

    #[test]
    fn loud_signals_are_turned_down() {
        let gain_db = 20.0 * run(1.0, 48_000).log10();
        let expected = (1.0 / RATIO - 1.0) * (0.0 - THRESHOLD_DB) + MAKEUP_DB;
        assert!((gain_db - expected).abs() < 0.5, "gain {gain_db} dB");
    }

    #[test]
    fn quiet_signals_only_get_makeup_gain() {
        let gain_db = 20.0 * run(0.01, 48_000).log10();
        assert!((gain_db - MAKEUP_DB).abs() < 0.1, "gain {gain_db} dB");
    }

    #[test]
    fn the_knee_is_continuous() {
        let edge = KNEE_DB / 2.0;
        let below = reduction(THRESHOLD_DB + edge - 0.001);
        let above = reduction(THRESHOLD_DB + edge + 0.001);
        assert!((below - above).abs() < 0.01);
        assert_eq!(reduction(THRESHOLD_DB - edge - 1.0), 0.0);
    }
}
