use crate::entities::client::{AppVersion, Client, InvalidAppVersion, UpdateNeed};

pub const BUILT_WITH_APP_VERSION: &str = env!("SELDON_APP_VERSION");

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct UpdatePolicy {
    minimum: Option<AppVersion>,
    recommended: AppVersion,
}

impl UpdatePolicy {
    pub fn new(
        minimum: Option<&str>,
        recommended: Option<&str>,
    ) -> Result<Self, InvalidAppVersion> {
        let minimum = minimum.map(str::parse).transpose()?;
        let recommended: AppVersion = recommended.unwrap_or(BUILT_WITH_APP_VERSION).parse()?;
        Ok(Self {
            minimum,
            recommended: minimum.map_or(recommended, |minimum| minimum.max(recommended)),
        })
    }

    /// Apps without the header predate it and couldn't show a notice anyway.
    pub fn need(&self, client: Option<Client>) -> UpdateNeed {
        let Some(client) = client else {
            return UpdateNeed::None;
        };
        if self.minimum.is_some_and(|minimum| client.version < minimum) {
            UpdateNeed::Required
        } else if client.version < self.recommended {
            UpdateNeed::Recommended
        } else {
            UpdateNeed::None
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{BUILT_WITH_APP_VERSION, UpdatePolicy};
    use crate::entities::client::{AppVersion, Client, ClientPlatform, UpdateNeed};

    fn client(version: &str) -> Client {
        Client {
            platform: ClientPlatform::Android,
            version: version.parse().unwrap(),
        }
    }

    #[test]
    fn recommends_the_version_the_backend_was_built_with_by_default() {
        let built: AppVersion = BUILT_WITH_APP_VERSION.parse().unwrap();
        let policy = UpdatePolicy::new(None, None).unwrap();

        assert_eq!(
            policy.need(Some(client(BUILT_WITH_APP_VERSION))),
            UpdateNeed::None
        );
        let older = AppVersion {
            build: built.build - 1,
            ..built
        };
        assert_eq!(
            policy.need(Some(client(&older.to_string()))),
            UpdateNeed::Recommended
        );
    }

    #[test]
    fn requires_only_below_the_minimum() {
        let policy = UpdatePolicy::new(Some("1.1.0+3"), Some("1.3.0+5")).unwrap();

        assert_eq!(policy.need(Some(client("1.0.0+2"))), UpdateNeed::Required);
        assert_eq!(
            policy.need(Some(client("1.1.0+3"))),
            UpdateNeed::Recommended
        );
        assert_eq!(policy.need(Some(client("1.3.0+5"))), UpdateNeed::None);
        assert_eq!(policy.need(Some(client("1.4.0+6"))), UpdateNeed::None);
    }

    #[test]
    fn apps_without_the_header_are_left_alone() {
        let policy = UpdatePolicy::new(Some("9.0.0+99"), None).unwrap();
        assert_eq!(policy.need(None), UpdateNeed::None);
    }

    #[test]
    fn a_minimum_above_the_recommendation_raises_it() {
        let policy = UpdatePolicy::new(Some("2.0.0+9"), Some("1.0.0+1")).unwrap();
        assert_eq!(policy.need(Some(client("2.0.0+9"))), UpdateNeed::None);
    }

    #[test]
    fn rejects_an_invalid_configuration() {
        assert!(UpdatePolicy::new(Some("2.0"), None).is_err());
        assert!(UpdatePolicy::new(None, Some("latest")).is_err());
    }
}
