use std::fmt;

/// Any failure inside a repository implementation. Keeps the domain free of
/// storage-specific error types; infrastructure errors convert via `?`.
///
/// Deliberately doesn't implement `std::error::Error` itself, so the blanket
/// `From` below doesn't collide with `From<T> for T`.
pub struct StorageError(Box<dyn std::error::Error + Send + Sync>);

impl<E: std::error::Error + Send + Sync + 'static> From<E> for StorageError {
    fn from(error: E) -> Self {
        Self(Box::new(error))
    }
}

impl fmt::Debug for StorageError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        fmt::Debug::fmt(&self.0, formatter)
    }
}

impl fmt::Display for StorageError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        fmt::Display::fmt(&self.0, formatter)
    }
}
