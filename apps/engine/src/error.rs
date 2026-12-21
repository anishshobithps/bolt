use tonic::Status;

#[derive(Debug, thiserror::Error)]
pub enum EngineError {
    #[error("{0} must be a non-zero snowflake")]
    InvalidId(&'static str),
    #[error("{0} is required")]
    Missing(&'static str),
    #[error("no player for guild {0}")]
    NoPlayer(u64),
    #[error("nothing is playing in guild {0}")]
    NothingPlaying(u64),
    #[error("invalid stream header: {0}")]
    InvalidHeader(String),
    #[error("invalid stream source address: {0}")]
    InvalidSourceAddress(String),
    #[error("http client setup failed: {0}")]
    HttpClient(String),
    #[error("could not open the stream for filters: {0}")]
    Decode(String),
    #[error("voice connection failed: {0}")]
    Connection(#[from] songbird::error::ConnectionError),
    #[error("the player did not answer in time")]
    Unresponsive,
    #[error("track control failed: {0}")]
    Control(#[from] songbird::error::ControlError),
}

impl From<EngineError> for Status {
    fn from(error: EngineError) -> Self {
        let message = error.to_string();
        match error {
            EngineError::InvalidId(_)
            | EngineError::Missing(_)
            | EngineError::InvalidHeader(_)
            | EngineError::InvalidSourceAddress(_)
            | EngineError::Decode(_) => Status::invalid_argument(message),
            EngineError::NoPlayer(_) | EngineError::NothingPlaying(_) => {
                Status::failed_precondition(message)
            }
            EngineError::Connection(_) | EngineError::Unresponsive => Status::unavailable(message),
            EngineError::Control(_) | EngineError::HttpClient(_) => Status::internal(message),
        }
    }
}
