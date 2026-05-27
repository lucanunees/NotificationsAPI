#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────────────
# build-lambda.sh — Builda a imagem Docker da Lambda e opcionalmente faz push
#
# Uso:
#   bash build-lambda.sh              # apenas build local
#   bash build-lambda.sh --push       # build + docker push para Docker Hub
#
# Variáveis de ambiente opcionais:
#   IMAGE_NAME  — nome/tag da imagem (padrão: davidjmarinho/notifications-lambda:latest)
# ──────────────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
IMAGE_NAME="${IMAGE_NAME:-davidjmarinho/notifications-lambda:latest}"
PUSH=false

for arg in "$@"; do
  [[ "$arg" == "--push" ]] && PUSH=true
done

echo "════════════════════════════════════════════"
echo "🔨 Buildando imagem Lambda"
echo "   Imagem:  $IMAGE_NAME"
echo "   Push:    $PUSH"
echo "════════════════════════════════════════════"

cd "$SCRIPT_DIR"

docker build \
  -f Dockerfile.lambda \
  -t "$IMAGE_NAME" \
  --platform linux/amd64 \
  .

echo "✅ Imagem criada: $IMAGE_NAME"
docker images "$IMAGE_NAME" --format "   Size: {{.Size}} | Created: {{.CreatedAt}}"

if $PUSH; then
  echo ""
  echo "📤 Fazendo push para Docker Hub..."
  docker push "$IMAGE_NAME"
  echo "✅ Push concluído: $IMAGE_NAME"
fi

echo ""
echo "════════════════════════════════════════════"
echo "✅ Lambda pronta!"
echo ""
echo "Para usar no LocalStack:"
echo "  1. Suba LocalStack + MongoDB: docker compose -f docker-compose.localstack.yml --env-file .env.localstack up -d"
echo "  2. Configure Lambda: bash infra/localstack-setup.sh"
echo ""
echo "Para usar na AWS real:"
echo "  bash build-lambda.sh --push"
echo "  Atualize ImageUri no init-aws.sh ou Terraform"
echo "════════════════════════════════════════════"
