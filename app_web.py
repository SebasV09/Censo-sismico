import os
from flask import Flask, render_template, request, redirect, url_for, session, flash
import psycopg
from psycopg import Error, errors, sql
from dotenv import load_dotenv

os.environ["PGCLIENTENCODING"] = "UTF8"
load_dotenv()

app = Flask(__name__)
app.secret_key = os.getenv("FLASK_SECRET_KEY", "censo_sismico_utp_2026")

# Catálogo seguro de vistas y bitácora (evita inyección SQL al elegir vista)
VISTAS_DISPONIBLES = {
    "resumen": ("Resumen por Evento y Municipio", "vw_resumen_afectacion_municipio_evento"),
    "trazabilidad": ("Trazabilidad de Personas", "vw_trazabilidad_personas_evento"),
    "viviendas": ("Dictamen Vigente de Viviendas", "vw_dictamen_vigente_viviendas"),
    "infraestructura": ("Infraestructura y Tramos", "vw_infraestructura_tramos_consecuencias"),
    "cadena_reportes": ("Auditoría Cadena de Reportes", "vw_auditoria_cadena_reportes"),
    "necesidades": ("Tablero de Necesidades e Intervenciones", "vw_tablero_necesidades_intervenciones"),
    "bitacora": ("Bitácora Automática (Trigger 6)", "auditoria_cambios"),
}


def conectar_bd(usuario=None, clave=None):
    """Abre conexión con PostgreSQL usando el rol autenticado."""
    user = usuario or session.get("db_user")
    password = clave if clave is not None else session.get("db_pass")

    conn = psycopg.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=os.getenv("DB_PORT", "5432"),
        dbname=os.getenv("DB_NAME"),
        user=user,
        password=password,
    )
    with conn.cursor() as cur:
        cur.execute("SET search_path TO censo_sismico;")
    conn.commit()
    return conn


def manejar_error_pg(e, accion):
    """Clasifica el error exacto que devuelve PostgreSQL para la sustentación."""
    if isinstance(e, errors.InsufficientPrivilege):
        flash(
            f"[PERMISO DENEGADO POR POSTGRESQL] El rol '{session.get('db_user')}' "
            f"no tiene privilegios para: {accion}.",
            "danger",
        )
    elif isinstance(e, errors.RaiseException):
        # Mensaje limpio emitido por nuestros triggers (RAISE EXCEPTION)
        detalle = e.diag.message_primary if getattr(e, "diag", None) else str(e)
        flash(f"[BLOQUEO DE TRIGGER EN BD] {detalle}", "warning")
    elif isinstance(e, errors.ForeignKeyViolation):
        flash(f"[INTEGRIDAD REFERENCIAL] ID relacionado inexistente: {e.diag.message_detail}", "danger")
    else:
        flash(f"[ERROR POSTGRESQL] {e}", "danger")


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        usuario = request.form.get("usuario", "").strip()
        clave = request.form.get("clave", "")
        try:
            with conectar_bd(usuario, clave):
                pass
            session["db_user"] = usuario
            session["db_pass"] = clave
            flash(f"Sesión iniciada correctamente como rol '{usuario}'.", "success")
            return redirect(url_for("index"))
        except Error:
            flash("Usuario o contraseña incorrectos.", "danger")
    return render_template("login.html")


@app.route("/logout")
def logout():
    session.clear()
    flash("Sesión cerrada.", "info")
    return redirect(url_for("login"))


@app.route("/")
def index():
    if "db_user" not in session:
        return redirect(url_for("login"))

    vista_key = request.args.get("vista", "resumen")
    if vista_key not in VISTAS_DISPONIBLES:
        vista_key = "resumen"

    titulo_vista, objeto_sql = VISTAS_DISPONIBLES[vista_key]
    columnas, filas, error_vista = [], [], None

    try:
        with conectar_bd() as conn:
            with conn.cursor() as cur:
                orden = " ORDER BY id_auditoria DESC LIMIT 30" if vista_key == "bitacora" else ""
                cur.execute(f"SELECT * FROM {objeto_sql}{orden};")
                columnas = [desc.name for desc in cur.description]
                filas = cur.fetchall()
    except errors.InsufficientPrivilege:
        error_vista = (
            f"Acceso denegado por PostgreSQL: el rol '{session['db_user']}' "
            f"no tiene permiso SELECT sobre '{objeto_sql}'."
        )
    except Error as e:
        error_vista = f"Error al consultar '{objeto_sql}': {e}"

    return render_template(
        "index.html",
        usuario=session["db_user"],
        vistas=VISTAS_DISPONIBLES,
        vista_actual=vista_key,
        titulo_vista=titulo_vista,
        columnas=columnas,
        filas=filas,
        error_vista=error_vista,
    )


