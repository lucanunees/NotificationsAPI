using NotificationsLambda.Models;
using NotificationsLambda.Persistence;

namespace NotificationsLambda.Handlers;

public class PaymentProcessedHandler(NotificationRepository repository)
{
    public async Task HandleAsync(PaymentProcessedEvent evt)
    {
        if (!evt.IsApproved)
        {
            Console.WriteLine($"⏭️  Pagamento não aprovado (UserId: {evt.UserId}) — nenhuma notificação enviada.");
            return;
        }

        var email   = evt.UserEmail;
        var subject = "Compra confirmada!";
        var body    = evt.Amount > 0
            ? $"Sua compra de R$ {evt.Amount:F2} foi confirmada com sucesso! 🎊\nID do Pagamento: {evt.PaymentId}"
            : $"Seu pagamento foi confirmado com sucesso! 🎊\nID do Pagamento: {evt.PaymentId}";

        // Simulação de envio de e-mail
        Console.WriteLine("═══════════════════════════════════════════");
        Console.WriteLine("📧 E-MAIL SIMULADO");
        Console.WriteLine($"   Para:    {(string.IsNullOrEmpty(email) ? "(email não disponível)" : email)}");
        Console.WriteLine($"   Assunto: {subject}");
        Console.WriteLine($"   Corpo:   {body}");
        Console.WriteLine("═══════════════════════════════════════════");

        await repository.SaveAsync(new NotificationDocument
        {
            UserId    = evt.UserId,
            UserEmail = email,
            Subject   = subject,
            Body      = body,
            Type      = "PurchaseConfirmation",
            CreatedAt = DateTime.UtcNow
        });

        Console.WriteLine($"✅ Notificação PurchaseConfirmation salva no MongoDB (UserId: {evt.UserId})");
    }
}
