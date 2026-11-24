# proy-ligastatscloud

Proyecto de ICAP 2026/27: **LigaStatsCloud**.
Entrega interna el **10/12** y fecha límite el **11/12**. Los tres entregamos el PDF en AulaVirtual.

## Qué hace el sistema

Alguien sube un CSV de partidos a AWS. El sistema guarda los partidos, calcula las estadísticas de cada mes y manda un email si un partido tiene 6 goles o más. Después, un analista pide las estadísticas de un mes con una dirección web (`/goals`, `/homewins`, `/goalsdiff` con `?month=9&year=2023`).

```
CSV ──► [Quino: S3 → Lambda → base de datos] ──► [Safae: web Flask] ──► analista
         └──────────── todo dentro de la red de Dani ──────────────┘
```

La base de datos es el punto de unión: Quino escribe en ella y Safae lee de ella.

## Quién hace qué y dónde va cada cosa

| Carpeta | Qué va dentro | Quién |
|---|---|---|
| `pipeline/` | Lambdas de ingesta y de agregados, plantilla `proy-pipeline` | 1. Quino |
| `web/` | API Flask, `Dockerfile`, `requirements.txt`, plantilla `proy-web` | 2. Safae |
| `infra/` | Plantilla `proy-red` y plantilla o script maestro que lo despliega todo | 3. Dani |
| `datos/` | `SP1.csv` y los CSV partidos para las pruebas | todos |
| `memoria/` | Diagrama, capturas y el documento de la memoria | todos |

Cada uno trabaja **solo en su carpeta**. Si necesitas cambiar algo de la carpeta de otro, avísale antes por el grupo.

## Datos

`datos/SP1.csv` es el fichero original de Football-Data, temporada 2023-2024 de Primera División, sin modificar. Fuente: http://www.football-data.co.uk/mmz4281/2324/SP1.csv (en algunas redes con cortafuegos la web está bloqueada; si pasa, se baja con otra red).

- **380 partidos**, de agosto de 2023 a mayo de 2024. No hay partidos en junio ni julio.
- Tiene 105 columnas, pero solo usamos 5: `Date` (DD/MM/AAAA), `HomeTeam`, `AwayTeam`, `FTHG` y `FTAG`.
- Sin filas vacías ni partidos repetidos.

| Mes | Partidos |
|---|---|
| ago 2023 | 30 |
| sep 2023 | 44 |
| oct 2023 | 35 |
| nov 2023 | 30 |
| dic 2023 | 41 |
| ene 2024 | 39 |
| feb 2024 | 40 |
| mar 2024 | 39 |
| abr 2024 | 32 |
| may 2024 | 50 |

Datos útiles para las pruebas:
- **29 partidos tienen 6 o más goles.** Si se sube el fichero entero, llegan 29 correos de alarma. Para probar la alarma es mejor un CSV pequeño con uno o dos de esos partidos (por ejemplo `24/05/2024,Girona,Granada,7,0`).
- **`/goalsdiff` de agosto de 2023 tiene que dar `null`**, porque no hay datos de julio.
- Los CSV partidos para las pruebas se guardan también en `datos/`, cada uno con la cabecera.

## Primera vez: descargar el repositorio

1. Acepta la invitación de GitHub que te llega al correo.
2. Abre una terminal en la carpeta donde lo quieras guardar y ejecuta:
   ```
   git clone https://github.com/safae-elkhalfaoui/proy-ligastatscloud.git
   cd proy-ligastatscloud
   ```
3. Pon tu nombre y tu correo, una sola vez:
   ```
   git config user.name "Tu Nombre"
   git config user.email "tu.correo@um.es"
   ```

## Cada día: cómo trabajar

1. **Antes de empezar**, baja lo que han subido los demás:
   ```
   git pull
   ```
2. Trabaja en tus archivos.
3. **Al terminar**, sube tus cambios:
   ```
   git add .
   git commit -m "web: ruta /goals funcionando en local"
   git push
   ```
4. Si `git push` falla diciendo que hay cambios nuevos, haz `git pull`, después `git push` otra vez.

**Mensajes de commit:** empieza por tu parte (`pipeline:`, `web:`, `infra:`, `datos:`, `memoria:`) y di qué has hecho en una frase. Así se ve rápido quién ha cambiado qué.

**Sube a menudo:** mejor muchos commits pequeños que uno enorme el último día.

## Si sale un conflicto

Pasa si dos personas cambian las mismas líneas del mismo archivo. Git marca el trozo así:

```
<<<<<<< HEAD
tu versión
=======
la versión del compañero
>>>>>>> ...
```

1. Abre el archivo y deja la versión buena (o una mezcla). Borra las líneas `<<<<<<<`, `=======` y `>>>>>>>`.
2. Después:
   ```
   git add .
   git commit -m "arreglado conflicto en <archivo>"
   git push
   ```
3. Si no sabes cuál es la buena, **no borres nada**: pregunta por el grupo.

## Lo que NUNCA se sube

- La clave **`.pem`** ni ninguna clave o contraseña.
- Las credenciales de AWS Academy (`aws_access_key_id`, `aws_secret_access_key`, `aws_session_token`).
- Archivos `.env`.

El `.gitignore` ya bloquea `.pem`, `.env` y la carpeta `.aws/`, pero **no pegues credenciales dentro del código**. Antes de cada `git commit`, revisa qué vas a subir con:
```
git status
```
Si una clave llega a subirse, avisa enseguida: aunque se borre después, se queda en el historial.

## Normas del proyecto

- Todos los recursos de AWS llevan el prefijo **`proy`** en el nombre.
- Los permisos se dan con el rol **`LabRole`** (en AWS Academy no se pueden crear roles).
- Los nombres de bucket S3 llevan el ID de cuenta para que no choquen entre las tres cuentas.
- La AMI, el par de claves y el email de la alarma van como **parámetros** de las plantillas, para que funcionen en las tres cuentas.
- Hasta el final, la alarma va a un correo nuestro; antes de entregar se cambia al del profesor (hay que confirmarlo en cada cuenta).
- ECS y el balanceador gastan crédito: se despliegan para probar y **se borran al terminar la sesión**.

## Acuerdos del primer día (pendientes de confirmar)

1. **Cómo se guardan los datos.** Tabla de partidos con clave `año-mes` + `fecha#local#visitante`. Si se vuelve a subir un partido, se sustituye y no se duplica. Tabla de agregados con una fila por mes: número de partidos, suma de goles, victorias locales y máximo de goles.
2. **Qué devuelve la API.** JSON con `month`, `year`, `matches` y `value`. Si no hay dato, `value` es `null`.
3. **Cuándo suena la alarma.** Solo si el partido es nuevo o le cambia el marcador.
4. **Dónde está el código.** Este repositorio.

## Calendario

| Fechas | Qué tiene que estar listo |
|---|---|
| 24-25 nov | Roles confirmados y acuerdos del primer día |
| 25-27 nov | Cada parte funcionando en local |
| 28 nov - 2 dic | Cada parte desplegada en AWS y en su plantilla |
| 3-6 dic | Todo junto: un CSV subido acaba en una respuesta correcta de la API. Pasan todas las pruebas |
| 7-8 dic | La misma solución en las tres cuentas. Cada uno sabe explicar la parte de otro |
| 8-10 dic | Memoria terminada y entregada por los tres |
| 11 dic | Colchón |

**Lo que bloquea a los demás:** Dani tiene que sacar pronto la red (Safae la necesita para ECS) y Quino tiene que crear pronto las tablas de DynamoDB (Safae las lee).