@app.route("/persona", methods=["POST"])
def registrar_persona():
    if "db_user" not in session:
        return redirect(url_for("login"))

    sql = """
        INSERT INTO persona (
            tipo_documento, numero_documento, nombres, apellidos,
            fecha_nacimiento, sexo, telefono_contacto
        )
        VALUES (%s, %s, %s, %s, %s, %s, %s)
        ON CONFLICT (tipo_documento, numero_documento)
        DO UPDATE SET telefono_contacto = EXCLUDED.telefono_contacto
        RETURNING id_persona;
    """
    datos = (
        request.form["tipo_doc"].strip().upper(),
        request.form["num_doc"].strip(),
        request.form["nombres"].strip(),
        request.form["apellidos"].strip(),
        request.form["fecha_nac"].strip(),
        request.form["sexo"].strip().upper(),
        request.form.get("tel", "").strip() or None,
    )
    try:
        with conectar_bd() as conn:
            with conn.cursor() as cur:
                cur.execute(sql, datos)
                id_p = cur.fetchone()[0]
            conn.commit()
        flash(f"[OK] Persona registrada/actualizada sin duplicidad (ID: {id_p}).", "success")
    except Error as e:
        manejar_error_pg(e, "registrar o actualizar personas")

    return redirect(url_for("index", vista="resumen"))


@app.route("/reporte", methods=["POST"])
def registrar_reporte():
    if "db_user" not in session:
        return redirect(url_for("login"))

    prev_txt = request.form.get("id_reporte_anterior", "").strip()
    id_prev = int(prev_txt) if prev_txt else None

    # El Trigger 2 (trg_rectificar_reporte_anterior) marca automáticamente el reporte previo
    sql = """
        INSERT INTO reporte_dano (
            id_evento, id_municipio, id_fuente, id_reporte_anterior,
            canal_recepcion, estado_validacion, resumen_general
        )
        VALUES (%s, %s, %s, %s, %s, %s, %s)
        RETURNING id_reporte;
    """
    datos = (
        int(request.form["id_evento"]),
        int(request.form["id_municipio"]),
        int(request.form["id_fuente"]),
        id_prev,
        request.form["canal"].strip().upper(),
        request.form["estado"].strip().upper(),
        request.form["resumen"].strip(),
    )
    try:
        with conectar_bd() as conn:
            with conn.cursor() as cur:
                cur.execute(sql, datos)
                nuevo_id = cur.fetchone()[0]
            conn.commit()
        extra = f" (Trigger rectificó automáticamente el reporte #{id_prev})" if id_prev else ""
        flash(f"[OK] Reporte #{nuevo_id} registrado correctamente{extra}.", "success")
    except Error as e:
        manejar_error_pg(e, "registrar reportes de daño")

    return redirect(url_for("index", vista="cadena_reportes"))


@app.route("/necesidad", methods=["POST"])
def actualizar_necesidad():
    if "db_user" not in session:
        return redirect(url_for("login"))

    id_nec = int(request.form["id_necesidad"])
    nuevo_estado = request.form["estado_atencion"].strip().upper()
    try:
        with conectar_bd() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "UPDATE necesidad_atencion SET estado_atencion = %s WHERE id_necesidad = %s;",
                    (nuevo_estado, id_nec),
                )
                if cur.rowcount == 0:
                    flash(f"No existe la necesidad con ID #{id_nec}.", "warning")
                else:
                    conn.commit()
                    flash(f"[OK] Necesidad #{id_nec} actualizada a '{nuevo_estado}'.", "success")
    except Error as e:
        manejar_error_pg(e, "actualizar necesidades de atención")

    return redirect(url_for("index", vista="necesidades"))


