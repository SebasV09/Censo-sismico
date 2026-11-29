# 🌍 Sistema de Gestión de Censo Sísmico (PostgreSQL + Python)

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-15%2B-336791?style=flat&logo=postgresql&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.10%2B-3776AB?style=flat&logo=python&logoColor=white)
![Flask](https://img.shields.io/badge/Flask-3.0%2B-000000?style=flat&logo=flask&logoColor=white)
![Bootstrap](https://img.shields.io/badge/Bootstrap-5.3-7952B3?style=flat&logo=bootstrap&logoColor=white)

Proyecto universitario de **Bases de Datos** enfocado en el diseño, integridad, auditoría y seguridad a nivel de motor de base de datos para la gestión integral de emergencias sísmicas. El sistema administra censos poblacionales multievento, evaluaciones técnicas de viviendas e infraestructura vial, alojamientos temporales, necesidades humanitarias y trazabilidad completa de reportes.

---

## 📋 Características Principales

* **Prevención de Doble Conteo:** Restricciones de unicidad por evento y persona (`UNIQUE (id_evento, id_persona)`) combinadas con consultas agregadas (`COUNT(DISTINCT ...)`) para consolidar cifras reales por municipio y evento sísmico.
* **Trazabilidad y Rectificación No Destructiva:** Los reportes de daño nunca se sobrescriben; las inspecciones técnicas rectifican reportes ciudadanos preliminares mediante relaciones autorreferenciadas (`id_reporte_anterior`) manteniendo el historial intacto.
* **Seguridad Aplicada en el Motor (RBAC):** Autenticación directa contra roles `LOGIN` de PostgreSQL, delegando los permisos de lectura, escritura y borrado al SGBD y no únicamente a la interfaz.
* **Auditoría Automática e Inmutabilidad:** Bitácora centralizada (`auditoria_cambios`) alimentada mediante funciones `SECURITY DEFINER` que registran el usuario real (`SESSION_USER`) detrás de cada operación.
* **Doble Interfaz de Operación:** Incluye una aplicación web clásica desarrollada con **Flask + Bootstrap 5** y un cliente interactivo de **terminal (CLI)** como respaldo operativo.

---

## 🗄️ Arquitectura de la Base de Datos (`censo_sismico`)

El esquema relacional está organizado en **9 módulos funcionales** más un módulo de auditoría:

1. **Territorio:** `departamento`, `municipio`, `sector_zona`.
2. **Eventos Sísmicos:** `evento_sismico`, `afectacion_municipio` (intensidad Mercalli y estado de emergencia).
3. **Unidades Habitacionales:** `predio_edificacion`, `unidad_vivienda`, `habitacion`.
4. **Población y Tenencia:** `persona`, `condicion_vulnerabilidad`, `persona_vulnerabilidad`, `tenencia_vivienda`.
5. **Hogares y Residencia:** `hogar`, `residencia_persona_evento`.
6. **Albergues y Movilidad:** `alojamiento_temporal`, `estadia_alojamiento`, `desplazamiento_persona`.
7. **Infraestructura Vial y Servicios:** `tipo_infraestructura`, `infraestructura`, `infraestructura_municipio`, `tramo_infraestructura`.
8. **Evaluación de Daños y Evidencias:** `fuente_informante`, `reporte_dano`, `detalle_evaluacion_vivienda`, `detalle_evaluacion_infraestructura`, `consecuencia_infraestructura`, `evidencia_multimedia`.
9. **Respuesta Humanitaria:** `organizacion`, `necesidad_atencion`, `intervencion_accion`.
10. **Auditoría:** `auditoria_cambios`.

### Vistas Analíticas y Operativas (6 Vistas)

| Vista SQL | Propósito |
| :--- | :--- |
| `vw_resumen_afectacion_municipio_evento` | Consolidado ejecutivo sin doble conteo de personas, hogares, viviendas y albergados. |
| `vw_trazabilidad_personas_evento` | Seguimiento individual desde la vivienda previa hasta su ubicación o albergue actual. |
| `vw_dictamen_vigente_viviendas` | Estado de habitabilidad y evacuación según reportes confirmados o ampliados. |
| `vw_infraestructura_tramos_consecuencias` | Afectación por tramos kilométricos y población comunitaria impactada. |
| `vw_auditoria_cadena_reportes` | Historial de rectificaciones entre reportes iniciales y dictámenes técnicos. |
| `vw_tablero_necesidades_intervenciones` | Seguimiento de solicitudes de ayuda y acciones ejecutadas por organizaciones. |

### Triggers de Integridad y Auditoría (6 Triggers)

1. **`trg_no_borrar_*` (`fn_bloquear_borrado_auditoria`):** Bloquea el borrado físico (`DELETE`) en reportes, evaluaciones y evidencias para todos los roles operativos, exceptuando únicamente al administrador (`admin_censo`).
2. **`trg_rectificar_reporte_anterior`:** Al insertar un reporte que referencia un `id_reporte_anterior`, valida que pertenezcan al mismo evento y cambia automáticamente el estado del reporte previo a `RECTIFICADO`.
3. **`trg_validar_consistencia_residencia`:** Impide asociar una persona a un hogar de otro evento sísmico o a una habitación perteneciente a otra vivienda.
4. **`trg_validar_capacidad_alojamiento`:** Controla el aforo máximo de los alojamientos temporales, verifica que estén en estado `ABIERTO` y evita que una persona tenga dos estadías activas simultáneas en el mismo evento.
5. **`trg_sincronizar_estado_necesidad`:** Actualiza automáticamente el estado de `necesidad_atencion` (`EN_PROCESO` o `ATENDIDA`) según el avance de sus intervenciones asociadas.
6. **`trg_auditoria_*` (`fn_registrar_auditoria`):** Registra automáticamente cada `INSERT`, `UPDATE` y `DELETE` en `auditoria_cambios` usando `SECURITY DEFINER` para evitar que los usuarios alteren la bitácora.

---

## 🔐 Matriz de Roles (RBAC en PostgreSQL)

El sistema implementa 5 roles con inicio de sesión (`LOGIN`) bajo el principio de mínimo privilegio:

| Usuario / Rol | Contraseña (Entorno Local) | Permisos Asignados |
| :--- | :--- | :--- |
| **`admin_censo`** | `AdminCenso2026!` | Control total sobre el esquema, tablas, vistas y secuencias. Estando exento del bloqueo de borrado físico. |
| **`censador_campo`** | `Censador2026!` | `SELECT/INSERT/UPDATE` en personas, vulnerabilidades, predios, viviendas, hogares y desplazamientos. |
| **`evaluador_tecnico`** | `Evaluador2026!` | `SELECT/INSERT/UPDATE` en reportes de daño, dictámenes de vivienda/infraestructura y evidencias. |
| **`coordinador_ayuda`** | `Coordinador2026!` | `SELECT/INSERT/UPDATE` en alojamientos temporales, estadías, necesidades e intervenciones. |
| **`auditor_consulta`** | `Auditor2026!` | Solo lectura (`SELECT`) estricta sobre las 6 vistas ejecutivas y la tabla `auditoria_cambios`. |

---

## 📁 Estructura del Proyecto

```text
censo-sismico-postgresql/
├── censo_sismico_postgresql.sql   # Script completo: DDL, DML, Vistas, Triggers y Roles RBAC
├── app_web.py                     # Backend web en Flask conectado a los roles de PostgreSQL
├── app_censo_sismico.py           # Aplicación interactiva de consola (CLI)
├── templates/
│   ├── login.html                 # Autenticación directa contra PostgreSQL
│   └── index.html                 # Panel de operaciones, pruebas de triggers y vistas
├── .env.example                   # Plantilla de variables de entorno
└── .gitignore                     # Exclusión de credenciales locales (.env)
```

---

## 🚀 Instalación y Ejecución

### 1. Requisitos previos
* **PostgreSQL 15** o superior.
* **Python 3.10** o superior.

### 2. Configurar la base de datos en PostgreSQL
1. Crea una base de datos vacía en PostgreSQL (por ejemplo, `censo_sismico`).
2. Ejecuta el archivo `censo_sismico_postgresql.sql` completo como superusuario (`postgres`) desde **pgAdmin 4** o mediante consola:
   ```bash
   psql -U postgres -d censo_sismico -f censo_sismico_postgresql.sql
   ```

### 3. Configurar el entorno de Python
Clona el repositorio, crea un entorno virtual e instala las dependencias necesarias:

```bash
git clone git clone (https://github.com/SebasV09/Censo-sismico.git)
cd censo-sismico-postgresql

python -m venv venv
# En Windows:
venv\Scripts\activate
# En Linux/Mac:
source venv/bin/activate

pip install "psycopg[binary]" python-dotenv flask
```

### 4. Variables de entorno
Crea un archivo `.env` en la raíz del proyecto (este archivo está ignorado por Git) con los parámetros de tu servidor PostgreSQL:

```env
DB_HOST=localhost
DB_PORT=5432
DB_NAME=censo_sismico
FLASK_SECRET_KEY=cambia_esta_clave_secreta
```

### 5. Ejecutar la aplicación

* **Opción A — Interfaz Web (Flask + Bootstrap 5):**
  ```bash
  python app_web.py
  ```
  Abre `http://127.0.0.1:5000` en tu navegador e inicia sesión con cualquiera de los 5 roles configurados.

* **Opción B — Interfaz de Terminal (CLI):**
  ```bash
  python app_censo_sismico.py
  ```

---

## 🧪 Escenarios de Prueba Recomendados

1. **Control de Acceso (RBAC):** Inicia sesión como `auditor_consulta`, consulta las vistas y luego intenta registrar una persona; PostgreSQL rechazará la operación (`InsufficientPrivilege`).
2. **Rectificación en Cadena (Trigger 2):** Inicia sesión como `evaluador_tecnico` y registra un nuevo reporte indicando `2` en *ID Reporte Anterior*; verifica en `vw_auditoria_cadena_reportes` que el reporte previo pasa automáticamente a `RECTIFICADO`.
3. **Control de Aforo y Doble Estadía (Trigger 4):** Inicia sesión como `coordinador_ayuda` e intenta registrar una estadía `ACTIVA` para la persona `#1` en el evento `#2`; el trigger bloqueará el duplicado.
4. **Inmutabilidad vs. Privilegio de Administrador (Trigger 1 y 6):** Intenta eliminar un reporte como `evaluador_tecnico` (bloqueado por trigger/permisos) y luego repite la prueba como `admin_censo` sobre un reporte recién creado; el administrador podrá eliminarlo y el evento quedará registrado en `auditoria_cambios`.