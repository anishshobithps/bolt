use std::net::IpAddr;

use dashmap::DashMap;

use crate::error::EngineError;

const MAX_BOUND_CLIENTS: usize = 64;

pub struct HttpClients {
    shared: reqwest::Client,
    bound: DashMap<IpAddr, reqwest::Client>,
}

impl HttpClients {
    pub fn new() -> Self {
        Self {
            shared: reqwest::Client::new(),
            bound: DashMap::new(),
        }
    }

    pub fn for_source(&self, source_address: &str) -> Result<reqwest::Client, EngineError> {
        if source_address.is_empty() {
            return Ok(self.shared.clone());
        }
        let address = parse_address(source_address)?;
        if let Some(client) = self.bound.get(&address) {
            return Ok(client.clone());
        }
        if self.bound.len() >= MAX_BOUND_CLIENTS {
            self.bound.clear();
        }
        let client = bound_client(address)?;
        self.bound.insert(address, client.clone());
        Ok(client)
    }
}

fn parse_address(source_address: &str) -> Result<IpAddr, EngineError> {
    source_address
        .parse()
        .map_err(|_| EngineError::InvalidSourceAddress(source_address.to_owned()))
}

fn bound_client(address: IpAddr) -> Result<reqwest::Client, EngineError> {
    reqwest::Client::builder()
        .local_address(address)
        .build()
        .map_err(|error| EngineError::HttpClient(error.to_string()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    #[test]
    fn empty_address_uses_the_shared_client() {
        let clients = HttpClients::new();
        assert!(clients.for_source("").is_ok());
        assert!(clients.bound.is_empty());
    }

    #[test]
    fn bound_clients_are_reused_per_address() {
        let clients = HttpClients::new();
        clients.for_source("127.0.0.1").unwrap();
        clients.for_source("127.0.0.1").unwrap();
        clients.for_source("::1").unwrap();
        assert_eq!(clients.bound.len(), 2);
    }

    #[test]
    fn invalid_addresses_are_rejected() {
        let clients = HttpClients::new();
        assert!(matches!(
            clients.for_source("not-an-ip"),
            Err(EngineError::InvalidSourceAddress(_))
        ));
    }

    #[tokio::test]
    async fn bound_client_connects_from_its_address() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("http://{}/", listener.local_addr().unwrap());
        let server = tokio::spawn(async move {
            let (mut socket, peer) = listener.accept().await.unwrap();
            let mut request = [0u8; 1024];
            let _ = socket.read(&mut request).await.unwrap();
            socket
                .write_all(b"HTTP/1.1 204 No Content\r\nContent-Length: 0\r\n\r\n")
                .await
                .unwrap();
            peer.ip()
        });
        let client = HttpClients::new().for_source("127.0.0.1").unwrap();
        let response = client.get(url).send().await.unwrap();
        assert_eq!(response.status(), reqwest::StatusCode::NO_CONTENT);
        assert_eq!(
            server.await.unwrap(),
            "127.0.0.1".parse::<IpAddr>().unwrap()
        );
    }
}