@app.route("/estadia", methods=["POST"])
def registrar_estadia():
    if "db_user" not in session:
        return redirect(url_for("login"))

    # Permite probar en vivo el Trigger 4 (doble estadía activa y control de aforo)
    sql = """
        INSERT INTO estadia_alojamiento (
            id_evento, id_persona, id_alojamiento, fecha_ingreso, estado_estadia
        )
        VALUES (%s, %s, %s, %s, %s)
        RETURNING id_estadia;
    """
    datos = (
        int(request.form["id_evento"]),
        int(request.form["id_persona"]),
        int(request.form["id_alojamiento"]),
        request.form["fecha_ingreso"].strip(),
        request.form["estado_estadia"].strip().upper(),
    )
    try:
        with conectar_bd() as conn:
            with conn.cursor() as cur:
                cur.execute(sql, datos)
                id_est = cur.fetchone()[0]
            conn.commit()
        flash(f"[OK] Estadía #{id_est} registrada en alojamiento temporal.", "success")
    except Error as e:
        manejar_error_pg(e, "registrar estadías en alojamientos")

    return redirect(url_for("index", vista="trazabilidad"))


@app.route("/probar-borrado", methods=["POST"])
def probar_borrado():
    if "db_user" not in session:
        return redirect(url_for("login"))

    id_rep = int(request.form["id_reporte"])
    try:
        with conectar_bd() as conn:
            with conn.cursor() as cur:
                cur.execute("DELETE FROM reporte_dano WHERE id_reporte = %s;", (id_rep,))
                eliminados = cur.rowcount
            conn.commit()

        if eliminados == 0:
            flash(f"No existe el reporte #{id_rep}.", "warning")
        else:
            flash(
                f"[OK - ADMIN] Reporte #{id_rep} eliminado físicamente por '{session['db_user']}' y registrado en auditoria_cambios.",
                "success",
            )
    except Error as e:
        manejar_error_pg(e, "eliminar físicamente reportes de daño")

    return redirect(url_for("index", vista="cadena_reportes"))

@app.route("/admin/tablas")
def admin_tablas():
    if "db_user" not in session:
        return redirect(url_for("login"))

    tabla_sel = request.args.get("tabla", "").strip()
    tablas, columnas, filas = [], [], []
    total_registros = 0

    try:
        with conectar_bd() as conn:
            with conn.cursor() as cur:
                # 1. Validar directamente en PostgreSQL que el usuario sea admin_censo
                cur.execute("SELECT pg_has_role(CURRENT_USER, 'admin_censo', 'member');")
                es_admin = cur.fetchone()[0]
                if not es_admin:
                    flash(
                        f"[ACCESO RESTRINGIDO] El rol '{session['db_user']}' no tiene perfil de administrador.",
                        "danger",
                    )
                    return redirect(url_for("index"))

                # 2. Obtener todas las tablas físicas del esquema desde el catálogo de PostgreSQL
                cur.execute("""
                    SELECT table_name
                    FROM information_schema.tables
                    WHERE table_schema = 'censo_sismico'
                      AND table_type = 'BASE TABLE'
                    ORDER BY table_name;
                """)
                tablas = [r[0] for r in cur.fetchall()]

                if not tablas:
                    flash("No se encontraron tablas en el esquema censo_sismico.", "warning")
                    return redirect(url_for("index"))

                # Lista blanca: si no eligió tabla o escribió una inválida, toma la primera
                if tabla_sel not in tablas:
                    tabla_sel = tablas[0]

                # 3. Consultar contenido de la tabla seleccionada usando sql.Identifier (anti-SQLi)
                query = sql.SQL("SELECT * FROM {} ORDER BY 1 DESC LIMIT 100;").format(
                    sql.Identifier(tabla_sel)
                )
                cur.execute(query)
                columnas = [desc.name for desc in cur.description]
                filas = cur.fetchall()
                total_registros = len(filas)

    except Error as e:
        manejar_error_pg(e, "explorar tablas del esquema")
        return redirect(url_for("index"))

    return render_template(
        "admin_tablas.html",
        usuario=session["db_user"],
        tablas=tablas,
        tabla_actual=tabla_sel,
        columnas=columnas,
        filas=filas,
        total_registros=total_registros,
    )

if __name__ == "__main__":
    app.run(debug=True)