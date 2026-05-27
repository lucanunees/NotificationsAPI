#!/usr/bin/env bash
# infra/localstack-setup.sh
# Cria as filas SQS, deploya a Lambda e conecta os dois no LocalStack.
#
# Pré-requisitos:
#   1. Imagem Lambda buildada:  bash build-lambda.sh
#   2. LocalStack + MongoDB rodando:
#      docker compose -f docker-compose.localstack.yml --env-file .env.localstack up -d
#   3. AWS CLI instalado
#
# Uso:
#   bash infra/localstack-setup.sh

set -euo pipefail

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

ENDPOINT="http://localhost:4566"
ACCOUNT_ID="000000000000"
LAMBDA_IMAGE="notifications-lambda:latest"
LAMBDA_NAME="notifications-processor"
QUEUE_USER_CREATED="notifications-user-created"
QUEUE_PAYMENT_PROCESSED="notifications-payment-processed"
# MongoDB acessível de dentro do container Lambda (mesma rede Docker)
MONGO_CONN="mongodb://mongodb:27017"
MONGO_DB="notifications"

AWS="aws --endpoint-url $ENDPOINT --region us-east-1"

echo "════════════════════════════════════════"
echo "🚀 Configurando LocalStack"
echo "════════════════════════════════════════"

# 1. Aguarda LocalStack
echo "⏳ Aguardando LocalStack..."
until curl -sf "$ENDPOINT/_localstack/health" | grep -q '"sqs"'; do
  sleep 2; printf "."
done
echo " ✅ LocalStack pronto"

# 2. Cria filas SQS
echo ""
echo "📬 Criando filas SQS..."
$AWS sqs create-queue --queue-name "$QUEUE_USER_CREATED" \
  --attributes '{"VisibilityTimeout":"30"}' --output json > /dev/null
echo "   ✅ $QUEUE_USER_CREATED"

$AWS sqs create-queue --queue-name "$QUEUE_PAYMENT_PROCESSED" \
  --attributes '{"VisibilityTimeout":"30"}' --output json > /dev/null
echo "   ✅ $QUEUE_PAYMENT_PROCESSED"

# 3. Cria função Lambda (container image)
echo ""
echo "⚡ Criando função Lambda '$LAMBDA_NAME'..."
$AWS lambda create-function \
  --function-name "$LAMBDA_NAME" \
  --package-type Image \
  --code "ImageUri=$LAMBDA_IMAGE" \
  --role "arn:aws:iam::$ACCOUNT_ID:role/lambda-role" \
  --environment "Variables={MONGO_CONNECTION_STRING=$MONGO_CONN,MONGO_DB=$MONGO_DB}" \
  --timeout 30 \
  --memory-size 256 \
  --output json > /dev/null
echo "   ✅ Lambda criada"

# Aguarda Lambda ficar ativa
echo "   ⏳ Aguardando Lambda ficar ativa..."
until $AWS lambda get-function --function-name "$LAMBDA_NAME" \
    --output json 2>/dev/null | python3 -c \
    "import sys,json; d=json.load(sys.stdin); exit(0 if d['Configuration']['State']=='Active' else 1)" 2>/dev/null; do
  sleep 3; printf "."
done
echo " ✅ Lambda ativa"

# 4. Event source mappings: SQS → Lambda
echo ""
echo "🔗 Criando event source mappings..."
USER_ARN="arn:aws:sqs:us-east-1:$ACCOUNT_ID:$QUEUE_USER_CREATED"
PAYMENT_ARN="arn:aws:sqs:us-east-1:$ACCOUNT_ID:$QUEUE_PAYMENT_PROCESSED"

$AWS lambda create-event-source-mapping \
  --function-name "$LAMBDA_NAME" \
  --event-source-arn "$USER_ARN" \
  --batch-size 1 --enabled --output json > /dev/null
echo "   ✅ $QUEUE_USER_CREATED → $LAMBDA_NAME"

$AWS lambda create-event-source-mapping \
  --function-name "$LAMBDA_NAME" \
  --event-source-arn "$PAYMENT_ARN" \
  --batch-size 1 --enabled --output json > /dev/null
echo "   ✅ $QUEUE_PAYMENT_PROCESSED → $LAMBDA_NAME"

echo ""
echo "════════════════════════════════════════"
echo "✅ Pronto! Para testar, envie uma mensagem:"
echo ""
echo "# Evento UserCreated:"
echo "aws --endpoint-url $ENDPOINT sqs send-message \\"
echo "  --queue-url $ENDPOINT/$ACCOUNT_ID/$QUEUE_USER_CREATED \\"
echo "  --message-body '{\"UserId\":\"<guid>\",\"UserName\":\"Teste\",\"UserEmail\":\"teste@email.com\",\"CreatedAt\":\"2026-01-01T00:00:00Z\"}'"
echo ""
echo "# Evento PaymentProcessed (Approved):"
echo "aws --endpoint-url $ENDPOINT sqs send-message \\"
echo "  --queue-url $ENDPOINT/$ACCOUNT_ID/$QUEUE_PAYMENT_PROCESSED \\"
echo "  --message-body '{\"PaymentId\":\"<guid>\",\"UserId\":\"<guid>\",\"UserEmail\":\"teste@email.com\",\"Amount\":99.90,\"Status\":\"Approved\",\"ProcessedAt\":\"2026-01-01T00:00:00Z\"}'"
echo "════════════════════════════════════════"
