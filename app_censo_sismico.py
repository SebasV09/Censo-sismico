import getpass
import os
import psycopg
from psycopg import Error, errors
from dotenv import load_dotenv

os.environ["PGCLIENTENCODING"] = "UTF8"
load_dotenv()

VISTAS_CONSOLA = {
    "1": ("Resumen por Evento y Municipio", "vw_resumen_afectacion_municipio_evento"),
    "2": ("Trazabilidad de Personas", "vw_trazabilidad_personas_evento"),
    "3": ("Dictamen Vigente de Viviendas", "vw_dictamen_vigente_viviendas"),
    "4": ("Infraestructura y Tramos", "vw_infraestructura_tramos_consecuencias"),
    "5": ("Auditoría Cadena de Reportes", "vw_auditoria_cadena_reportes"),
    "6": ("Tablero de Necesidades e Intervenciones", "vw_tablero_necesidades_intervenciones"),
    "7": ("Bitácora Automática (auditoria_cambios)", "auditoria_cambios"),
}


def iniciar_sesion():
    """Autentica directamente contra PostgreSQL usando el rol elegido."""
    print("\n=== INICIO DE SESIÓN - CENSO SÍSMICO (TERMINAL) ===")
    print("Roles: admin_censo | censador_campo | evaluador_tecnico | coordinador_ayuda | auditor_consulta")
    usuario = input("Usuario PostgreSQL: ").strip()
    clave = getpass.getpass("Contraseña: ")

    try:
        conn = psycopg.connect(
            host=os.getenv("DB_HOST", "localhost"),
            port=os.getenv("DB_PORT", "5432"),
            dbname=os.getenv("DB_NAME"),
            user=usuario,
            password=clave,
        )
        with conn.cursor() as cur:
            cur.execute("SET search_path TO censo_sismico;")
        conn.commit()
        print(f"[OK] Conectado a PostgreSQL como: {usuario}")
        return conn, usuario
    except Error as e:
        print(f"[ERROR] No se pudo iniciar sesión: {e}")
        return None, None


def manejar_error_pg(conn, usuario, e, accion):
    """Distingue entre bloqueo RBAC, bloqueo por Trigger e integridad referencial."""
    conn.rollback()
    if isinstance(e, errors.InsufficientPrivilege):
        print(f"[PERMISO DENEGADO - RBAC] El rol '{usuario}' no tiene privilegios para {accion}.")
    elif isinstance(e, errors.RaiseException):
        detalle = e.diag.message_primary if getattr(e, "diag", None) else str(e)
        print(f"[BLOQUEO DE TRIGGER EN BD] {detalle}")
    elif isinstance(e, errors.ForeignKeyViolation):
        detalle = e.diag.message_detail if getattr(e, "diag", None) else str(e)
        print(
            f"[TRIGGER SUPERADO - INTEGRIDAD REFERENCIAL] '{usuario}' está autorizado para borrar, "
            f"pero el registro tiene datos hijos asociados.\nDetalle: {detalle}"
        )
    else:
        print(f"[ERROR POSTGRESQL] {e}")


def registrar_persona(conn, usuario):
    print("\n--- REGISTRAR / ACTUALIZAR PERSONA EN CENSO ---")
    tipo_doc = input("Tipo documento (CC/TI/CE/PPT/RC): ").strip().upper()
    num_doc = input("Número de documento: ").strip()
    nombres = input("Nombres: ").strip()
    apellidos = input("Apellidos: ").strip()
    fecha_nac = input("Fecha nacimiento (YYYY-MM-DD): ").strip()
    sexo = input("Sexo (MASCULINO/FEMENINO): ").strip().upper()
    tel = input("Teléfono (Enter si no tiene): ").strip() or None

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
    try:
        with conn.cursor() as cur:
            cur.execute(sql, (tipo_doc, num_doc, nombres, apellidos, fecha_nac, sexo, tel))
            id_p = cur.fetchone()[0]
        conn.commit()
        print(f"[OK] Persona registrada/actualizada sin duplicidad. ID asignado: {id_p}")
    except Error as e:
        manejar_error_pg(conn, usuario, e, "registrar o actualizar personas")


