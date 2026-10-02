#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UserEvent {
    DataChanged,
    ProfileChanged,
    SessionsChanged,
    /// Events were dropped for a slow subscriber, so it should refresh everything.
    Missed,
}
