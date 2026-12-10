#!/bin/bash
# Despliega (o actualiza) el pipeline de LigaStatsCloud en la cuenta AWS activa:
#   1) empaqueta el codigo de las dos Lambdas
#   2) crea el bucket de codigo proy-codigo-<cuenta> si no existe y sube los zips
#   3) crea o actualiza la pila CloudFormation proy-pipeline
#   4) fuerza el codigo nuevo en las Lambdas
#   5) reactiva la conexion del Stream si se ha desactivado (pasa al caducar la sesion del lab)
# No depende de proy-red: el pipeline es serverless y no va dentro de la VPC.
# Uso, desde la raiz del repositorio en AWS CloudShell (us-east-1):
#   bash pipeline/desplegar_pipeline.sh tu.correo@um.es
set -euo pipefail
cd "$(dirname "$0")"

if [ $# -ne 1 ]; then
  echo "Uso: bash pipeline/desplegar_pipeline.sh <email-de-la-alarma>"
  exit 1
fi

EMAIL=$1
REGION=us-east-1
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
CODE_BUCKET=proy-codigo-$ACCOUNT
echo "Cuenta: $ACCOUNT  Email alarma: $EMAIL"

echo "== 1. Empaquetar el codigo de las Lambdas"
rm -f ingesta.zip agregados.zip
zip -j -q ingesta.zip ingesta.py
zip -j -q agregados.zip agregados.py

echo "== 2. Bucket de codigo $CODE_BUCKET"
aws s3api head-bucket --bucket $CODE_BUCKET >/dev/null 2>&1 \
  || aws s3 mb s3://$CODE_BUCKET --region $REGION
aws s3 cp ingesta.zip s3://$CODE_BUCKET/ingesta.zip
aws s3 cp agregados.zip s3://$CODE_BUCKET/agregados.zip

echo "== 3. Pila proy-pipeline"
aws cloudformation deploy --region $REGION \
  --template-file proy-pipeline.yaml \
  --stack-name proy-pipeline \
  --parameter-overrides EmailAlarma=$EMAIL CodeBucket=$CODE_BUCKET \
  --no-fail-on-empty-changeset

echo "== 4. Codigo nuevo en las Lambdas"
# si solo cambia el contenido del zip (mismo nombre), CloudFormation no lo detecta
for FUNCION in ingesta agregados; do
  aws lambda update-function-code --region $REGION --function-name proy-$FUNCION \
    --s3-bucket $CODE_BUCKET --s3-key $FUNCION.zip >/dev/null
  aws lambda wait function-updated --region $REGION --function-name proy-$FUNCION
done

echo "== 5. Conexion Stream -> proy-agregados"
UUID=$(aws lambda list-event-source-mappings --region $REGION --function-name proy-agregados \
  --query "EventSourceMappings[0].UUID" --output text)
ESTADO=$(aws lambda list-event-source-mappings --region $REGION --function-name proy-agregados \
  --query "EventSourceMappings[0].State" --output text)
echo "Estado: $ESTADO"
if [ "$ESTADO" = "Disabled" ]; then
  aws lambda update-event-source-mapping --region $REGION --uuid $UUID --enabled >/dev/null
  # lo que se escribe en la tabla mientras la conexion vuelve a arrancar se pierde, asi que esperamos
  echo "Conexion reactivada. Esperando 90 s a que vuelva a leer el Stream..."
  sleep 90
fi

echo "== 6. Salidas"
aws cloudformation describe-stacks --region $REGION --stack-name proy-pipeline \
  --query "Stacks[0].Outputs[].[OutputKey,OutputValue]" --output table
echo
echo "Listo. Si es el primer despliegue en esta cuenta, confirma la suscripcion desde el correo $EMAIL."
