# Despliega (o actualiza) el pipeline de LigaStatsCloud en la cuenta de AWS activa.
# Uso, desde cualquier carpeta:
#   .\pipeline\desplegar_pipeline.ps1 -EmailAlarma tu.correo@um.es
# Se puede ejecutar las veces que haga falta: si el stack ya existe, lo actualiza.

param(
    [Parameter(Mandatory = $true)]
    [string]$EmailAlarma
)

$env:AWS_PAGER = ""
Set-Location $PSScriptRoot   # trabajamos siempre dentro de pipeline/, se llame desde donde se llame

function Comprobar($paso) {
    if ($LASTEXITCODE -ne 0) {
        Write-Host "ERROR en el paso: $paso" -ForegroundColor Red
        exit 1
    }
}

# 1. Cuenta activa y nombre del bucket de codigo (lleva el ID de cuenta para no chocar entre cuentas)
$cuenta = aws sts get-caller-identity --query Account --output text
Comprobar "leer la cuenta (credenciales caducadas?)"
$bucketCodigo = "proy-codigo-$cuenta"
Write-Host "Cuenta: $cuenta"

# 2. Empaquetar el codigo de las dos Lambdas
Compress-Archive -Path ingesta.py -DestinationPath ingesta.zip -Force
Compress-Archive -Path agregados.py -DestinationPath agregados.zip -Force

# 3. Crear el bucket de codigo si no existe y subir los zips
aws s3api head-bucket --bucket $bucketCodigo 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    aws s3 mb "s3://$bucketCodigo"
    Comprobar "crear el bucket de codigo"
}
aws s3 cp ingesta.zip "s3://$bucketCodigo/ingesta.zip"
Comprobar "subir ingesta.zip"
aws s3 cp agregados.zip "s3://$bucketCodigo/agregados.zip"
Comprobar "subir agregados.zip"

# 4. Crear o actualizar el stack con la plantilla
aws cloudformation deploy `
    --template-file proy-pipeline.yaml `
    --stack-name proy-pipeline `
    --parameter-overrides EmailAlarma=$EmailAlarma CodeBucket=$bucketCodigo `
    --no-fail-on-empty-changeset
Comprobar "desplegar el stack proy-pipeline"

# 5. Forzar el codigo nuevo en las Lambdas. Si solo cambia el contenido del zip
#    (mismo nombre de fichero), CloudFormation no lo detecta y no las actualiza.
aws lambda update-function-code --function-name proy-ingesta --s3-bucket $bucketCodigo --s3-key ingesta.zip | Out-Null
Comprobar "actualizar el codigo de proy-ingesta"
aws lambda update-function-code --function-name proy-agregados --s3-bucket $bucketCodigo --s3-key agregados.zip | Out-Null
Comprobar "actualizar el codigo de proy-agregados"

# 6. Reactivar la conexion del Stream si se ha desactivado (pasa al caducar la sesion del Learner Lab)
$uuid = aws lambda list-event-source-mappings --function-name proy-agregados --query "EventSourceMappings[0].UUID" --output text
$estado = aws lambda list-event-source-mappings --function-name proy-agregados --query "EventSourceMappings[0].State" --output text
Write-Host "Conexion Stream -> proy-agregados: $estado"
if ($estado -eq "Disabled") {
    aws lambda update-event-source-mapping --uuid $uuid --enabled | Out-Null
    Comprobar "reactivar la conexion del Stream"
    Write-Host "Conexion reactivada."
}

# 7. Resultado
aws cloudformation describe-stacks --stack-name proy-pipeline --query "Stacks[0].Outputs[].[OutputKey,OutputValue]" --output table
Write-Host ""
Write-Host "Listo. Si es el primer despliegue en esta cuenta, confirma la suscripcion desde el correo $EmailAlarma." -ForegroundColor Green
