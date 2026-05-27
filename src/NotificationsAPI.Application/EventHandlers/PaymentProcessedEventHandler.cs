namespace NotificationsAPI.Application.EventHandlers;

using NotificationsAPI.Application.DTOs;
using NotificationsAPI.Application.UseCases;
using NotificationsAPI.Domain.Interfaces;
using Prometheus;

/// <summary>
/// Handler para o evento PaymentProcessedEvent
/// Consome mensagens do RabbitMQ e executa o use case de envio de e-mail de confirmação
/// </summary>
public class PaymentProcessedEventHandler : IEventHandler<PaymentProcessedEventDto>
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

    private readonly SendPurchaseConfirmationUseCase _sendPurchaseConfirmationUseCase;

    public PaymentProcessedEventHandler(SendPurchaseConfirmationUseCase sendPurchaseConfirmationUseCase)
    {
        _sendPurchaseConfirmationUseCase = sendPurchaseConfirmationUseCase;
    }

    /// <summary>
    /// Manipula o evento de pagamento processado
    /// </summary>
    public async Task HandleAsync(PaymentProcessedEventDto @event)
    {
        EventsReceived.WithLabels("payment_processed").Inc();
        Console.WriteLine($"📬 Evento recebido: PaymentProcessedEvent com status '{@event.Status}'");

        // Apenas envia e-mail se o pagamento foi aprovado
        if (@event.Status.Equals("Approved", StringComparison.OrdinalIgnoreCase))
        {
            var stopwatch = System.Diagnostics.Stopwatch.StartNew();
            try
            {
                await _sendPurchaseConfirmationUseCase.ExecuteAsync(
                    @event.PaymentId,
                    @event.UserId,
                    @event.UserEmail,
                    @event.Amount);

                NotificationsSent.WithLabels("purchase_confirmation").Inc();
            }
            catch (Exception)
            {
                NotificationsFailed.WithLabels("purchase_confirmation").Inc();
                throw;
            }
            finally
            {
                stopwatch.Stop();
                RequestDuration.WithLabels("send_purchase_confirmation").Observe(stopwatch.Elapsed.TotalSeconds);
            }
        }
        else
        {
            Console.WriteLine($"⏭️  Pagamento recusado - nenhum e-mail enviado");
        }
    }
}