def registrar_reporte_rectificacion(conn, usuario):
    print("\n--- REGISTRAR REPORTE O RECTIFICACIÓN TÉCNICA ---")
    try:
        id_evento = int(input("ID Evento Sísmico (ej. 2): "))
        id_muni = int(input("ID Municipio (ej. 1 Pereira, 2 Dosquebradas): "))
        id_fuente = int(input("ID Fuente Informante (ej. 1 Ciudadano, 2 Ingeniero): "))
        prev_txt = input("¿Corrige un reporte previo? Ingrese ID anterior (o Enter si es nuevo): ").strip()
        id_prev = int(prev_txt) if prev_txt else None
    except ValueError:
        print("[ERROR] Los IDs deben ser valores numéricos.")
        return

    canal = input("Canal (LLAMADA_123 / APP_MOVIL / ACTA_TECNICA): ").strip().upper()
    estado = input("Estado (PENDIENTE_VERIFICACION / CONFIRMADO / AMPLIADO): ").strip().upper()
    resumen = input("Resumen general de hallazgos: ").strip()

    # El Trigger 2 (trg_rectificar_reporte_anterior) marca el reporte previo como RECTIFICADO
    sql = """
        INSERT INTO reporte_dano (
            id_evento, id_municipio, id_fuente, id_reporte_anterior,
            canal_recepcion, estado_validacion, resumen_general
        )
        VALUES (%s, %s, %s, %s, %s, %s, %s)
        RETURNING id_reporte;
    """
    try:
        with conn.cursor() as cur:
            cur.execute(sql, (id_evento, id_muni, id_fuente, id_prev, canal, estado, resumen))
            nuevo_id = cur.fetchone()[0]
        conn.commit()
        nota_trigger = f" (Trigger 2 rectificó automáticamente el reporte #{id_prev})" if id_prev else ""
        print(f"[OK] Reporte #{nuevo_id} guardado con trazabilidad intacta{nota_trigger}.")
    except Error as e:
        manejar_error_pg(conn, usuario, e, "registrar reportes de daño")


def actualizar_estado_necesidad(conn, usuario):
    print("\n--- ACTUALIZAR ESTADO DE NECESIDAD DE ATENCIÓN ---")
    try:
        id_nec = int(input("ID de la Necesidad: "))
    except ValueError:
        print("[ERROR] El ID debe ser numérico.")
        return

    nuevo_estado = input("Nuevo estado (PENDIENTE / EN_PROCESO / ATENDIDA): ").strip().upper()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "UPDATE necesidad_atencion SET estado_atencion = %s WHERE id_necesidad = %s;",
                (nuevo_estado, id_nec),
            )
            if cur.rowcount == 0:
                print(f"[AVISO] No existe una necesidad con ID #{id_nec}.")
            else:
                conn.commit()
                print(f"[OK] Necesidad #{id_nec} actualizada a '{nuevo_estado}'.")
    except Error as e:
        manejar_error_pg(conn, usuario, e, "actualizar necesidades de atención")


def registrar_estadia_albergue(conn, usuario):
    print("\n--- REGISTRAR ESTADÍA EN ALOJAMIENTO (PRUEBA TRIGGER 4: AFORO / DOBLE ESTADÍA) ---")
    try:
        id_evento = int(input("ID Evento (ej. 2): "))
        id_persona = int(input("ID Persona (ej. 1 ya está activa, 4 libre): "))
        id_aloj = int(input("ID Alojamiento (ej. 1): "))
    except ValueError:
        print("[ERROR] Los IDs deben ser numéricos.")
        return

    fecha_ing = input("Fecha ingreso (YYYY-MM-DD, ej. 2026-10-25): ").strip()
    estado = input("Estado estadía (ACTIVA / FINALIZADA): ").strip().upper()

    sql = """
        INSERT INTO estadia_alojamiento (
            id_evento, id_persona, id_alojamiento, fecha_ingreso, estado_estadia
        )
        VALUES (%s, %s, %s, %s, %s)
        RETURNING id_estadia;
    """
    try:
        with conn.cursor() as cur:
            cur.execute(sql, (id_evento, id_persona, id_aloj, fecha_ing, estado))
            id_est = cur.fetchone()[0]
        conn.commit()
        print(f"[OK] Estadía #{id_est} registrada correctamente.")
    except Error as e:
        manejar_error_pg(conn, usuario, e, "registrar estadías en alojamientos")


