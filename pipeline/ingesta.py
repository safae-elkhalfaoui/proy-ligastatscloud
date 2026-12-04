import csv
import io
import boto3
from datetime import datetime

s3 = boto3.client("s3")                                                     # cliente para leer archivos de S3
dynamodb = boto3.resource("dynamodb")                                       # cliente "modo tabla" para DynamoDB

tabla_partidos = dynamodb.Table("proy-partidos")


def lambda_handler(event, context):
    registro = event["Records"][0]
    bucket = registro["s3"]["bucket"]["name"]
    key = registro["s3"]["object"]["key"]

    respuesta = s3.get_object(Bucket=bucket, Key=key)
    contenido_texto = respuesta["Body"].read().decode("utf-8-sig")          # utf-8-sig, igual que en leer_csv.py
    lector = csv.DictReader(io.StringIO(contenido_texto))

    for fila in lector:
        fecha_real = datetime.strptime(fila["Date"], "%d/%m/%Y")
        mes = fecha_real.strftime("%Y-%m")
        clave_orden = f"{fecha_real:%Y-%m-%d}#{fila['HomeTeam']}#{fila['AwayTeam']}"

        tabla_partidos.put_item(Item={                                      # guarda o sustituye el partido, sin comprobar nada antes:
            "mes": mes,                                                     # DynamoDB Streams se encarga de avisar a la Lambda de agregados
            "clave": clave_orden,                                           # con el valor anterior y el nuevo, para que decida qué hacer
            "goles_local": int(fila["FTHG"]),
            "goles_visitante": int(fila["FTAG"]),
        })

    return {"statusCode": 200}
