use std::borrow::Cow;

use symphonia::core::audio::{AudioBuffer, AudioBufferRef};
use symphonia::core::codecs::{
    CODEC_TYPE_PCM_F32LE_PLANAR, CodecDescriptor, CodecParameters, Decoder, DecoderOptions,
    FinalizeResult,
};
use symphonia::core::errors::{Error, Result};
use symphonia::core::formats::Packet;

use super::{Chain, SharedFilters};

pub struct DspDecoder {
    inner: Box<dyn Decoder>,
    params: CodecParameters,
    filters: SharedFilters,
    version: u64,
    chain: Option<Chain>,
    buffer: Option<AudioBuffer<f32>>,
}

impl DspDecoder {
    pub fn new(inner: Box<dyn Decoder>, filters: SharedFilters) -> Self {
        let mut params = inner.codec_params().clone();
        params.codec = CODEC_TYPE_PCM_F32LE_PLANAR;
        Self {
            inner,
            params,
            version: filters.version(),
            filters,
            chain: None,
            buffer: None,
        }
    }
}

impl Decoder for DspDecoder {
    fn try_new(_params: &CodecParameters, _options: &DecoderOptions) -> Result<Self> {
        Err(Error::Unsupported(
            "the dsp decoder only wraps another decoder",
        ))
    }

    fn supported_codecs() -> &'static [CodecDescriptor] {
        &[]
    }

    fn reset(&mut self) {
        self.inner.reset();
        if let Some(chain) = self.chain.as_mut() {
            chain.reset();
        }
    }

    fn codec_params(&self) -> &CodecParameters {
        &self.params
    }

    fn decode(&mut self, packet: &Packet) -> Result<AudioBufferRef<'_>> {
        let decoded = self.inner.decode(packet)?;
        let fits = self.buffer.as_ref().is_some_and(|buffer| {
            buffer.capacity() >= decoded.capacity() && buffer.spec() == decoded.spec()
        });
        if !fits {
            self.buffer = Some(decoded.make_equivalent::<f32>());
        }
        let Some(buffer) = self.buffer.as_mut() else {
            return Err(Error::Unsupported("no dsp buffer"));
        };
        decoded.convert(buffer);

        let spec = *buffer.spec();
        let version = self.filters.version();
        if self.chain.is_none() || version != self.version {
            self.version = version;
            self.chain = Some(Chain::new(
                self.filters.get(),
                spec.rate,
                spec.channels.count(),
            ));
        }
        if let Some(chain) = self.chain.as_mut() {
            chain.process(buffer.planes_mut().planes());
        }
        Ok(AudioBufferRef::F32(Cow::Borrowed(buffer)))
    }

    fn finalize(&mut self) -> FinalizeResult {
        self.inner.finalize()
    }

    fn last_decoded(&self) -> AudioBufferRef<'_> {
        match self.buffer.as_ref() {
            Some(buffer) => AudioBufferRef::F32(Cow::Borrowed(buffer)),
            None => self.inner.last_decoded(),
        }
    }
}
