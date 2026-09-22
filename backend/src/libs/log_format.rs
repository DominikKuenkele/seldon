use std::fmt;

use tracing::{
    Event, Subscriber,
    field::{Field, Visit},
};
use tracing_subscriber::{
    fmt::{
        FmtContext, FormatEvent, FormatFields, FormattedFields,
        format::Writer,
        time::{FormatTime, SystemTime},
    },
    registry::LookupSpan,
};

/// Renders each event as a small YAML document. Multi-line field values
/// (e.g. JSON request/response bodies logged by the body-logging
/// middleware) are kept as literal block scalars instead of being escaped
/// onto a single line, which is what makes this more readable than the
/// stock "pretty" or "json" formats for that use case.
pub struct YamlEventFormat;

impl<S, N> FormatEvent<S, N> for YamlEventFormat
where
    S: Subscriber + for<'a> LookupSpan<'a>,
    N: for<'a> FormatFields<'a> + 'static,
{
    fn format_event(
        &self,
        ctx: &FmtContext<'_, S, N>,
        mut writer: Writer<'_>,
        event: &Event<'_>,
    ) -> fmt::Result {
        let meta = event.metadata();

        write!(writer, "- timestamp: ")?;
        SystemTime.format_time(&mut writer)?;
        writeln!(writer)?;
        writeln!(writer, "  level: {}", meta.level())?;
        writeln!(writer, "  target: {}", meta.target())?;

        if let Some(scope) = ctx.event_scope() {
            let spans: Vec<String> = scope
                .from_root()
                .map(|span| {
                    let fields = span
                        .extensions()
                        .get::<FormattedFields<N>>()
                        .map(|f| f.fields.clone())
                        .filter(|f| !f.is_empty());
                    match fields {
                        Some(fields) => format!("{}{{{}}}", span.name(), fields),
                        None => span.name().to_string(),
                    }
                })
                .collect();
            if !spans.is_empty() {
                writeln!(writer, "  span: {}", spans.join(" > "))?;
            }
        }

        let mut visitor = FieldVisitor {
            writer: &mut writer,
            result: Ok(()),
        };
        event.record(&mut visitor);
        visitor.result
    }
}

struct FieldVisitor<'a, 'writer> {
    writer: &'a mut Writer<'writer>,
    result: fmt::Result,
}

impl Visit for FieldVisitor<'_, '_> {
    fn record_str(&mut self, field: &Field, value: &str) {
        self.write_field(field.name(), value);
    }

    fn record_bool(&mut self, field: &Field, value: bool) {
        self.write_field(field.name(), &value.to_string());
    }

    fn record_i64(&mut self, field: &Field, value: i64) {
        self.write_field(field.name(), &value.to_string());
    }

    fn record_u64(&mut self, field: &Field, value: u64) {
        self.write_field(field.name(), &value.to_string());
    }

    fn record_f64(&mut self, field: &Field, value: f64) {
        self.write_field(field.name(), &value.to_string());
    }

    fn record_debug(&mut self, field: &Field, value: &dyn fmt::Debug) {
        self.write_field(field.name(), &format!("{value:?}"));
    }
}

impl FieldVisitor<'_, '_> {
    fn write_field(&mut self, key: &str, value: &str) {
        if self.result.is_err() {
            return;
        }

        // Pretty-print field values that are themselves JSON (e.g. logged
        // request/response bodies) so they read as an indented block
        // instead of one long escaped line.
        let pretty_json = serde_json::from_str::<serde_json::Value>(value)
            .ok()
            .and_then(|v| serde_json::to_string_pretty(&v).ok());
        let block = pretty_json.as_deref().unwrap_or(value);

        self.result = (|| -> fmt::Result {
            if block.contains('\n') {
                writeln!(self.writer, "  {key}: |")?;
                for line in block.lines() {
                    writeln!(self.writer, "    {line}")?;
                }
            } else {
                writeln!(self.writer, "  {key}: {block}")?;
            }
            Ok(())
        })();
    }
}
