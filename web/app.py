from flask import Flask, jsonify, request

import os

import boto3


app = Flask(__name__)

# tabla con las estadisticas de cada mes (la rellena la Lambda proy-agregados)
dynamodb = boto3.resource('dynamodb', region_name=os.environ.get('AWS_REGION', 'us-east-1'))
tabla = dynamodb.Table(os.environ.get('STATS_TABLE', 'proy-agregados'))


def leer_parametros():
    month = request.args.get('month', type=int)
    year = request.args.get('year', type=int)
    if month is None or year is None or month < 1 or month > 12:
        return None, None
    return month, year


def buscar_mes(month, year):
    # la clave de la tabla es el mes en formato "2023-09"
    respuesta = tabla.get_item(Key={'mes': '%d-%02d' % (year, month)})
    return respuesta.get('Item')


def error():
    return jsonify({'error': 'month (1-12) y year son obligatorios'}), 400


@app.route('/')
def hello():
    # lo usa el health check del balanceador
    return '<h1> LigaStatsCloud </h1>'


@app.route('/goals')
def goals():
    month, year = leer_parametros()
    if month is None:
        return error()
    mes = buscar_mes(month, year)
    if mes is None:
        return jsonify({'month': month, 'year': year, 'matches': 0, 'value': None})
    partidos = int(mes['partidos'])
    media = round(int(mes['suma_goles']) / partidos, 2)
    return jsonify({'month': month, 'year': year, 'matches': partidos, 'value': media})


@app.route('/homewins')
def homewins():
    month, year = leer_parametros()
    if month is None:
        return error()
    mes = buscar_mes(month, year)
    if mes is None:
        return jsonify({'month': month, 'year': year, 'matches': 0, 'value': None})
    partidos = int(mes['partidos'])
    porcentaje = round(100 * int(mes['victorias_locales']) / partidos, 2)
    return jsonify({'month': month, 'year': year, 'matches': partidos, 'value': porcentaje})


@app.route('/goalsdiff')
def goalsdiff():
    month, year = leer_parametros()
    if month is None:
        return error()
    mes = buscar_mes(month, year)
    if mes is None:
        return jsonify({'month': month, 'year': year, 'matches': 0, 'value': None})
    partidos = int(mes['partidos'])
    # si el mes anterior no tiene partidos, la Lambda no guarda goalsdiff
    diferencia = int(mes['goalsdiff']) if 'goalsdiff' in mes else None
    return jsonify({'month': month, 'year': year, 'matches': partidos, 'value': diferencia})


if __name__ == "__main__":

    port = int(os.environ.get('PORT', 5000))

    app.run(host='0.0.0.0', port=port)
