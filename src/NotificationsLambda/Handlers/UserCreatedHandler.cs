using NotificationsLambda.Models;
using NotificationsLambda.Persistence;

namespace NotificationsLambda.Handlers;

public class UserCreatedHandler(NotificationRepository repository)
{
    public async Task HandleAsync(UserCreatedEvent evt)
    {
        var email   = evt.ResolvedEmail;
        var name    = evt.ResolvedName;
        var subject = "Bem-vindo ao nosso serviço!";
        var body    = $"Olá {name}! Suas credenciais foram criadas com sucesso. Bem-vindo! 🎉";

        // Simulação de envio de e-mail
        Console.WriteLine("═══════════════════════════════════════════");
        Console.WriteLine("📧 E-MAIL SIMULADO");
        Console.WriteLine($"   Para:    {email}");
        Console.WriteLine($"   Assunto: {subject}");
        Console.WriteLine($"   Corpo:   {body}");
        Console.WriteLine("═══════════════════════════════════════════");

        await repository.SaveAsync(new NotificationDocument
        {
            UserId    = evt.UserId,
            UserEmail = email,
            Subject   = subject,
            Body      = body,
            Type      = "WelcomeEmail",
            CreatedAt = DateTime.UtcNow
        });

        Console.WriteLine($"✅ Notificação WelcomeEmail salva no MongoDB para {email}");
    }
}
