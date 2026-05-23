namespace NotificationsLambda.Models;

public class UserCreatedEvent
{
    public string UserId { get; set; } = string.Empty;

    // Aceita "UserName" (formato direto) — ausente no Orchestrator
    public string UserName { get; set; } = string.Empty;

    // Aceita "UserEmail" (formato Lambda) OU "Email" (formato Orchestrator)
    public string UserEmail { get; set; } = string.Empty;
    public string Email     { get; set; } = string.Empty;

    public DateTime CreatedAt { get; set; }

    // Helpers de resolução — independente de quem publicou o evento
    public string ResolvedEmail => !string.IsNullOrEmpty(UserEmail) ? UserEmail : Email;
    public string ResolvedName  => !string.IsNullOrEmpty(UserName)  ? UserName  : ResolvedEmail;
}