def consultar_vistas(conn, usuario):
    print("\n--- CONSULTAR VISTAS EJECUTIVAS Y BITÁCORA ---")
    for clave, (titulo, _) in VISTAS_CONSOLA.items():
        print(f"  {clave}. {titulo}")
    sel = input("Seleccione vista (1-7): ").strip()

    if sel not in VISTAS_CONSOLA:
        print("[AVISO] Selección inválida.")
        return

    titulo, objeto_sql = VISTAS_CONSOLA[sel]
    orden = " ORDER BY id_auditoria DESC LIMIT 15" if sel == "7" else ""

    try:
        with conn.cursor() as cur:
            cur.execute(f"SELECT * FROM {objeto_sql}{orden};")
            columnas = [desc.name for desc in cur.description]
            filas = cur.fetchall()

        print(f"\n>>> {titulo} ({len(filas)} registros) <<<")
        if not filas:
            print("No hay registros disponibles.")
            return

        print(" | ".join(columnas))
        print("-" * 90)
        for fila in filas:
            print(" | ".join(str(val) if val is not None else "NULL" for val in fila))
    except Error as e:
        manejar_error_pg(conn, usuario, e, f"consultar '{objeto_sql}'")


def probar_borrado_reporte(conn, usuario):
    print("\n--- PRUEBA DE BORRADO FÍSICO EN reporte_dano (RBAC / TRIGGER 1 / ADMIN) ---")
    print("Nota: admin_censo está exento del Trigger 1; los demás roles son bloqueados.")
    try:
        id_rep = int(input("Ingrese ID de reporte a eliminar (ej. 4 si creaste uno nuevo): "))
    except ValueError:
        print("[ERROR] El ID debe ser numérico.")
        return

    try:
        with conn.cursor() as cur:
            cur.execute("DELETE FROM reporte_dano WHERE id_reporte = %s;", (id_rep,))
            eliminados = cur.rowcount
        conn.commit()

        if eliminados == 0:
            print(f"[AVISO] No existe ningún reporte con ID #{id_rep}.")
        else:
            print(
                f"[OK - ADMIN] Reporte #{id_rep} eliminado físicamente por '{usuario}' "
                "y registrado en auditoria_cambios."
            )
    except Error as e:
        manejar_error_pg(conn, usuario, e, "eliminar físicamente reportes de daño")


def menu():
    conn, usuario = iniciar_sesion()
    if not conn:
        return

    while True:
        print(f"\n================ CENSO SÍSMICO [{usuario}] ================")
        print("1. Registrar / Actualizar Persona (Censador / Admin)")
        print("2. Registrar Reporte o Rectificación Técnica (Evaluador / Admin)")
        print("3. Actualizar Estado de Necesidad de Atención (Coordinador / Admin)")
        print("4. Registrar Estadía en Albergue - Trigger 4 (Coordinador / Admin)")
        print("5. Consultar Vistas Ejecutivas y Bitácora (1 a 7)")
        print("6. Probar Borrado Físico en reporte_dano (Excepción Admin / Trigger 1)")
        print("7. Cambiar de rol / usuario")
        print("0. Salir")
        op = input("Seleccione una opción: ").strip()

        if op == "1":
            registrar_persona(conn, usuario)
        elif op == "2":
            registrar_reporte_rectificacion(conn, usuario)
        elif op == "3":
            actualizar_estado_necesidad(conn, usuario)
        elif op == "4":
            registrar_estadia_albergue(conn, usuario)
        elif op == "5":
            consultar_vistas(conn, usuario)
        elif op == "6":
            probar_borrado_reporte(conn, usuario)
        elif op == "7":
            conn.close()
            conn, usuario = iniciar_sesion()
            if not conn:
                break
        elif op == "0":
            conn.close()
            print("Conexión cerrada. ¡Hasta luego!")
            break
        else:
            print("Opción inválida.")


if __name__ == "__main__":
    menu()