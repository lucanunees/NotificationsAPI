using Microsoft.EntityFrameworkCore;
using Microsoft.OpenApi;
using NotificationsAPI.HostedServices;
using NotificationsAPI.Infrastructure.DependencyInjection;
using NotificationsAPI.Infrastructure.Persistence;
using Prometheus;
using RedisCache.Library.Extensions;
using System.Text.Json.Serialization;

var builder = WebApplication.CreateBuilder(args);

// Registra todos os serviços (Infrastructure + Application) no container de DI
builder.Services.AddInfrastructure(builder.Configuration);

// Registra o serviço de fundo que consome mensagens do RabbitMQ
builder.Services.AddHostedService<RabbitMQConsumerHostedService>();

// ─── Redis Cache via Kubernetes Secrets ────────────────────────
var redisHost = Environment.GetEnvironmentVariable("REDIS_HOST") ?? "localhost";
var redisPort = Environment.GetEnvironmentVariable("REDIS_PORT") ?? "6379";
var redisPassword = Environment.GetEnvironmentVariable("REDIS_PASSWORD") ?? "";

var redisConnectionString = string.IsNullOrEmpty(redisPassword)
    ? $"{redisHost}:{redisPort}"
    : $"{redisHost}:{redisPort},password={redisPassword},abortConnect=false";

builder.Services.AddRedisCache(options =>
{
    options.ConnectionString = redisConnectionString;
    options.KeyPrefix = "notifications:";
    options.DefaultExpirationInMinutes = 10;
    options.Enabled = true;
});

builder.Services.AddControllers()
    .AddJsonOptions(options =>
        options.JsonSerializerOptions.Converters.Add(new JsonStringEnumConverter()));

builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(options =>
{
    options.SwaggerDoc("V1", new OpenApiInfo
    {
        Title = "FIAP Cloud Games (FCG)",
        Version = "V1",
        Description = "API de Notificações do FIAP Cloud Games (FCG) - Envio de e-mails de boas-vindas e confirmações de compra.",
    });
});

builder.Services.AddHealthChecks();

var app = builder.Build();

// Aplica migrations automaticamente ao iniciar (cria o banco e tabelas)
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<NotificationDbContext>();
    db.Database.Migrate();
}

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI(options =>
    {
        options.SwaggerEndpoint("/swagger/V1/swagger.json", "FIAP Cloud Games (FCG) V1");
    });
}

app.UseHttpsRedirection();

// Métricas HTTP automáticas (request count, duration, in-progress)
app.UseHttpMetrics(options =>
{
    options.AddCustomLabel("app", context => "notification-api");
});

app.UseAuthorization();

app.MapControllers();
app.MapHealthChecks("/health");

// ─── Endpoint GET /api/notifications/{userId} com Cache ─────────
app.MapGet("/api/notifications/{userId:guid}", async (
    Guid userId,
    NotificationsAPI.Domain.Interfaces.INotificationRepository repository,
    RedisCache.Library.Interfaces.ICacheService cacheService) =>
{
    var cacheKey = $"notifications:{userId}";
    var stopwatch = System.Diagnostics.Stopwatch.StartNew();

    var cached = await cacheService.GetAsync<IEnumerable<NotificationsAPI.Domain.Entities.Notification>>(cacheKey);
    if (cached is not null)
    {
        stopwatch.Stop();
        NotificationsAPI.Metrics.AppMetrics.CacheHits.WithLabels("get_notifications").Inc();
        NotificationsAPI.Metrics.AppMetrics.RequestDuration.WithLabels("get_notifications").Observe(stopwatch.Elapsed.TotalSeconds);
        return Results.Ok(cached);
    }

    NotificationsAPI.Metrics.AppMetrics.CacheMisses.WithLabels("get_notifications").Inc();

    var notifications = await repository.GetByUserIdAsync(userId);
    await cacheService.SetAsync(cacheKey, notifications, TimeSpan.FromMinutes(5));

    stopwatch.Stop();
    NotificationsAPI.Metrics.AppMetrics.RequestDuration.WithLabels("get_notifications").Observe(stopwatch.Elapsed.TotalSeconds);
    return Results.Ok(notifications);
});

// ─── Endpoint GET /api/notifications/{id} por ID ─────────────────
app.MapGet("/api/notifications/detail/{id:guid}", async (
    Guid id,
    NotificationsAPI.Domain.Interfaces.INotificationRepository repository,
    RedisCache.Library.Interfaces.ICacheService cacheService) =>
{
    var cacheKey = $"notifications:detail:{id}";

    var cached = await cacheService.GetAsync<NotificationsAPI.Domain.Entities.Notification>(cacheKey);
    if (cached is not null)
    {
        NotificationsAPI.Metrics.AppMetrics.CacheHits.WithLabels("get_notification_by_id").Inc();
        return Results.Ok(cached);
    }

    NotificationsAPI.Metrics.AppMetrics.CacheMisses.WithLabels("get_notification_by_id").Inc();

    var notification = await repository.GetByIdAsync(id);
    if (notification is null) return Results.NotFound();

    await cacheService.SetAsync(cacheKey, notification, TimeSpan.FromMinutes(5));
    return Results.Ok(notification);
});

app.MapMetrics();

app.Run();