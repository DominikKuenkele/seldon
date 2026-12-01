use std::{fmt, str::FromStr};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ClientPlatform {
    Android,
    Web,
}

impl ClientPlatform {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Android => "android",
            Self::Web => "web",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub struct AppVersion {
    pub major: u32,
    pub minor: u32,
    pub patch: u32,
    pub build: u32,
}

#[derive(Debug, PartialEq, Eq)]
pub struct InvalidAppVersion;

impl FromStr for AppVersion {
    type Err = InvalidAppVersion;

    fn from_str(value: &str) -> Result<Self, Self::Err> {
        let (name, build) = value.split_once('+').ok_or(InvalidAppVersion)?;
        let mut parts = name.split('.');
        let mut number = || -> Result<u32, InvalidAppVersion> {
            let part = parts.next().ok_or(InvalidAppVersion)?;
            if part.is_empty() || !part.bytes().all(|b| b.is_ascii_digit()) {
                return Err(InvalidAppVersion);
            }
            part.parse().map_err(|_| InvalidAppVersion)
        };
        let version = Self {
            major: number()?,
            minor: number()?,
            patch: number()?,
            build: 0,
        };
        if parts.next().is_some() || build.is_empty() || !build.bytes().all(|b| b.is_ascii_digit())
        {
            return Err(InvalidAppVersion);
        }
        Ok(Self {
            build: build.parse().map_err(|_| InvalidAppVersion)?,
            ..version
        })
    }
}

impl AppVersion {
    pub fn name(&self) -> String {
        format!("{}.{}.{}", self.major, self.minor, self.patch)
    }
}

impl fmt::Display for AppVersion {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            f,
            "{}.{}.{}+{}",
            self.major, self.minor, self.patch, self.build
        )
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Client {
    pub platform: ClientPlatform,
    pub version: AppVersion,
}

impl FromStr for Client {
    type Err = InvalidAppVersion;

    fn from_str(value: &str) -> Result<Self, Self::Err> {
        let (platform, version) = value.split_once('/').ok_or(InvalidAppVersion)?;
        let platform = match platform {
            "android" => ClientPlatform::Android,
            "web" => ClientPlatform::Web,
            _ => return Err(InvalidAppVersion),
        };
        Ok(Self {
            platform,
            version: version.parse()?,
        })
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UpdateNeed {
    None,
    Recommended,
    Required,
}

#[cfg(test)]
mod tests {
    use super::{AppVersion, Client, ClientPlatform, InvalidAppVersion};

    fn version(value: &str) -> AppVersion {
        value.parse().unwrap()
    }

    #[test]
    fn parses_the_pubspec_version() {
        assert_eq!(
            version("1.12.0+34"),
            AppVersion {
                major: 1,
                minor: 12,
                patch: 0,
                build: 34
            }
        );
        assert_eq!(version("1.2.0+4").to_string(), "1.2.0+4");
    }

    #[test]
    fn names_the_version_like_its_release_tag() {
        assert_eq!(version("1.12.0+34").name(), "1.12.0");
    }

    #[test]
    fn rejects_anything_else() {
        for value in [
            "",
            "1.2.0",
            "1.2+4",
            "1.2.0.1+4",
            "1.2.0+",
            "1.2.0+x",
            "v1.2.0+4",
            "1.-2.0+4",
            "1. 2.0+4",
            "99999999999.0.0+1",
        ] {
            assert_eq!(
                value.parse::<AppVersion>(),
                Err(InvalidAppVersion),
                "{value}"
            );
        }
    }

    #[test]
    fn orders_numerically_then_by_build() {
        assert!(version("1.10.0+1") > version("1.9.0+9"));
        assert!(version("1.2.0+5") > version("1.2.0+4"));
        assert!(version("2.0.0+1") > version("1.99.99+99"));
    }

    #[test]
    fn parses_the_client_header() {
        assert_eq!(
            "android/1.2.0+4".parse(),
            Ok(Client {
                platform: ClientPlatform::Android,
                version: version("1.2.0+4"),
            })
        );
        assert_eq!(
            "web/1.2.0+4".parse::<Client>().map(|c| c.platform),
            Ok(ClientPlatform::Web)
        );
        for value in ["ios/1.2.0+4", "android", "android/", "android/1.2.0"] {
            assert_eq!(value.parse::<Client>(), Err(InvalidAppVersion), "{value}");
        }
    }
}
