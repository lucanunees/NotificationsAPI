namespace NotificationsLambda.Models;

public class PaymentProcessedEvent
{
    public string  PaymentId { get; set; } = string.Empty;
    public string  UserId    { get; set; } = string.Empty;

    // Presente quando publicado diretamente pela Lambda/testes
    public string  UserEmail { get; set; } = string.Empty;
    public decimal Amount    { get; set; }

    // Formato Lambda: "Approved" | "Declined"
    public string? Status { get; set; }

    // Formato Orchestrator: bool IsSuccessful
    public bool? IsSuccessful { get; set; }

    public DateTime ProcessedAt { get; set; }

    // Resolve aprovação independente do formato recebido
    public bool IsApproved =>
        Status?.Equals("Approved", StringComparison.OrdinalIgnoreCase) == true ||
        IsSuccessful == true;
}
