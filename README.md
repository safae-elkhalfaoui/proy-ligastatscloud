# LigaStatsCloud

Proyecto final de Infraestructuras para la Computación de Altas Prestaciones (curso 2026/2027).
Daniel Ruiz Gálvez, Joaquín Mercader Lozano y Safae El Khalfaoui.

Estadísticas mensuales de la temporada 2023-2024 de LaLiga en AWS. Se sube un CSV de partidos a S3, un pipeline con Lambda y DynamoDB calcula las estadísticas de cada mes y manda un correo si un partido tiene 6 goles o más. Las estadísticas se consultan con una API Flask en ECS, detrás de un balanceador:

```
GET http://<balanceador>/goals?month=9&year=2023
GET http://<balanceador>/homewins?month=9&year=2023
GET http://<balanceador>/goalsdiff?month=9&year=2023
```

## Despliegue

Desde AWS CloudShell (us-east-1), en la raíz del repositorio:

```
bash deploy.sh <correo-de-la-alarma>
```

`deploy.sh` crea las tres pilas en este orden:

1. `infra/proy-red.yaml`: red (VPC, subredes, grupos de seguridad y endpoint de DynamoDB).
2. `pipeline/desplegar_pipeline.sh`: pipeline y alarma (plantilla `pipeline/proy-pipeline.yaml`).
3. `web/desplegar_web.sh`: servicio web en ECS (plantilla `web/proy-web.yaml`).

La primera vez hay que confirmar la suscripción a la alarma desde el correo que manda AWS.

## Contenido

| Carpeta | Qué hay |
|---|---|
| `infra/` | Plantilla de la red |
| `pipeline/` | Lambdas `ingesta.py` y `agregados.py`, plantilla y script de despliegue |
| `web/` | API `app.py`, `Dockerfile`, `requirements.txt`, plantilla y script de despliegue |
| `datos/` | `SP1.csv` original de Football-Data y los seis CSV de prueba |

## Datos

`datos/SP1.csv` es el fichero original de Football-Data (https://www.football-data.co.uk/mmz4281/2324/SP1.csv): 380 partidos, de agosto de 2023 a mayo de 2024. Solo se usan las columnas `Date`, `HomeTeam`, `AwayTeam`, `FTHG` y `FTAG`.

Los CSV de `datos/pruebas/` se suben en orden sobre las tablas vacías: los tres primeros forman la temporada completa y los tres últimos prueban una corrección de marcador, una alarma por corrección y la vuelta a los datos reales.
