using Prometheus;

namespace NotificationsAPI.Metrics;

public static class AppMetrics
{
    // ─── Métricas de Negócio ─────────────────────────────────
    public static readonly Counter NotificationsSent = Prometheus.Metrics.CreateCounter(
        "notifications_sent_total",
        "Total de notificações enviadas",
        new CounterConfiguration
        {
            LabelNames = new[] { "type" } // welcome_email, purchase_confirmation
        });

    public static readonly Counter NotificationsFailed = Prometheus.Metrics.CreateCounter(
        "notifications_failed_total",
        "Total de notificações que falharam",
        new CounterConfiguration
        {
            LabelNames = new[] { "type" }
        });

    public static readonly Counter EventsReceived = Prometheus.Metrics.CreateCounter(
        "events_received_total",
        "Total de eventos recebidos do RabbitMQ",
        new CounterConfiguration
        {
            LabelNames = new[] { "event_type" } // user_created, payment_processed
        });

    // ─── Métricas de Cache ─────────────────────────────────
    public static readonly Counter CacheHits = Prometheus.Metrics.CreateCounter(
        "cache_hits_total",
        "Total de cache hits",
        new CounterConfiguration
        {
            LabelNames = new[] { "operation" }
        });

    public static readonly Counter CacheMisses = Prometheus.Metrics.CreateCounter(
        "cache_misses_total",
        "Total de cache misses",
        new CounterConfiguration
        {
            LabelNames = new[] { "operation" }
        });

    // ─── Métricas de Duração ─────────────────────────────────
    public static readonly Histogram RequestDuration = Prometheus.Metrics.CreateHistogram(
        "business_request_duration_seconds",
        "Duração das operações de negócio em segundos",
        new HistogramConfiguration
        {
            LabelNames = new[] { "operation" }
        });
}
