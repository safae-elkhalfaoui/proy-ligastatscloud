#!/bin/bash
# Despliega (o actualiza) el servicio web de LigaStatsCloud en la cuenta AWS activa:
#   1) crea el repositorio ECR proy-repo si no existe
#   2) construye la imagen Docker y la sube a ECR con una etiqueta nueva (Lab 4.2)
#   3) crea o actualiza la pila CloudFormation proy-web
#   4) espera a que el servicio ECS este estable y llama a las tres rutas de la API
# Necesita la pila proy-red (red) y, para tener datos, la pila proy-pipeline.
# Uso, desde la raiz del repositorio en AWS CloudShell (us-east-1):
#   bash web/desplegar_web.sh
set -euo pipefail
cd "$(dirname "$0")"

REGION=us-east-1
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REPO=proy-repo
REGISTRY=$ACCOUNT.dkr.ecr.$REGION.amazonaws.com
TAG=$(date +%Y%m%d-%H%M%S)          # etiqueta nueva en cada ejecucion, asi ECS despliega la imagen nueva
IMAGE=$REGISTRY/$REPO:$TAG
echo "Cuenta: $ACCOUNT  Imagen: $IMAGE"

echo "== 1. Repositorio ECR $REPO"
aws ecr describe-repositories --repository-names $REPO --region $REGION >/dev/null 2>&1 \
  || aws ecr create-repository --repository-name $REPO --region $REGION >/dev/null

echo "== 2. Construir y subir la imagen"
aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $REGISTRY
docker build -t proy-web .
docker tag proy-web $IMAGE
docker push $IMAGE

echo "== 3. Pila proy-web (tarda unos 5-10 minutos la primera vez)"
aws cloudformation deploy --region $REGION \
  --template-file proy-web.yaml \
  --stack-name proy-web \
  --parameter-overrides ContainerImage=$IMAGE \
  --no-fail-on-empty-changeset

DNS=$(aws cloudformation describe-stacks --region $REGION --stack-name proy-web \
  --query "Stacks[0].Outputs[?OutputKey=='LoadBalancerDNS'].OutputValue" --output text)

echo "== 4. Esperar a que el servicio este estable"
aws ecs wait services-stable --region $REGION --cluster proy-ecs-cluster --services proy-ecs-service
sleep 20   # margen para los health checks del balanceador

for ROUTE in goals homewins goalsdiff; do
  echo "GET /$ROUTE?month=9&year=2023 -> $(curl -s "http://$DNS/$ROUTE?month=9&year=2023")"
done
echo
echo "Listo. API: http://$DNS/goals?month=9&year=2023"
