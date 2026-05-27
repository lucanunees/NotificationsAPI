namespace NotificationsAPI.Application.EventHandlers;

using NotificationsAPI.Application.DTOs;
using NotificationsAPI.Application.UseCases;
using NotificationsAPI.Domain.Interfaces;
using Prometheus;

/// <summary>
/// Handler para o evento UserCreatedEvent
/// Consome mensagens do RabbitMQ e executa o use case de envio de e-mail de boas-vindas
/// </summary>
public class UserCreatedEventHandler : IEventHandler<UserCreatedEventDto>
{
    private static readonly Counter EventsReceived = Prometheus.Metrics.CreateCounter(
        "events_received_total", "Total de eventos recebidos",
        new CounterConfiguration { LabelNames = new[] { "event_type" } });

    private static readonly Counter NotificationsSent = Prometheus.Metrics.CreateCounter(
        "notifications_sent_total", "Total de notificações enviadas",
        new CounterConfiguration { LabelNames = new[] { "type" } });

    private static readonly Counter NotificationsFailed = Prometheus.Metrics.CreateCounter(
        "notifications_failed_total", "Total de notificações que falharam",
        new CounterConfiguration { LabelNames = new[] { "type" } });

    private static readonly Histogram RequestDuration = Prometheus.Metrics.CreateHistogram(
        "business_request_duration_seconds", "Duração das operações de negócio",
        new HistogramConfiguration { LabelNames = new[] { "operation" } });

    private readonly SendWelcomeEmailUseCase _sendWelcomeEmailUseCase;

    public UserCreatedEventHandler(SendWelcomeEmailUseCase sendWelcomeEmailUseCase)
    {
        _sendWelcomeEmailUseCase = sendWelcomeEmailUseCase;
    }

    /// <summary>
    /// Manipula o evento de criação de usuário
    /// </summary>
    public async Task HandleAsync(UserCreatedEventDto @event)
    {
        EventsReceived.WithLabels("user_created").Inc();
        Console.WriteLine($"📬 Evento recebido: UserCreatedEvent para {{{@event.UserEmail}}}");

        var stopwatch = System.Diagnostics.Stopwatch.StartNew();
        try
        {
            await _sendWelcomeEmailUseCase.ExecuteAsync(
                @event.UserId,
                @event.UserName,
                @event.UserEmail);

            NotificationsSent.WithLabels("welcome_email").Inc();
        }
        catch (Exception)
        {
            NotificationsFailed.WithLabels("welcome_email").Inc();
            throw;
        }
        finally
        {
            stopwatch.Stop();
            RequestDuration.WithLabels("send_welcome_email").Observe(stopwatch.Elapsed.TotalSeconds);
        }
    }
}