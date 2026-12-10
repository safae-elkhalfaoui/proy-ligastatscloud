import os
import boto3
from boto3.dynamodb.types import TypeDeserializer                           # convierte el formato "crudo" de Streams (con {"N": "2"}) a tipos normales de Python

dynamodb = boto3.resource("dynamodb")
sns = boto3.client("sns")
deserializador = TypeDeserializer()

tabla_agregados = dynamodb.Table("proy-agregados")
tabla_partidos = dynamodb.Table("proy-partidos")
TOPIC_ARN = os.environ["TOPIC_ARN"]                                          # ARN del tema SNS, configurado como variable de entorno (pendiente con Dani)


def deserializar(imagen_dynamodb):                                          # convierte {"mes": {"S": "2023-09"}, ...} a {"mes": "2023-09", ...}
    return {clave: deserializador.deserialize(valor) for clave, valor in imagen_dynamodb.items()}


def mes_anterior(mes):
    anio, numero_mes = mes.split("-")
    anio, numero_mes = int(anio), int(numero_mes)
    if numero_mes == 1:
        return f"{anio - 1}-12"
    return f"{anio}-{numero_mes - 1:02d}"


def mes_siguiente(mes):                                                     # el inverso de mes_anterior: hace falta para propagar el goalsdiff
    anio, numero_mes = mes.split("-")
    anio, numero_mes = int(anio), int(numero_mes)
    if numero_mes == 12:
        return f"{anio + 1}-01"
    return f"{anio}-{numero_mes + 1:02d}"


def recalcular_mes(mes):                                                    # recorre TODOS los partidos de ese mes ya guardados en DynamoDB
    respuesta = tabla_partidos.query(
        KeyConditionExpression=boto3.dynamodb.conditions.Key("mes").eq(mes)
    )
    partidos = respuesta["Items"]

    total_partidos = len(partidos)
    if total_partidos == 0:                                                 # mes sin partidos todavía (p.ej. el siguiente aún no se ha cargado): no escribimos nada
        return

    suma_goles = sum(int(p["goles_local"]) + int(p["goles_visitante"]) for p in partidos)
    victorias_locales = sum(1 for p in partidos if int(p["goles_local"]) > int(p["goles_visitante"]))
    maximo = max((int(p["goles_local"]) + int(p["goles_visitante"]) for p in partidos), default=0)

    anterior = mes_anterior(mes)
    item_anterior = tabla_agregados.get_item(Key={"mes": anterior}, ConsistentRead=True).get("Item")  # lectura fuertemente consistente: si el mes anterior se acaba de recalcular en esta misma ejecución, no nos vale un dato "casi al día"
    goalsdiff = None if item_anterior is None else maximo - int(item_anterior["maximo"])

    item_nuevo = {
        "mes": mes,
        "partidos": total_partidos,
        "suma_goles": suma_goles,
        "victorias_locales": victorias_locales,
        "maximo": maximo,
    }
    if goalsdiff is not None:
        item_nuevo["goalsdiff"] = goalsdiff

    tabla_agregados.put_item(Item=item_nuevo)


def lambda_handler(event, context):
    meses_tocados = set()                                                   # qué meses hay que recalcular al final del lote de eventos

    for registro in event["Records"]:                                       # el Stream puede traer varios cambios a la vez, en un lote
        if registro["eventName"] not in ("INSERT", "MODIFY"):               # un REMOVE no nos interesa en este proyecto
            continue

        nuevo = deserializar(registro["dynamodb"]["NewImage"])              # el partido tal como quedó después del cambio
        viejo = deserializar(registro["dynamodb"]["OldImage"]) if "OldImage" in registro["dynamodb"] else None

        es_nuevo_o_cambiado = (
            viejo is None                                                   # INSERT: no había nada antes, es nuevo
            or viejo["goles_local"] != nuevo["goles_local"]
            or viejo["goles_visitante"] != nuevo["goles_visitante"]
        )

        total_goles = nuevo["goles_local"] + nuevo["goles_visitante"]
        if es_nuevo_o_cambiado and total_goles >= 6:                        # misma regla de alarma que en local
            sns.publish(
                TopicArn=TOPIC_ARN,
                Subject="Alarma LigaStatsCloud: partido con 6+ goles",
                Message=f"{nuevo['clave']}: {nuevo['goles_local']} - {nuevo['goles_visitante']}",
            )

        meses_tocados.add(nuevo["mes"])

    meses_a_recalcular = set(meses_tocados)
    for mes in meses_tocados:                                               # si un mes cambia su máximo, el goalsdiff del mes siguiente también puede cambiar
        meses_a_recalcular.add(mes_siguiente(mes))

    for mes in sorted(meses_a_recalcular):                                  # orden cronológico para que cada mes vea el anterior ya actualizado
        recalcular_mes(mes)

    return {"statusCode": 200, "meses_actualizados": list(meses_tocados)}
