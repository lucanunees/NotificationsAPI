using Amazon.Lambda.Core;
using Amazon.Lambda.RuntimeSupport;
using Amazon.Lambda.SQSEvents;
using Amazon.Lambda.Serialization.SystemTextJson;
using System.Text.Json;
using NotificationsLambda.Handlers;
using NotificationsLambda.Models;
using NotificationsLambda.Persistence;

[assembly: LambdaSerializer(typeof(DefaultLambdaJsonSerializer))]

namespace NotificationsLambda;

public class Function
{
    private static readonly JsonSerializerOptions JsonOpts = new() { PropertyNameCaseInsensitive = true };

    // Repositório instanciado uma vez — reutilizado em warm starts
    private readonly NotificationRepository _repository = new();

    public async Task FunctionHandler(SQSEvent sqsEvent, ILambdaContext context)
    {
        context.Logger.LogInformation($"[Lambda] {sqsEvent.Records.Count} mensagem(ns) recebida(s)");

        foreach (var record in sqsEvent.Records)
        {
            // Extrai nome da fila do ARN: arn:aws:sqs:region:account:queue-name
            var queue = record.EventSourceArn?.Split(':').LastOrDefault() ?? string.Empty;

            context.Logger.LogInformation($"[Lambda] Processando mensagem | fila: {queue}");

            if (queue.Contains("user-created"))
            {
                var evt = JsonSerializer.Deserialize<UserCreatedEvent>(record.Body, JsonOpts)
                    ?? throw new InvalidOperationException("Falha ao desserializar UserCreatedEvent");

                await new UserCreatedHandler(_repository).HandleAsync(evt);
            }
            else if (queue.Contains("payment-processed"))
            {
                var evt = JsonSerializer.Deserialize<PaymentProcessedEvent>(record.Body, JsonOpts)
                    ?? throw new InvalidOperationException("Falha ao desserializar PaymentProcessedEvent");

                await new PaymentProcessedHandler(_repository).HandleAsync(evt);
            }
            else
            {
                context.Logger.LogWarning($"[Lambda] ⚠️ Fila desconhecida '{queue}' — mensagem ignorada");
            }
        }
    }

    public static async Task Main(string[] args)
    {
        var function = new Function();

        await LambdaBootstrapBuilder
            .Create<SQSEvent, Task>(function.FunctionHandler, new DefaultLambdaJsonSerializer())
            .Build()
            .RunAsync();
    }
}
