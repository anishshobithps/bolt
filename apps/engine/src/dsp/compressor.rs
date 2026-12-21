use super::math::{db_to_gain, gain_to_db};

const BLOCK: usize = 64;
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
        for start in (0..frames).step_by(BLOCK) {
            let end = frames.min(start + BLOCK);
            let mut levels = [FLOOR; BLOCK];
            for plane in planes.iter() {
                peaks(&mut levels, &plane[start..end]);
            }
            let gains = self.gains(&levels, end - start);
            for plane in planes.iter_mut() {
                amplify(&mut plane[start..end], &gains);
            }
        }
    }

    pub fn reset(&mut self) {
        self.reduction_db = 0.0;
    }

    fn gains(&mut self, levels: &[f32; BLOCK], frames: usize) -> [f32; BLOCK] {
        let targets = levels.map(|level| reduction(gain_to_db(level)));
        self.smooth(&targets, frames)
            .map(|reduction| db_to_gain(reduction + MAKEUP_DB))
    }

    fn smooth(&mut self, targets: &[f32; BLOCK], frames: usize) -> [f32; BLOCK] {
        let attacks = targets.map(|target| (1.0 - self.attack) * target);
        let releases = targets.map(|target| (1.0 - self.release) * target);
        let mut smoothed = [0.0; BLOCK];
        for (frame, reduction) in smoothed.iter_mut().enumerate().take(frames) {
            let attacked = self.attack * self.reduction_db + attacks[frame];
            let released = self.release * self.reduction_db + releases[frame];
            self.reduction_db = attacked.min(released);
            *reduction = self.reduction_db;
        }
        smoothed
    }
}

fn peaks(levels: &mut [f32; BLOCK], samples: &[f32]) {
    for (level, sample) in levels.iter_mut().zip(samples) {
        *level = level.max(sample.abs());
    }
}

fn amplify(samples: &mut [f32], gains: &[f32; BLOCK]) {
    for (sample, gain) in samples.iter_mut().zip(gains) {
        *sample *= gain;
    }
}

#[inline(always)]
fn reduction(level_db: f32) -> f32 {
    let into_knee = level_db - THRESHOLD_DB + KNEE_DB / 2.0;
    let knee = into_knee.clamp(0.0, KNEE_DB);
    let above = (into_knee - KNEE_DB).max(0.0);
    (1.0 / RATIO - 1.0) * (knee * knee / (2.0 * KNEE_DB) + above)
}

fn smoothing(seconds: f32, rate: u32) -> f32 {
    (-1.0 / (seconds * rate as f32)).exp()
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

    fn one_frame_at_a_time(left: &mut [f32], right: &mut [f32]) {
        let (attack, release) = (smoothing(ATTACK_S, 48_000), smoothing(RELEASE_S, 48_000));
        let slope = 1.0 / RATIO - 1.0;
        let mut state = 0.0f32;
        for (left, right) in left.iter_mut().zip(right) {
            let over = 20.0 * left.abs().max(right.abs()).max(FLOOR).log10() - THRESHOLD_DB;
            let target = if 2.0 * over < -KNEE_DB {
                0.0
            } else if 2.0 * over.abs() <= KNEE_DB {
                slope * (over + KNEE_DB / 2.0).powi(2) / (2.0 * KNEE_DB)
            } else {
                slope * over
            };
            let coefficient = if target < state { attack } else { release };
            state = coefficient * state + (1.0 - coefficient) * target;
            let gain = 10f32.powf((state + MAKEUP_DB) / 20.0);
            *left *= gain;
            *right *= gain;
        }
    }

    #[test]
    fn blocks_sound_the_same_as_one_frame_at_a_time() {
        let wave = |pitch: f32| -> Vec<f32> {
            (0..48_000)
                .map(|index| {
                    let time = index as f32 / 48_000.0;
                    (time * 5.0).sin() * (time * pitch * std::f32::consts::TAU).sin()
                })
                .collect()
        };
        let (mut left, mut right) = (wave(60.0), wave(1_000.0));
        let (mut plain_left, mut plain_right) = (left.clone(), right.clone());
        let mut compressor = Compressor::new(48_000);
        for (left, right) in left.chunks_mut(1_001).zip(right.chunks_mut(1_001)) {
            compressor.process(&mut [left, right]);
        }
        one_frame_at_a_time(&mut plain_left, &mut plain_right);
        let worst = (left.iter().chain(&right))
            .zip(plain_left.iter().chain(&plain_right))
            .fold(0.0f32, |worst, (a, b)| worst.max((a - b).abs()));
        assert!(worst < 2e-5, "{worst}");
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
