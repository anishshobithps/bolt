mod biquad;
mod compressor;
mod decoder;
mod loudness;

use std::f32::consts::FRAC_1_SQRT_2;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, RwLock};

use songbird::input::codecs::{get_codec_registry, get_probe};
use songbird::input::{Input, LiveInput};

use self::biquad::{Band, Biquad, Shape};
use self::compressor::{Compressor, db_to_gain};
use self::decoder::DspDecoder;
use self::loudness::Normalizer;
use crate::error::EngineError;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Eq {
    #[default]
    Flat,
    Bass,
    HeavyBass,
    Vocal,
    Treble,
    Soft,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Filters {
    pub eq: Eq,
    pub normalize: bool,
    pub compressor: bool,
}

impl Filters {
    pub fn active(&self) -> bool {
        self.eq != Eq::Flat || self.normalize || self.compressor
    }
}

impl Eq {
    pub fn parse(name: &str) -> Self {
        match name {
            "bass" => Self::Bass,
            "heavy_bass" => Self::HeavyBass,
            "vocal" => Self::Vocal,
            "treble" => Self::Treble,
            "soft" => Self::Soft,
            _ => Self::Flat,
        }
    }

    fn bands(self) -> Vec<Band> {
        match self {
            Self::Flat => vec![],
            Self::Bass => vec![band(Shape::LowShelf, 110.0, 6.0)],
            Self::HeavyBass => vec![
                band(Shape::LowShelf, 90.0, 10.0),
                band(Shape::Peaking, 3_000.0, -1.5),
            ],
            Self::Vocal => vec![
                band(Shape::LowShelf, 150.0, -3.0),
                band(Shape::Peaking, 2_800.0, 4.0),
                band(Shape::HighShelf, 9_000.0, 1.0),
            ],
            Self::Treble => vec![band(Shape::HighShelf, 7_000.0, 6.0)],
            Self::Soft => vec![
                band(Shape::LowShelf, 100.0, 2.0),
                band(Shape::HighShelf, 6_000.0, -6.0),
            ],
        }
    }
}

fn band(shape: Shape, frequency: f32, gain_db: f32) -> Band {
    Band {
        shape,
        frequency,
        gain_db,
        q: FRAC_1_SQRT_2,
    }
}

#[derive(Clone, Default)]
pub struct SharedFilters {
    filters: Arc<RwLock<Filters>>,
    version: Arc<AtomicU64>,
}

impl SharedFilters {
    pub fn get(&self) -> Filters {
        self.filters
            .read()
            .map(|filters| *filters)
            .unwrap_or_default()
    }

    pub fn set(&self, filters: Filters) {
        if let Ok(mut current) = self.filters.write() {
            *current = filters;
            self.version.fetch_add(1, Ordering::AcqRel);
        }
    }

    fn version(&self) -> u64 {
        self.version.load(Ordering::Acquire)
    }
}

pub struct Chain {
    eq: Vec<Biquad>,
    preamp: f32,
    compressor: Option<Compressor>,
    normalizer: Option<Normalizer>,
}

impl Chain {
    pub fn new(filters: Filters, rate: u32, channels: usize) -> Self {
        let bands = filters.eq.bands();
        let boost = bands.iter().map(|band| band.gain_db).fold(0.0, f32::max);
        Self {
            eq: bands
                .into_iter()
                .map(|band| Biquad::new(band, rate, channels))
                .collect(),
            preamp: db_to_gain(-boost / 2.0),
            compressor: filters.compressor.then(|| Compressor::new(rate)),
            normalizer: filters.normalize.then(|| Normalizer::new(rate, channels)),
        }
    }

    pub fn process(&mut self, planes: &mut [&mut [f32]]) {
        if let Some(normalizer) = self.normalizer.as_mut() {
            normalizer.process(planes);
        }
        if !self.eq.is_empty() {
            self.equalize(planes);
        }
        if let Some(compressor) = self.compressor.as_mut() {
            compressor.process(planes);
        }
    }

    pub fn reset(&mut self) {
        self.eq.iter_mut().for_each(Biquad::reset);
        if let Some(compressor) = self.compressor.as_mut() {
            compressor.reset();
        }
        if let Some(normalizer) = self.normalizer.as_mut() {
            normalizer.reset();
        }
    }

    fn equalize(&mut self, planes: &mut [&mut [f32]]) {
        for (channel, plane) in planes.iter_mut().enumerate() {
            plane.iter_mut().for_each(|sample| *sample *= self.preamp);
            for filter in self.eq.iter_mut() {
                filter.process(channel, plane);
            }
        }
    }
}

pub async fn prepare(input: Input, filters: SharedFilters) -> Result<Input, EngineError> {
    let playable = input
        .make_playable_async(get_codec_registry(), get_probe())
        .await
        .map_err(|error| EngineError::Decode(error.to_string()))?;
    match playable {
        Input::Live(LiveInput::Parsed(mut parsed), _) => {
            parsed.decoder = Box::new(DspDecoder::new(parsed.decoder, filters));
            Ok(Input::Live(LiveInput::Parsed(parsed), None))
        }
        other => Ok(other),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn filters_are_active_only_when_something_is_on() {
        assert!(!Filters::default().active());
        assert!(
            Filters {
                normalize: true,
                ..Filters::default()
            }
            .active()
        );
        assert!(
            Filters {
                eq: Eq::Bass,
                ..Filters::default()
            }
            .active()
        );
    }

    #[test]
    fn eq_names_parse_and_unknown_names_mean_flat() {
        assert_eq!(Eq::parse("heavy_bass"), Eq::HeavyBass);
        assert_eq!(Eq::parse("vocal"), Eq::Vocal);
        assert_eq!(Eq::parse("nonsense"), Eq::Flat);
    }

    #[test]
    fn shared_filters_bump_their_version_on_change() {
        let shared = SharedFilters::default();
        let before = shared.version();
        shared.set(Filters {
            compressor: true,
            ..Filters::default()
        });
        assert!(shared.version() > before);
        assert!(shared.get().compressor);
    }

    #[test]
    fn boosting_presets_leave_headroom_so_peaks_do_not_explode() {
        let mut chain = Chain::new(
            Filters {
                eq: Eq::HeavyBass,
                ..Filters::default()
            },
            48_000,
            2,
        );
        let mut left: Vec<f32> = (0..48_000)
            .map(|index| (2.0 * std::f32::consts::PI * 60.0 * index as f32 / 48_000.0).sin())
            .collect();
        let mut right = left.clone();
        chain.process(&mut [&mut left, &mut right]);
        let peak = left[24_000..]
            .iter()
            .fold(0.0f32, |peak, sample| peak.max(sample.abs()));
        assert!(peak < 2.0, "peak {peak}");
        assert!(peak > 1.2, "peak {peak}");
    }

    #[test]
    fn a_flat_chain_leaves_audio_untouched() {
        let mut chain = Chain::new(Filters::default(), 48_000, 2);
        let mut left = vec![0.5; 32];
        let mut right = vec![-0.5; 32];
        chain.process(&mut [&mut left, &mut right]);
        assert!(left.iter().all(|sample| *sample == 0.5));
        assert!(right.iter().all(|sample| *sample == -0.5));
    }
}

#[cfg(test)]
mod stream_tests {
    use songbird::input::HttpRequest;
    use symphonia::core::codecs::CODEC_TYPE_PCM_F32LE_PLANAR;

    use super::*;

    #[tokio::test(flavor = "multi_thread")]
    #[ignore = "needs BOLT_DSP_TEST_URL pointing at a real audio stream"]
    async fn a_real_stream_decodes_through_the_filter_chain() {
        let url = std::env::var("BOLT_DSP_TEST_URL").expect("BOLT_DSP_TEST_URL");
        let shared = SharedFilters::default();
        shared.set(Filters {
            eq: Eq::Bass,
            normalize: true,
            compressor: true,
        });
        let input = HttpRequest::new(reqwest::Client::new(), url).into();
        let Input::Live(LiveInput::Parsed(mut parsed), _) = prepare(input, shared).await.unwrap()
        else {
            panic!("the stream did not parse");
        };
        assert_eq!(
            parsed.decoder.codec_params().codec,
            CODEC_TYPE_PCM_F32LE_PLANAR
        );
        let frames = tokio::task::spawn_blocking(move || {
            let mut frames = 0;
            while frames < 96_000 {
                let packet = parsed.format.next_packet().unwrap();
                if packet.track_id() == parsed.track_id {
                    frames += parsed.decoder.decode(&packet).unwrap().frames();
                }
            }
            frames
        })
        .await
        .unwrap();
        assert!(frames >= 96_000);
    }
}
