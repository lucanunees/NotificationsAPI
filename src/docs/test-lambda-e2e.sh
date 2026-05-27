#!/bin/bash
#═══════════════════════════════════════════════════════════════
# ⚡ Teste E2E - Serverless Lambda + LocalStack
# SQS → Lambda → MongoDB
#
# Pré-requisitos:
#   1. docker compose -f docker-compose.localstack.yml --env-file .env.localstack up -d
#   2. bash infra/localstack-setup.sh  (ou ZIP deploy manual)
#   3. AWS CLI instalado (aws --version)
#
# Uso:
#   bash src/docs/test-lambda-e2e.sh
#═══════════════════════════════════════════════════════════════

set -euo pipefail

# ─── Config ──────────────────────────────────────────────────────
ENDPOINT="http://localhost:4566"
ACCOUNT_ID="000000000000"
LAMBDA_NAME="notifications-processor"
QUEUE_USER="notifications-user-created"
QUEUE_PAYMENT="notifications-payment-processed"
MONGO_CONTAINER="mongodb"
MONGO_DB="notifications"

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

AWS="aws --endpoint-url $ENDPOINT --region us-east-1"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

PASSED=0
FAILED=0

pass() { echo -e "  ${GREEN}✅ $1${NC}"; PASSED=$((PASSED + 1)); }
fail() { echo -e "  ${RED}❌ $1${NC}"; FAILED=$((FAILED + 1)); }
info() { echo -e "  ${CYAN}ℹ️  $1${NC}"; }
step() { echo -e "\n${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"; echo -e "${YELLOW}  $1${NC}"; echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"; }

echo ""
echo "═══════════════════════════════════════════════════════════════"
echo "  ⚡ TESTE E2E — SERVERLESS LAMBDA + LOCALSTACK"
echo "  SQS → Lambda (.NET 8) → MongoDB"
echo "═══════════════════════════════════════════════════════════════"

# ─── PASSO 1: Verificar pré-requisitos ───────────────────────────
step "PASSO 1: 🔍 Verificar pré-requisitos"

# AWS CLI
if command -v aws &>/dev/null; then
  AWS_VER=$(aws --version 2>&1 | awk '{print $1}')
  pass "AWS CLI instalado (${AWS_VER})"
else
  fail "AWS CLI não encontrado — instale com: brew install awscli"
  exit 1
fi

# LocalStack
LS_HEALTH=$(curl -sf "$ENDPOINT/_localstack/health" 2>/dev/null || echo "")
if echo "$LS_HEALTH" | grep -q '"sqs"'; then
  pass "LocalStack rodando e SQS habilitado"
else
  fail "LocalStack não acessível em $ENDPOINT"
  info "Suba com: docker compose -f docker-compose.localstack.yml --env-file .env.localstack up -d"
  exit 1
fi

# MongoDB
if docker ps --format '{{.Names}}' | grep -q "^${MONGO_CONTAINER}$"; then
  pass "MongoDB container '${MONGO_CONTAINER}' rodando"
else
  fail "MongoDB container '${MONGO_CONTAINER}' não encontrado"
  exit 1
fi

# ─── PASSO 2: Verificar Lambda ───────────────────────────────────
step "PASSO 2: ⚡ Verificar função Lambda"

LAMBDA_STATE=$($AWS lambda get-function --function-name "$LAMBDA_NAME" --query 'Configuration.State' --output text 2>/dev/null || echo "NOT_FOUND")

if [ "$LAMBDA_STATE" = "Active" ]; then
  pass "Lambda '${LAMBDA_NAME}' está ativa"
else
  fail "Lambda '${LAMBDA_NAME}' não está ativa (State: ${LAMBDA_STATE})"
  info "Execute: bash infra/localstack-setup.sh"
  exit 1
fi

# Verificar event source mappings
ESM_COUNT=$($AWS lambda list-event-source-mappings --function-name "$LAMBDA_NAME" --query 'length(EventSourceMappings)' --output text 2>/dev/null || echo "0")
if [ "$ESM_COUNT" -ge 2 ] 2>/dev/null; then
  pass "Event source mappings configurados (${ESM_COUNT})"
else
  fail "Event source mappings insuficientes (${ESM_COUNT})"
fi

# ─── PASSO 3: Verificar filas SQS ───────────────────────────────
step "PASSO 3: 📬 Verificar filas SQS"

for QUEUE in "$QUEUE_USER" "$QUEUE_PAYMENT"; do
  QUEUE_URL=$($AWS sqs get-queue-url --queue-name "$QUEUE" --query 'QueueUrl' --output text 2>/dev/null || echo "")
  if [ -n "$QUEUE_URL" ]; then
    pass "Fila '${QUEUE}' existe"
  else
    fail "Fila '${QUEUE}' não encontrada"
  fi
done

# ─── PASSO 4: Limpar MongoDB (estado inicial) ───────────────────
step "PASSO 4: 🧹 Limpar dados anteriores no MongoDB"

docker exec "$MONGO_CONTAINER" mongosh --quiet --eval \
  "db = connect('mongodb://localhost:27017/${MONGO_DB}'); \
   var deleted = db.notifications.deleteMany({}); \
   print('Documentos removidos: ' + deleted.deletedCount);" 2>/dev/null

COUNT_BEFORE=$(docker exec "$MONGO_CONTAINER" mongosh --quiet --eval \
  "db = connect('mongodb://localhost:27017/${MONGO_DB}'); \
   print(db.notifications.countDocuments({}));" 2>/dev/null)

if [ "$COUNT_BEFORE" = "0" ]; then
  pass "MongoDB limpo (0 documentos)"
else
  fail "MongoDB ainda tem ${COUNT_BEFORE} documentos"
fi

# ─── PASSO 5: Enviar evento UserCreated ──────────────────────────
step "PASSO 5: 👤 Enviar evento UserCreated → SQS"

USER_PAYLOAD='{"UserId":"11111111-1111-1111-1111-111111111111","UserName":"Marco Teste","UserEmail":"marco@teste.com","CreatedAt":"2026-05-26T00:00:00Z"}'

USER_MSG=$($AWS sqs send-message \
  --queue-url "$ENDPOINT/$ACCOUNT_ID/$QUEUE_USER" \
  --message-body "$USER_PAYLOAD" \
  --output json 2>&1)

if echo "$USER_MSG" | grep -q "MessageId"; then
  USER_MSG_ID=$(echo "$USER_MSG" | python3 -c "import sys,json; print(json.load(sys.stdin)['MessageId'])" 2>/dev/null)
  pass "Evento UserCreated enviado (MessageId: ${USER_MSG_ID:0:20}...)"
else
  fail "Falha ao enviar evento UserCreated"
  echo -e "  📦 $USER_MSG"
fi

# ─── PASSO 6: Enviar evento PaymentProcessed (Approved) ─────────
step "PASSO 6: 💳 Enviar evento PaymentProcessed (Approved) → SQS"

PAYMENT_PAYLOAD='{"PaymentId":"22222222-2222-2222-2222-222222222222","UserId":"11111111-1111-1111-1111-111111111111","UserEmail":"marco@teste.com","Amount":99.90,"Status":"Approved","ProcessedAt":"2026-05-26T00:00:00Z"}'

PAYMENT_MSG=$($AWS sqs send-message \
  --queue-url "$ENDPOINT/$ACCOUNT_ID/$QUEUE_PAYMENT" \
  --message-body "$PAYMENT_PAYLOAD" \
  --output json 2>&1)

if echo "$PAYMENT_MSG" | grep -q "MessageId"; then
  PAY_MSG_ID=$(echo "$PAYMENT_MSG" | python3 -c "import sys,json; print(json.load(sys.stdin)['MessageId'])" 2>/dev/null)
  pass "Evento PaymentProcessed (Approved) enviado (MessageId: ${PAY_MSG_ID:0:20}...)"
else
  fail "Falha ao enviar evento PaymentProcessed"
fi

# ─── PASSO 7: Enviar evento PaymentProcessed (Declined) ─────────
step "PASSO 7: 🚫 Enviar evento PaymentProcessed (Declined) → SQS"

DECLINED_PAYLOAD='{"PaymentId":"33333333-3333-3333-3333-333333333333","UserId":"11111111-1111-1111-1111-111111111111","IsSuccessful":false,"ProcessedAt":"2026-05-26T00:00:00Z"}'

DECLINED_MSG=$($AWS sqs send-message \
  --queue-url "$ENDPOINT/$ACCOUNT_ID/$QUEUE_PAYMENT" \
  --message-body "$DECLINED_PAYLOAD" \
  --output json 2>&1)

if echo "$DECLINED_MSG" | grep -q "MessageId"; then
  pass "Evento PaymentProcessed (Declined) enviado"
  info "⚠️  Este NÃO deve gerar notificação no MongoDB"
else
  fail "Falha ao enviar evento Declined"
fi

# ─── PASSO 8: Aguardar processamento ────────────────────────────
step "PASSO 8: ⏳ Aguardando Lambda processar eventos (cold start ~30s)"

WAIT_SECS=35
echo -ne "  "
for i in $(seq 1 $WAIT_SECS); do
  echo -ne "▓"
  sleep 1
done
echo ""
pass "Tempo de processamento concluído (${WAIT_SECS}s)"

# ─── PASSO 9: Verificar filas consumidas ─────────────────────────
step "PASSO 9: 📊 Verificar consumo das filas SQS"

for QUEUE in "$QUEUE_USER" "$QUEUE_PAYMENT"; do
  MSGS=$($AWS sqs get-queue-attributes \
    --queue-url "$ENDPOINT/$ACCOUNT_ID/$QUEUE" \
    --attribute-names ApproximateNumberOfMessages \
    --query 'Attributes.ApproximateNumberOfMessages' \
    --output text 2>/dev/null || echo "?")

  if [ "$MSGS" = "0" ]; then
    pass "Fila '${QUEUE}': 0 mensagens pendentes (todas consumidas)"
  else
    fail "Fila '${QUEUE}': ${MSGS} mensagens ainda pendentes"
  fi
done

# ─── PASSO 10: Verificar notificações no MongoDB ────────────────
step "PASSO 10: 🗄️  Verificar notificações no MongoDB"

MONGO_RESULT=$(docker exec "$MONGO_CONTAINER" mongosh --quiet --eval \
  "db = connect('mongodb://localhost:27017/${MONGO_DB}'); \
   printjson(db.notifications.find({},{_id:0}).sort({CreatedAt:1}).toArray());" 2>/dev/null)

TOTAL_DOCS=$(docker exec "$MONGO_CONTAINER" mongosh --quiet --eval \
  "db = connect('mongodb://localhost:27017/${MONGO_DB}'); \
   print(db.notifications.countDocuments({}));" 2>/dev/null)

WELCOME_COUNT=$(docker exec "$MONGO_CONTAINER" mongosh --quiet --eval \
  "db = connect('mongodb://localhost:27017/${MONGO_DB}'); \
   print(db.notifications.countDocuments({Type:'WelcomeEmail'}));" 2>/dev/null)

PURCHASE_COUNT=$(docker exec "$MONGO_CONTAINER" mongosh --quiet --eval \
  "db = connect('mongodb://localhost:27017/${MONGO_DB}'); \
   print(db.notifications.countDocuments({Type:'PurchaseConfirmation'}));" 2>/dev/null)

echo ""
info "Documentos no MongoDB:"
echo "$MONGO_RESULT" | sed 's/^/    /'
echo ""

# Verificar WelcomeEmail
if [ "$WELCOME_COUNT" -ge 1 ] 2>/dev/null; then
  pass "WelcomeEmail criado (${WELCOME_COUNT} doc(s)) — UserCreated processado"
else
  fail "WelcomeEmail NÃO encontrado — Lambda não processou UserCreated"
fi

# Verificar PurchaseConfirmation
if [ "$PURCHASE_COUNT" -ge 1 ] 2>/dev/null; then
  pass "PurchaseConfirmation criado (${PURCHASE_COUNT} doc(s)) — PaymentApproved processado"
else
  fail "PurchaseConfirmation NÃO encontrado — Lambda não processou PaymentApproved"
fi

# Verificar que Declined NÃO gerou registro
if [ "$TOTAL_DOCS" = "2" ]; then
  pass "Total de documentos: ${TOTAL_DOCS} (Declined NÃO gerou registro ✓)"
elif [ "$TOTAL_DOCS" -gt 2 ] 2>/dev/null; then
  fail "Total de documentos: ${TOTAL_DOCS} — esperado 2 (Declined pode ter gerado registro)"
else
  fail "Total de documentos: ${TOTAL_DOCS} — esperado 2"
fi

# ─── PASSO 11: Testar invocação direta da Lambda ────────────────
step "PASSO 11: 🔧 Testar invocação direta da Lambda"

echo '{"Records":[{"body":"{\"UserId\":\"44444444-4444-4444-4444-444444444444\",\"UserName\":\"Teste Direto\",\"UserEmail\":\"direto@teste.com\",\"CreatedAt\":\"2026-05-26T12:00:00Z\"}","eventSourceARN":"arn:aws:sqs:us-east-1:000000000000:notifications-user-created"}]}' > /tmp/lambda-test-payload.json

INVOKE_RESULT=$($AWS lambda invoke \
  --function-name "$LAMBDA_NAME" \
  --cli-binary-format raw-in-base64-out \
  --payload file:///tmp/lambda-test-payload.json \
  /tmp/lambda-test-output.json 2>&1)

INVOKE_STATUS=$(echo "$INVOKE_RESULT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('StatusCode',''))" 2>/dev/null || echo "")

if [ "$INVOKE_STATUS" = "200" ]; then
  pass "Invocação direta OK (StatusCode: 200)"
else
  fail "Invocação direta falhou"
  echo -e "  📦 $INVOKE_RESULT"
fi

# Verificar se o doc da invocação direta foi salvo
sleep 3
DIRECT_COUNT=$(docker exec "$MONGO_CONTAINER" mongosh --quiet --eval \
  "db = connect('mongodb://localhost:27017/${MONGO_DB}'); \
   print(db.notifications.countDocuments({UserEmail:'direto@teste.com'}));" 2>/dev/null)

if [ "$DIRECT_COUNT" -ge 1 ] 2>/dev/null; then
  pass "Documento da invocação direta salvo no MongoDB"
else
  fail "Documento da invocação direta NÃO encontrado no MongoDB"
fi

# Limpar payload temporário
rm -f /tmp/lambda-test-payload.json /tmp/lambda-test-output.json

# ─── RESULTADO FINAL ─────────────────────────────────────────────
echo ""
echo "═══════════════════════════════════════════════════════════════"
if [ "$FAILED" -eq 0 ]; then
  echo -e "  ${GREEN}✅ TODOS OS TESTES PASSARAM! (${PASSED} passed, ${FAILED} failed)${NC}"
else
  echo -e "  ${RED}⚠️  TESTES FINALIZADOS COM FALHAS (${PASSED} passed, ${FAILED} failed)${NC}"
fi
echo ""
echo -e "  ${CYAN}Resumo do fluxo testado:${NC}"
echo -e "    SQS (user-created)       → Lambda → MongoDB (WelcomeEmail)"
echo -e "    SQS (payment-approved)   → Lambda → MongoDB (PurchaseConfirmation)"
echo -e "    SQS (payment-declined)   → Lambda → MongoDB (NÃO grava ✓)"
echo -e "    Invocação direta         → Lambda → MongoDB (WelcomeEmail)"
echo "═══════════════════════════════════════════════════════════════"
echo ""
