# 🔔 NotificationsLambda — FIAP Cloud Games (FCG)

Serviço de notificações do **FIAP Cloud Games (FCG)** implementado como **AWS Lambda**. Processa eventos de outros microsserviços via **SQS**, simula o envio de e-mails e persiste os registros no **MongoDB**.

---

## 📌 O que faz

| Evento (fila SQS) | Ação |
|---|---|
| `notifications-user-created` | Simula e-mail de boas-vindas + salva no MongoDB |
| `notifications-payment-processed` | Se `Approved`: simula e-mail de confirmação + salva. Se `Declined`: ignora. |

---

## 🏗️ Estrutura

Projeto único, sem camadas de abstração desnecessárias.

```
src/NotificationsLambda/
├── Function.cs                  ← entry point: recebe SQSEvent e roteia por nome de fila
├── NotificationsLambda.csproj
├── Models/
│   ├── UserCreatedEvent.cs      ← DTO do evento
│   └── PaymentProcessedEvent.cs
├── Handlers/
│   ├── UserCreatedHandler.cs    ← simula e-mail + salva no MongoDB
│   └── PaymentProcessedHandler.cs
└── Persistence/
    └── NotificationRepository.cs ← InsertOne direto no MongoDB
```

---

## 🛠️ Tecnologias

| Tecnologia | Finalidade |
|---|---|
| .NET 8 | Runtime |
| AWS Lambda (.NET) | Execução serverless |
| Amazon SQS | Trigger da Lambda |
| MongoDB Driver 2.x | Persistência das notificações |
| LocalStack | Emulação local da AWS para desenvolvimento |
| Docker | Build da imagem Lambda |

---

## ⚙️ Variáveis de Ambiente

| Variável | Descrição | Padrão |
|---|---|---|
| `MONGO_CONNECTION_STRING` | String de conexão do MongoDB | `mongodb://localhost:27017` |
| `MONGO_DB` | Nome do banco de dados | `notifications` |

---

## 🚀 Como rodar localmente (LocalStack)

### Pré-requisitos

- Docker rodando
- AWS CLI instalado
- Token do LocalStack Hobby

### Passo 1 — Criar arquivo de ambiente

```bash
echo "LOCALSTACK_AUTH_TOKEN=<seu_token>" > .env.localstack
```

### Passo 2 — Build da imagem Lambda

```bash
bash build-lambda.sh
```

### Passo 3 — Subir LocalStack + MongoDB

```bash
docker compose -f docker-compose.localstack.yml --env-file .env.localstack up -d
```

### Passo 4 — Criar filas SQS e deployar a Lambda

```bash
bash infra/localstack-setup.sh
```

### Passo 5 — Enviar eventos de teste

**UserCreated:**
```bash
aws --endpoint-url http://localhost:4566 sqs send-message \
  --queue-url http://localhost:4566/000000000000/notifications-user-created \
  --message-body '{
    "UserId": "11111111-1111-1111-1111-111111111111",
    "UserName": "Marco Teste",
    "UserEmail": "marco@teste.com",
    "CreatedAt": "2026-01-01T00:00:00Z"
  }'
```

**PaymentProcessed (Approved):**
```bash
aws --endpoint-url http://localhost:4566 sqs send-message \
  --queue-url http://localhost:4566/000000000000/notifications-payment-processed \
  --message-body '{
    "PaymentId": "22222222-2222-2222-2222-222222222222",
    "UserId": "11111111-1111-1111-1111-111111111111",
    "UserEmail": "marco@teste.com",
    "Amount": 299.90,
    "Status": "Approved",
    "ProcessedAt": "2026-01-01T00:00:00Z"
  }'
```

### Passo 6 — Verificar logs da Lambda

```bash
aws --endpoint-url http://localhost:4566 logs filter-log-events \
  --log-group-name /aws/lambda/notifications-processor
```

### Passo 7 — Verificar registros no MongoDB

```bash
docker exec mongodb mongosh --quiet --eval \
  "db = connect('mongodb://localhost:27017/notifications'); printjson(db.notifications.find().toArray())"
```

---

## ☁️ Deploy na AWS (produção)

### 1. Build e push da imagem para o ECR

```bash
# Autenticar no ECR
aws ecr get-login-password --region us-east-1 | \
  docker login --username AWS --password-stdin <account>.dkr.ecr.us-east-1.amazonaws.com

# Build e push
IMAGE_NAME=<account>.dkr.ecr.us-east-1.amazonaws.com/notifications-lambda:latest \
  bash build-lambda.sh --push
```

### 2. Criar/atualizar a função Lambda

```bash
aws lambda create-function \
  --function-name notifications-processor \
  --package-type Image \
  --code ImageUri=<account>.dkr.ecr.us-east-1.amazonaws.com/notifications-lambda:latest \
  --role arn:aws:iam::<account>:role/lambda-role \
  --environment "Variables={MONGO_CONNECTION_STRING=<conn>,MONGO_DB=notifications}" \
  --timeout 30 \
  --memory-size 256
```

---

## 🔄 Fluxo de processamento

```
Outros serviços (UsersAPI, PaymentsAPI)
          │  publica evento JSON
          ▼
    Amazon SQS (fila)
          │  trigger automático
          ▼
  NotificationsLambda (Function.cs)
          │  roteia por nome de fila
          ├─ UserCreatedHandler
          │    ├─ 📧 Simula e-mail de boas-vindas (console log)
          │    └─ 💾 Salva no MongoDB
          └─ PaymentProcessedHandler
               ├─ Se Approved:
               │    ├─ 📧 Simula e-mail de confirmação (console log)
               │    └─ 💾 Salva no MongoDB
               └─ Se Declined: ignora silenciosamente
```
