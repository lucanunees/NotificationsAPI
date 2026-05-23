# Como Testar — NotificationsLambda + LocalStack

Guia para validar o funcionamento da Lambda localmente antes de subir para a AWS.

---

## Pré-requisitos

- Docker rodando
- AWS CLI instalado (`aws --version`)
- Token do LocalStack Hobby
- Imagem da Lambda buildada (veja abaixo)

---

## 1. Build da imagem Lambda

Na raiz do repositório `NotificationsAPI`:

```bash
bash build-lambda.sh
```

Confirme que a imagem foi criada:

```bash
docker images | grep notifications-lambda
```

---

## 2. Subir a infraestrutura

No repositório `Orchestrator`, crie o arquivo `.env` com o token:

```bash
echo "LOCALSTACK_AUTH_TOKEN=<seu_token>" > .env
```

Suba os containers:

```bash
docker compose --env-file .env up -d
```

Aguarde todos ficarem `healthy`:

```bash
docker compose ps
```

---

## 3. Configurar a Lambda no LocalStack

> Execute uma vez após subir os containers, ou sempre que recriar o ambiente.

```bash
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test

# Remove função antiga (se existir)
aws --endpoint-url http://localhost:4566 --region us-east-1 \
  lambda delete-function --function-name notifications-lambda 2>/dev/null || true

# Cria a função Lambda apontando para a imagem local
aws --endpoint-url http://localhost:4566 --region us-east-1 \
  lambda create-function \
  --function-name notifications-lambda \
  --package-type Image \
  --code ImageUri=davidjmarinho/notifications-lambda:latest \
  --role arn:aws:iam::000000000000:role/lambda-notifications-role \
  --environment "Variables={MONGO_CONNECTION_STRING=mongodb://mongodb:27017,MONGO_DB=notifications}" \
  --timeout 30 \
  --memory-size 256

# Cria os event source mappings (SQS → Lambda)
aws --endpoint-url http://localhost:4566 --region us-east-1 \
  lambda create-event-source-mapping \
  --function-name notifications-lambda \
  --event-source-arn arn:aws:sqs:us-east-1:000000000000:user-created-queue \
  --batch-size 1

aws --endpoint-url http://localhost:4566 --region us-east-1 \
  lambda create-event-source-mapping \
  --function-name notifications-lambda \
  --event-source-arn arn:aws:sqs:us-east-1:000000000000:payment-processed-queue \
  --batch-size 1
```

Verifique se a Lambda ficou `Active`:

```bash
aws --endpoint-url http://localhost:4566 --region us-east-1 \
  lambda get-function \
  --function-name notifications-lambda \
  --query 'Configuration.{State:State}' \
  --output table
```

---

## 4. Testar

### Opção A — Teste isolado da Lambda (via SQS direto)

Envia um evento diretamente na fila, sem passar pelo Orchestrator.

**Evento: UserCreated (e-mail de boas-vindas)**

```bash
aws --endpoint-url http://localhost:4566 --region us-east-1 \
  sqs send-message \
  --queue-url http://localhost:4566/000000000000/user-created-queue \
  --message-body '{
    "UserId": "11111111-1111-1111-1111-111111111111",
    "UserEmail": "marco@teste.com",
    "Email": "marco@teste.com",
    "CreatedAt": "2026-01-01T00:00:00Z"
  }'
```

**Evento: PaymentProcessed — Aprovado (e-mail de confirmação)**

```bash
aws --endpoint-url http://localhost:4566 --region us-east-1 \
  sqs send-message \
  --queue-url http://localhost:4566/000000000000/payment-processed-queue \
  --message-body '{
    "PaymentId": "22222222-2222-2222-2222-222222222222",
    "UserId": "11111111-1111-1111-1111-111111111111",
    "IsSuccessful": true,
    "ProcessedAt": "2026-01-01T00:00:00Z"
  }'
```

**Evento: PaymentProcessed — Recusado (não deve gerar notificação)**

```bash
aws --endpoint-url http://localhost:4566 --region us-east-1 \
  sqs send-message \
  --queue-url http://localhost:4566/000000000000/payment-processed-queue \
  --message-body '{
    "PaymentId": "33333333-3333-3333-3333-333333333333",
    "UserId": "11111111-1111-1111-1111-111111111111",
    "IsSuccessful": false,
    "ProcessedAt": "2026-01-01T00:00:00Z"
  }'
```

---

### Opção B — Fluxo completo (RabbitMQ → Orchestrator → SQS → Lambda)

Publica nas exchanges que o Orchestrator escuta.

**UserCreated:**

```bash
curl -s -u admin:admin123 \
  -X POST http://localhost:15672/api/exchanges/%2F/Contracts.IntegrationEvents%3AUserCreatedEventV1/publish \
  -H "Content-Type: application/json" \
  -d '{
    "properties": {},
    "routing_key": "",
    "payload": "{\"UserId\":\"11111111-1111-1111-1111-111111111111\",\"Email\":\"marco@teste.com\",\"CreatedAt\":\"2026-01-01T00:00:00Z\"}",
    "payload_encoding": "string"
  }'
```

**PaymentProcessed:**

```bash
curl -s -u admin:admin123 \
  -X POST http://localhost:15672/api/exchanges/%2F/fcg.payments/publish \
  -H "Content-Type: application/json" \
  -d '{
    "properties": {},
    "routing_key": "v1.payment-processed",
    "payload": "{\"PaymentId\":\"22222222-2222-2222-2222-222222222222\",\"UserId\":\"11111111-1111-1111-1111-111111111111\",\"IsSuccessful\":true,\"ProcessedAt\":\"2026-01-01T00:00:00Z\",\"ProductId\":\"prod-1\",\"OrderId\":\"order-1\"}",
    "payload_encoding": "string"
  }'
```

---

## 5. Verificar resultados

### Notificações salvas no MongoDB

```bash
docker exec mongodb mongosh --quiet --eval \
  "db = connect('mongodb://localhost:27017/notifications'); \
   printjson(db.notifications.find({},{_id:0}).toArray())"
```

Resultado esperado (após UserCreated + PaymentApproved):

```json
[
  { "UserId": "...", "UserEmail": "marco@teste.com", "Type": "WelcomeEmail",        "IsSent": true },
  { "UserId": "...", "UserEmail": "...",              "Type": "PurchaseConfirmation", "IsSent": true }
]
```

O evento `Declined` **não** deve gerar registro.

### Logs da Lambda (e-mail simulado)

```bash
aws --endpoint-url http://localhost:4566 --region us-east-1 \
  logs filter-log-events \
  --log-group-name /aws/lambda/notifications-lambda \
  --output text 2>/dev/null | grep -E "E-MAIL|✅|⏭️" | tail -20
```

### Logs do Orchestrator (para Opção B)

```bash
docker logs orchestrator --tail 30
```

---

## 6. Limpar o ambiente

```bash
# Para e remove todos os containers e volumes
docker compose down -v
```

---

## Fluxo resumido

```
[Opção A]  SQS direto ──────────────────────────────────┐
                                                         ▼
[Opção B]  RabbitMQ → Orchestrator → SQS → Lambda → MongoDB
```
