use ebur128::{EbuR128, Mode};

use super::math::db_to_gain;

const TARGET_LUFS: f64 = -14.0;
const MAX_BOOST_DB: f32 = 8.0;
const MAX_CUT_DB: f32 = 12.0;
const RAMP_DB_PER_SECOND: f32 = 3.0;

pub struct Normalizer {
    meter: Option<EbuR128>,
    rate: u32,
    unread: usize,
    target_db: f32,
    gain_db: f32,
}

impl Normalizer {
    pub fn new(rate: u32, channels: usize) -> Self {
        Self {
            meter: EbuR128::new(channels as u32, rate, Mode::I | Mode::HISTOGRAM).ok(),
            rate,
            unread: 0,
            target_db: 0.0,
            gain_db: 0.0,
        }
    }

    pub fn process(&mut self, planes: &mut [&mut [f32]]) {
        let frames = planes.first().map_or(0, |plane| plane.len());
        if frames == 0 {
            return;
        }
        self.measure(planes, frames);
        let step = RAMP_DB_PER_SECOND * frames as f32 / self.rate as f32;
        let start = self.gain_db;
        self.gain_db = approach(start, self.target_db, step);
        ramp(planes, db_to_gain(start), db_to_gain(self.gain_db));
    }

    pub fn reset(&mut self) {
        if let Some(meter) = self.meter.as_mut() {
            meter.reset();
        }
        self.unread = 0;
        self.target_db = 0.0;
        self.gain_db = 0.0;
    }

    fn measure(&mut self, planes: &[&mut [f32]], frames: usize) {
        let Some(meter) = self.meter.as_mut() else {
            return;
        };
        if feed(meter, planes).is_err() {
            return;
        }
        self.unread += frames;
        let block = (self.rate as usize + 5) / 10;
        if self.unread < block {
            return;
        }
        self.unread %= block;
        if let Ok(loudness) = meter.loudness_global()
            && loudness.is_finite()
        {
            self.target_db = target_gain(loudness);
        }
    }
}

fn feed(meter: &mut EbuR128, planes: &[&mut [f32]]) -> Result<(), ebur128::Error> {
    if let [left, right] = planes {
        return meter.add_frames_planar_f32(&[left, right]);
    }
    let views: Vec<&[f32]> = planes.iter().map(|plane| &**plane).collect();
    meter.add_frames_planar_f32(&views)
}

fn target_gain(loudness: f64) -> f32 {
    ((TARGET_LUFS - loudness) as f32).clamp(-MAX_CUT_DB, MAX_BOOST_DB)
}

fn approach(current: f32, target: f32, step: f32) -> f32 {
    current + (target - current).clamp(-step, step)
}

fn ramp(planes: &mut [&mut [f32]], from: f32, to: f32) {
    for plane in planes.iter_mut() {
        let step = (to - from) / plane.len() as f32;
        for (index, sample) in plane.iter_mut().enumerate() {
            *sample *= from + step * (index as i32 + 1) as f32;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const RATE: u32 = 48_000;

    fn tone(amplitude: f32, frames: usize) -> Vec<f32> {
        (0..frames)
            .map(|index| {
                amplitude
                    * (2.0 * std::f32::consts::PI * 1_000.0 * index as f32 / RATE as f32).sin()
            })
            .collect()
    }

    fn settle(amplitude: f32, seconds: usize) -> f32 {
        let mut normalizer = Normalizer::new(RATE, 2);
        for _ in 0..seconds * 50 {
            let mut left = tone(amplitude, 960);
            let mut right = tone(amplitude, 960);
            normalizer.process(&mut [&mut left, &mut right]);
        }
        normalizer.gain_db
    }

    #[test]
    fn quiet_tracks_are_raised_and_loud_tracks_lowered() {
        assert!(settle(0.05, 8) > 4.0);
        assert!(settle(1.0, 8) < -2.0);
    }

    #[test]
    fn gain_moves_at_most_three_db_per_second() {
        let gain = settle(0.01, 1);
        assert!(gain <= RAMP_DB_PER_SECOND + 0.01, "gain {gain}");
    }

    #[test]
    fn targets_stay_inside_the_limits() {
        assert_eq!(target_gain(-60.0), MAX_BOOST_DB);
        assert_eq!(target_gain(10.0), -MAX_CUT_DB);
        assert!((target_gain(-20.0) - 6.0).abs() < 1e-6);
    }
}
