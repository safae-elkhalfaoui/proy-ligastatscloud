#!/bin/bash
# Despliegue completo de LigaStatsCloud en AWS CloudShell 
# Uso desde la raiz del repositorio:
#   bash deploy.sh tu.correo@um.es
set -euo pipefail
cd "$(dirname "$0")"

if [ $# -ne 1 ]; then
  echo "Uso: bash deploy.sh <email-de-la-alarma>"
  exit 1
fi

EMAIL=$1
REGION=us-east-1


echo "Desplegando infraestructura de red (proy-red)"

aws cloudformation deploy \
  --region $REGION \
  --template-file infra/proy-red.yaml \
  --stack-name proy-red \
  --no-fail-on-empty-changeset


echo "Desplegando pipeline de datos (Joaquín)"

bash pipeline/desplegar_pipeline.sh "$EMAIL"


echo "Desplegando capa web (Safae)"
bash web/desplegar_web.sh

