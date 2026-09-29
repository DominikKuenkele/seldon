use std::{
    net::{IpAddr, Ipv4Addr, SocketAddr},
    num::NonZeroU32,
    sync::Arc,
};

use axum::{
    extract::{ConnectInfo, Request, State},
    http::StatusCode,
    middleware::Next,
    response::Response,
};
use governor::{DefaultKeyedRateLimiter, Quota};

pub struct RateLimiter(DefaultKeyedRateLimiter<IpAddr>);

impl RateLimiter {
    pub fn per_minute(requests: u32) -> Arc<Self> {
        let quota = Quota::per_minute(NonZeroU32::new(requests).unwrap_or(NonZeroU32::MIN));
        Arc::new(Self(governor::RateLimiter::keyed(quota)))
    }

    pub fn forget_idle_clients(&self) {
        self.0.retain_recent();
    }
}

pub async fn rate_limit(
    State(limiter): State<Arc<RateLimiter>>,
    request: Request,
    next: Next,
) -> Result<Response, StatusCode> {
    if limiter.0.check_key(&client_ip(&request)).is_err() {
        tracing::warn!("Rate limit exceeded on {}", request.uri().path());
        return Err(StatusCode::TOO_MANY_REQUESTS);
    }
    Ok(next.run(request).await)
}

/// Forwarding headers only count when a local reverse proxy set them; anyone else
/// could send any address.
fn client_ip(request: &Request) -> IpAddr {
    let peer = request
        .extensions()
        .get::<ConnectInfo<SocketAddr>>()
        .map_or(IpAddr::V4(Ipv4Addr::UNSPECIFIED), |ConnectInfo(address)| {
            address.ip()
        });
    let behind_proxy = match peer {
        IpAddr::V4(ip) => ip.is_loopback() || ip.is_private(),
        IpAddr::V6(ip) => ip.is_loopback() || ip.is_unique_local(),
    };
    if !behind_proxy {
        return peer;
    }
    forwarded_client(request.headers()).unwrap_or(peer)
}

/// The proxy appends the address it saw, so only the last entry can be trusted.
fn forwarded_client(headers: &axum::http::HeaderMap) -> Option<IpAddr> {
    headers
        .get("x-forwarded-for")?
        .to_str()
        .ok()?
        .rsplit(',')
        .next()?
        .trim()
        .parse()
        .ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_client_cannot_pick_its_own_address_through_the_proxy() {
        let mut headers = axum::http::HeaderMap::new();
        headers.insert("x-forwarded-for", "1.2.3.4, 203.0.113.7".parse().unwrap());

        assert_eq!(forwarded_client(&headers), "203.0.113.7".parse().ok());
    }
}
