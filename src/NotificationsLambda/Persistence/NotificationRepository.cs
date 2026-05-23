using MongoDB.Bson;
using MongoDB.Bson.Serialization.Attributes;
using MongoDB.Driver;

namespace NotificationsLambda.Persistence;

public class NotificationRepository
{
    private readonly IMongoCollection<NotificationDocument> _collection;

    public NotificationRepository()
    {
        var connectionString = Environment.GetEnvironmentVariable("MONGO_CONNECTION_STRING")
            ?? "mongodb://localhost:27017";
        var dbName = Environment.GetEnvironmentVariable("MONGO_DB")
            ?? "notifications";

        var client = new MongoClient(connectionString);
        _collection = client.GetDatabase(dbName)
                            .GetCollection<NotificationDocument>("notifications");
    }

    public Task SaveAsync(NotificationDocument doc) =>
        _collection.InsertOneAsync(doc);
}

public class NotificationDocument
{
    [BsonId]
    [BsonRepresentation(BsonType.String)]
    public string   Id        { get; set; } = Guid.NewGuid().ToString();
    public string   UserId    { get; set; } = string.Empty;
    public string   UserEmail { get; set; } = string.Empty;
    public string   Subject   { get; set; } = string.Empty;
    public string   Body      { get; set; } = string.Empty;
    public string   Type      { get; set; } = string.Empty; // "WelcomeEmail" | "PurchaseConfirmation"
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
